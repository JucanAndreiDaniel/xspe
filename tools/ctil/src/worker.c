/* worker.c - worker processes, so that a long search at build time runs on all cores.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The evaluator keeps its state in globals with no locks (eval.c, lower.c, egraph.c, the heap), so the
 * work goes to copies of the process, not to threads. src/core/worker.lisp (WORKER-MAP) uses these:
 *
 *   (%WORKER-COUNT)         the workers ctil may start: CTIL_WORKERS (1 when it is not set), and 1 where
 *                           there is no fork (MS-DOS, Windows) and in a worker (a map inside a map runs
 *                           in the worker itself)
 *   (%WORKER-FORK N ITEMS)  forks N workers for the items 0 to ITEMS-1; returns NIL in ctil, and K (0 to
 *                           N-1) in the worker K
 *   (%WORKER-NEXT)          in a worker: the next item that no worker took yet, or NIL when there is none.
 *                           The items wait in one pipe that all the workers read, so a worker that ends
 *                           an item early takes the next one. When ctil itself has ended, the worker
 *                           takes no item: it says so on stderr and ends (status 3)
 *   (%WORKER-DONE STRING)   in a worker: writes STRING to its pipe and ends the worker (status 0)
 *   (%WORKER-RESULTS)       in ctil: reads each worker's pipe to its end and waits for it; returns
 *                           ((status item . text) ...) in worker order. Status 0: TEXT is what the worker
 *                           sent. A number other than 0: the worker failed, with that exit status (an
 *                           error sends its message as TEXT and exits with 1), or minus the signal that
 *                           stopped it; ITEM is the item it was on (NIL: none). NIL: ctil stopped the
 *                           worker, because another worker failed.
 *
 * An error in a worker comes to main.c's handler, which calls worker_fail: the item and the message go to
 * the pipe (the item's number, a newline, the message), not to the terminal, and the worker ends.
 */
#define _POSIX_C_SOURCE 200809L /* fork, pipe, poll, kill: ctil is C99 */
#include "lisp.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if (defined(__unix__) || defined(__APPLE__)) && !defined(__DJGPP__) && !defined(__MSDOS__)
#define CTIL_HAVE_FORK 1
#include <poll.h>
#include <signal.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

#define DEF(name) static L name(L args, L form)
#define CTIL_MAX_WORKERS 256

#ifdef CTIL_HAVE_FORK
static int worker_fd = -1;          /* in a worker: the write end of its pipe */
static int worker_jobs = -1;        /* in a worker: the read end of the items' pipe */
static long worker_item = -1;       /* in a worker: the item under way (-1: none) */
static pid_t worker_ctil;           /* in a worker: the ctil that started it */
static pid_t worker_pid[CTIL_MAX_WORKERS];
static int worker_in[CTIL_MAX_WORKERS]; /* in ctil: the read end of each worker's pipe */
static int workers;                 /* in ctil: how many run */
#endif

DEF(p_worker_count)
{
	const char *e = getenv("CTIL_WORKERS");
	char *end;
	long n;
	(void)args;
#ifdef CTIL_HAVE_FORK
	if (worker_fd >= 0)
		return mk_int64(1); /* in a worker: a map inside the map runs in the worker itself */
#endif
	if (!e || !*e)
		return mk_int64(1);
	n = strtol(e, &end, 10);
	if (*end || n < 1 || n > CTIL_MAX_WORKERS)
		ctil_error(form, "CTIL_WORKERS=%s is not a count of workers from 1 to %d", e, CTIL_MAX_WORKERS);
#ifdef CTIL_HAVE_FORK
	return mk_int64(n);
#else
	return mk_int64(1);
#endif
}

#ifdef CTIL_HAVE_FORK

static int write_all(int fd, const char *p, size_t n)
{
	while (n) {
		ssize_t k = write(fd, p, n);
		if (k < 0) {
			if (errno == EINTR)
				continue;
			return -1;
		}
		p += k;
		n -= (size_t)k;
	}
	return 0;
}

static void worker_end(const char *text, int status)
{
	int bad = write_all(worker_fd, text, strlen(text));
	close(worker_fd);
	fflush(stdout);
	fflush(stderr);
	_exit(bad ? 2 : status);
}

void worker_fail(const char *msg)
{
	char head[32];
	if (worker_fd < 0)
		return;
	snprintf(head, sizeof head, "%ld\n", worker_item);
	if (write_all(worker_fd, head, strlen(head)) < 0)
		_exit(2);
	worker_end(msg, 1);
}

static int wait_for(pid_t pid)
{
	int st;
	while (waitpid(pid, &st, 0) < 0)
		if (errno != EINTR)
			return 127;
	return WIFEXITED(st) ? WEXITSTATUS(st) : WIFSIGNALED(st) ? -WTERMSIG(st) : 127;
}

/* stop the workers that still run (another worker failed, or a fork failed) */
static void stop_all(void)
{
	int k;
	for (k = 0; k < workers; k++)
		if (worker_pid[k] > 0) {
			kill(worker_pid[k], SIGTERM);
			if (worker_in[k] >= 0)
				close(worker_in[k]);
			wait_for(worker_pid[k]);
			worker_pid[k] = 0;
			worker_in[k] = -1;
		}
	workers = 0;
}

static long count_arg(L a, long lo, long hi, const char *what, L form)
{
	if (!INTP(a) || !iv_fits_i64(INT_IV(a)) || iv_to_i64(INT_IV(a)) < lo || iv_to_i64(INT_IV(a)) > hi)
		ctil_error(form, "%%worker-fork: %s from %ld to %ld", what, lo, hi);
	return (long)iv_to_i64(INT_IV(a));
}

DEF(p_worker_fork)
{
	int n = (int)count_arg(car(args), 1, CTIL_MAX_WORKERS, "a count of workers", form);
	long items = count_arg(car(cdr(args)), 0, 0x7FFFFFFFL, "a count of items", form), i;
	int jobs[2], k;
	pid_t ctil = getpid();
	void (*old_pipe)(int);
	if (worker_fd >= 0 || workers)
		ctil_error(form, "%%worker-fork: workers already run");
	if (pipe(jobs) < 0)
		ctil_error(form, "%%worker-fork: no pipe for the items: %s", strerror(errno));
	fflush(stdout); /* else each worker writes ctil's buffered output again */
	fflush(stderr);
	for (k = 0; k < n; k++) {
		int p[2];
		pid_t pid;
		if (pipe(p) < 0) {
			int e = errno;
			close(jobs[0]);
			close(jobs[1]);
			stop_all();
			ctil_error(form, "%%worker-fork: no pipe for worker %d of %d: %s", k + 1, n, strerror(e));
		}
		pid = fork();
		if (pid < 0) {
			int e = errno;
			close(p[0]);
			close(p[1]);
			close(jobs[0]);
			close(jobs[1]);
			stop_all();
			ctil_error(form, "%%worker-fork: cannot start worker %d of %d: %s", k + 1, n, strerror(e));
		}
		if (pid == 0) {
			int j;
			for (j = 0; j < k; j++)
				close(worker_in[j]);
			close(p[0]);
			close(jobs[1]);
			workers = 0;
			worker_fd = p[1];
			worker_jobs = jobs[0];
			worker_ctil = ctil;
			return mk_int64(k);
		}
		close(p[1]);
		worker_pid[k] = pid;
		worker_in[k] = p[0];
		workers = k + 1;
	}
	close(jobs[0]);
	/* the items, 4 bytes each: a write of 4 bytes and a read of 4 bytes are whole (PIPE_BUF). The pipe
	 * holds fewer than all of them when there are many, so this waits while the workers take them; if
	 * every worker ends before, the write fails (EPIPE) and %WORKER-RESULTS says why */
	old_pipe = signal(SIGPIPE, SIG_IGN);
	for (i = 0; i < items; i++) {
		unsigned char b[4];
		b[0] = (unsigned char)(i & 0xFF);
		b[1] = (unsigned char)((i >> 8) & 0xFF);
		b[2] = (unsigned char)((i >> 16) & 0xFF);
		b[3] = (unsigned char)((i >> 24) & 0xFF);
		if (write_all(jobs[1], (const char *)b, 4) < 0)
			break;
	}
	signal(SIGPIPE, old_pipe);
	close(jobs[1]);
	return NIL;
}

DEF(p_worker_next)
{
	unsigned char b[4];
	ssize_t got;
	(void)args;
	if (worker_jobs < 0)
		ctil_error(form, "%%worker-next outside a worker");
	/* ctil has ended (killed, a timeout): nothing reads this worker's results, and the items that
	 * still wait in the pipe would keep every worker at work to the end of the search */
	if (getppid() != worker_ctil) {
		fprintf(stderr, "ctil: a worker stops with items left: the ctil that started it (pid %ld) has ended\n",
			(long)worker_ctil);
		_exit(3);
	}
	do
		got = read(worker_jobs, b, 4);
	while (got < 0 && errno == EINTR);
	if (got == 0) {
		worker_item = -1;
		return NIL;
	}
	if (got != 4)
		ctil_error(form, "%%worker-next: the items' pipe gave %ld bytes", (long)got);
	worker_item = (long)b[0] | (long)b[1] << 8 | (long)b[2] << 16 | (long)b[3] << 24;
	return mk_int64(worker_item);
}

DEF(p_worker_done)
{
	L s = car(args);
	char *text;
	if (worker_fd < 0)
		ctil_error(form, "%%worker-done outside a worker");
	if (!STRP(s))
		ctil_error(form, "%%worker-done: a string");
	worker_item = -1;
	text = malloc(STR_N(s) + 1);
	if (!text)
		ctil_error(form, "%%worker-done: out of memory");
	memcpy(text, STR_P(s), STR_N(s));
	text[STR_N(s)] = 0;
	worker_end(text, 0);
	return NIL;
}

/* a failed worker's text: its item (a number, -1 for none), a newline, its message */
static L failure(int status, const char *p, size_t n)
{
	const char *nl = memchr(p, '\n', n);
	long item = -1;
	if (nl && status == 1) {
		item = strtol(p, NULL, 10);
		n -= (size_t)(nl + 1 - p);
		p = nl + 1;
	}
	return cons(mk_int64(status), cons(item >= 0 ? mk_int64(item) : NIL, mk_str(p, n)));
}

DEF(p_worker_results)
{
	char *buf[CTIL_MAX_WORKERS];
	size_t len[CTIL_MAX_WORKERS], cap[CTIL_MAX_WORKERS];
	int status[CTIL_MAX_WORKERS], done[CTIL_MAX_WORKERS];
	int n = workers, open = workers, failed = -1, k;
	L out = NIL;
	(void)args;
	if (!workers)
		ctil_error(form, "%%worker-results: no workers run");
	for (k = 0; k < n; k++) {
		buf[k] = NULL;
		len[k] = cap[k] = 0;
		status[k] = 0;
		done[k] = 0;
	}
	/* all the pipes at once, so that a worker that fails stops the others at once */
	while (open && failed < 0) {
		struct pollfd fds[CTIL_MAX_WORKERS];
		int who[CTIL_MAX_WORKERS], m = 0, i;
		for (k = 0; k < n; k++)
			if (!done[k]) {
				fds[m].fd = worker_in[k];
				fds[m].events = POLLIN;
				fds[m].revents = 0;
				who[m++] = k;
			}
		if (poll(fds, (nfds_t)m, -1) < 0) {
			int e = errno;
			if (e == EINTR)
				continue;
			stop_all();
			ctil_error(form, "%%worker-results: poll: %s", strerror(e));
		}
		for (i = 0; i < m && failed < 0; i++) {
			ssize_t got;
			k = who[i];
			if (!fds[i].revents)
				continue;
			if (cap[k] - len[k] < 65536) {
				char *grown;
				cap[k] = cap[k] ? cap[k] * 2 : (size_t)1 << 20;
				grown = realloc(buf[k], cap[k]);
				if (!grown) {
					stop_all();
					ctil_error(form, "%%worker-results: out of memory for worker %d's results", k + 1);
				}
				buf[k] = grown;
			}
			got = read(worker_in[k], buf[k] + len[k], cap[k] - len[k]);
			if (got < 0 && errno == EINTR)
				continue;
			if (got > 0) {
				len[k] += (size_t)got;
				continue;
			}
			/* the end of the pipe (or an error on it): the worker has ended */
			close(worker_in[k]);
			worker_in[k] = -1;
			status[k] = wait_for(worker_pid[k]);
			worker_pid[k] = 0;
			done[k] = 1;
			open--;
			if (status[k] != 0)
				failed = k;
		}
	}
	stop_all();
	for (k = n - 1; k >= 0; k--) {
		const char *p = buf[k] ? buf[k] : "";
		L r = !done[k]       ? cons(NIL, cons(NIL, mk_str("", 0)))
		      : status[k] == 0 ? cons(mk_int64(0), cons(NIL, mk_str(p, len[k])))
				       : failure(status[k], p, len[k]);
		out = cons(r, out);
		free(buf[k]);
	}
	return out;
}

#else /* no fork: %WORKER-COUNT is 1, so WORKER-MAP calls none of these */

void worker_fail(const char *msg) { (void)msg; }

DEF(p_worker_fork) { ctil_error(form, "%%worker-fork: this ctil has no fork"); }
DEF(p_worker_next) { ctil_error(form, "%%worker-next: this ctil has no fork"); }
DEF(p_worker_done) { ctil_error(form, "%%worker-done: this ctil has no fork"); }
DEF(p_worker_results) { ctil_error(form, "%%worker-results: this ctil has no fork"); }

#endif

void worker_init(void)
{
	defprim("%WORKER-COUNT", p_worker_count, 0, 0);
	defprim("%WORKER-FORK", p_worker_fork, 2, 2);
	defprim("%WORKER-NEXT", p_worker_next, 0, 0);
	defprim("%WORKER-DONE", p_worker_done, 1, 1);
	defprim("%WORKER-RESULTS", p_worker_results, 0, 0);
}
