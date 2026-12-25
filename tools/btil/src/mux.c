/* ctil multiplexer (--mux): load a shared Lisp prefix once and run multiple jobs from the warm state.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 *   ctil [GLOBAL-OPTS] --mux [--cache DIR [--cache-max MIB] [--cache-verify]] [-P PRELUDE]
 *        [--shared FILE...] --job [JOB-OPTS...] [JOB-FILES...] --job ...
 *   ctil [GLOBAL-OPTS] --mux [--cache DIR [--cache-max MIB] [--cache-verify]] [-P PRELUDE] MANIFEST
 *
 * On POSIX (fork), the shared prefix is loaded, macro-expanded and evaluated once; each uncached job runs in
 * a forked copy-on-write child (up to --workers concurrently) with full per-job isolation, deterministic
 * job-ordered output, and full interoperability with --cache (runcache.c). Jobs that already hit --cache are
 * satisfied before loading the shared prefix at all. On platforms without fork (Windows, MS-DOS), cached jobs
 * are still served in-process and uncached jobs run via isolated child invocations (parallel up to --workers
 * on Win32, sequential elsewhere).
 */
#if !defined(__FreeBSD__)
#define _POSIX_C_SOURCE 200809L
#endif
#include "gpudisp.h"
#include "lisp.h"
#include "lower.h"
#include "mux.h"

#include <ctype.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if (defined(__unix__) || defined(__APPLE__)) && !defined(__DJGPP__) && !defined(__MSDOS__)
#define CTIL_HAVE_FORK 1
#define MUX_NULL_DEV "/dev/null"
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/prctl.h>
#elif defined(__FreeBSD__)
#include <sys/procctl.h>
#endif
#elif defined(_WIN32) && !defined(__xspe_cc__)
#define CTIL_HAVE_WIN32 1
#define MUX_NULL_DEV "nul"
#define WIN32_LEAN_AND_MEAN
#include <io.h>
#include <process.h>
#include <windows.h>
#else
#define MUX_NULL_DEV "nul"
#endif

enum mux_mode {
	MMODE_EVAL,
	MMODE_CHECK,
	MMODE_EMIT,
	MMODE_CBC,
	MMODE_CBC_NATIVE
};

typedef struct {
	char **v;
	int n, cap;
} str_vec;

static void sv_push(str_vec *sv, char *s)
{
	if (sv->n == sv->cap) {
		int cap = sv->cap ? sv->cap * 2 : 16;
		char **nv = realloc(sv->v, (size_t)cap * sizeof *nv);
		if (!nv) {
			fputs("ctil: --mux: out of memory\n", stderr);
			exit(1);
		}
		sv->v = nv;
		sv->cap = cap;
	}
	sv->v[sv->n++] = s;
}

static char *xstrdup(const char *s)
{
	size_t n = strlen(s) + 1;
	char *r = malloc(n);
	if (!r) {
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	memcpy(r, s, n);
	return r;
}

typedef struct {
	int index;
	enum mux_mode mode;
	const char *mode_name;
	char mode_key[128];
	const char *prelude;
	const char *cache;
	long cache_max;
	int cache_verify;
	const char *outp;
	const char *res;
	const char *prefix;
	const char *engine;
	struct ctil_opts opt;
	int time_on;
	int workers_explicit;
	struct load_plan plan;
	str_vec cmd_argv; /* equivalent standalone ctil invocation (for runcache cmd lines & cold fallback) */
	int done;         /* 1 once satisfied (e.g. from runcache) */
	int needs_cold;   /* 1 if shared prefix saw a conflicting --set or different -P */
	int status;       /* exit status (0 ok) */
	char *cap_out;
	size_t cap_out_n, cap_out_cap;
	char *cap_err;
	size_t cap_err_n, cap_err_cap;
} mux_job;

static void mux_usage(void)
{
	fputs("usage: ctil [OPTS] --mux [--cache DIR [--cache-max MIB] [--cache-verify]] [-P PRELUDE]\n"
	      "                         [--shared FILE...] --job [JOB-OPTS...] [JOB-FILES...] --job ...\n"
	      "       ctil [OPTS] --mux [--cache DIR [--cache-max MIB] [--cache-verify]] [-P PRELUDE] MANIFEST\n",
	      stderr);
	exit(2);
}

static int is_space_ch(unsigned char c)
{
	return c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '\v' || c == '\f';
}

/* tokenize one line (or response file) with single/double quote support, expanding nested @FILEs */
static void tokenize_into(str_vec *out, str_vec *owned, const char *text, const char *src, int depth)
{
	const char *p = text;
	if (depth >= 8) {
		fprintf(stderr, "ctil: --mux: response files nested past 8: %s\n", src);
		exit(2);
	}
	while (*p) {
		char *tok, *w;
		const char *start;
		char q = 0;
		size_t cap = 64, len = 0;
		while (*p && is_space_ch((unsigned char)*p))
			p++;
		if (!*p)
			break;
		if (*p == '#') {
			while (*p && *p != '\n')
				p++;
			continue;
		}
		tok = malloc(cap);
		if (!tok) {
			fputs("ctil: --mux: out of memory\n", stderr);
			exit(1);
		}
		w = tok;
		start = p;
		(void)start;
		while (*p) {
			if (!q) {
				if (is_space_ch((unsigned char)*p)) {
					p++;
					break;
				}
				if (*p == '"' || *p == '\'') {
					q = *p++;
					continue;
				}
			} else if (*p == q) {
				p++;
				q = 0;
				continue;
			}
			if (len + 2 >= cap) {
				cap *= 2;
				tok = realloc(tok, cap);
				if (!tok) {
					fputs("ctil: --mux: out of memory\n", stderr);
					exit(1);
				}
				w = tok + len;
			}
			*w++ = *p++;
			len++;
		}
		if (q) {
			fprintf(stderr, "ctil: --mux: unterminated quote in %s\n", src);
			exit(2);
		}
		*w = '\0';
		if (tok[0] == '@') {
			size_t fn = 0;
			unsigned char *fb = ctil_read_whole(tok + 1, &fn);
			char *sbuf;
			if (!fb) {
				fprintf(stderr, "ctil: --mux: cannot open response file %s\n", tok + 1);
				exit(1);
			}
			sbuf = malloc(fn + 1);
			if (!sbuf) {
				free(fb);
				fputs("ctil: --mux: out of memory\n", stderr);
				exit(1);
			}
			memcpy(sbuf, fb, fn);
			sbuf[fn] = '\0';
			free(fb);
			tokenize_into(out, owned,
				      (fn >= 3 && (unsigned char)sbuf[0] == 0xEF && (unsigned char)sbuf[1] == 0xBB &&
				       (unsigned char)sbuf[2] == 0xBF)
					  ? sbuf + 3
					  : sbuf,
				      tok + 1, depth + 1);
			free(sbuf);
			free(tok);
		} else {
			sv_push(owned, tok);
			sv_push(out, tok);
		}
	}
}

/* parse a manifest file into man_opts, shared_args, job_vecs, prelude, cache, cache_max, cache_verify */
static void parse_manifest(const char *path, str_vec *owned, str_vec *man_opts, str_vec *shared_args,
			   str_vec **jobs_out, int *njobs_out, const char **prelude, int cli_has_prelude,
			   const char **cache, int cli_has_cache, long *cache_max, int cli_has_cache_max,
			   int *cache_verify, int cli_has_cache_verify)
{
	size_t fn = 0;
	unsigned char *raw = ctil_read_whole(path, &fn);
	char *buf, *p;
	str_vec *jobs = NULL;
	int njobs = 0, jcap = 0;
	int lineno = 0;
	if (!raw) {
		fprintf(stderr, "ctil: --mux: cannot open manifest %s\n", path);
		exit(1);
	}
	buf = malloc(fn + 1);
	if (!buf) {
		free(raw);
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	memcpy(buf, raw, fn);
	buf[fn] = '\0';
	free(raw);
	p = buf;
	if (fn >= 3 && (unsigned char)p[0] == 0xEF && (unsigned char)p[1] == 0xBB && (unsigned char)p[2] == 0xBF)
		p += 3;
	while (*p) {
		char *nl = strchr(p, '\n');
		str_vec toks = {NULL, 0, 0};
		lineno++;
		if (nl)
			*nl = '\0';
		tokenize_into(&toks, owned, p, path, 0);
		if (toks.n > 0) {
			const char *kw = toks.v[0];
			if (!strcmp(kw, "shared")) {
				int k;
				for (k = 1; k < toks.n; k++)
					sv_push(shared_args, toks.v[k]);
			} else if (!strcmp(kw, "opt")) {
				int k;
				for (k = 1; k < toks.n; k++)
					sv_push(man_opts, toks.v[k]);
			} else if (!strcmp(kw, "prelude")) {
				if (toks.n != 2) {
					fprintf(stderr, "ctil: --mux: %s:%d: prelude expects 1 argument\n", path, lineno);
					exit(2);
				}
				if (!cli_has_prelude)
					*prelude = toks.v[1];
			} else if (!strcmp(kw, "cache")) {
				if (toks.n != 2) {
					fprintf(stderr, "ctil: --mux: %s:%d: cache expects 1 argument\n", path, lineno);
					exit(2);
				}
				if (!cli_has_cache)
					*cache = toks.v[1];
			} else if (!strcmp(kw, "cache-max")) {
				if (toks.n != 2) {
					fprintf(stderr, "ctil: --mux: %s:%d: cache-max expects 1 argument\n", path, lineno);
					exit(2);
				}
				if (!cli_has_cache_max)
					*cache_max = ctil_cache_max_arg(toks.v[1]);
			} else if (!strcmp(kw, "cache-verify")) {
				if (toks.n != 1) {
					fprintf(stderr, "ctil: --mux: %s:%d: cache-verify takes no arguments\n", path, lineno);
					exit(2);
				}
				if (!cli_has_cache_verify)
					*cache_verify = 1;
			} else if (!strcmp(kw, "job")) {
				int k;
				if (toks.n < 2) {
					fprintf(stderr, "ctil: --mux: %s:%d: empty job directive\n", path, lineno);
					exit(2);
				}
				if (njobs == jcap) {
					jcap = jcap ? jcap * 2 : 16;
					jobs = realloc(jobs, (size_t)jcap * sizeof *jobs);
					if (!jobs) {
						fputs("ctil: --mux: out of memory\n", stderr);
						exit(1);
					}
				}
				memset(&jobs[njobs], 0, sizeof jobs[njobs]);
				for (k = 1; k < toks.n; k++)
					sv_push(&jobs[njobs], toks.v[k]);
				njobs++;
			} else {
				fprintf(stderr, "ctil: --mux: %s:%d: unknown directive '%s'\n", path, lineno, kw);
				exit(2);
			}
		}
		free(toks.v);
		if (!nl)
			break;
		p = nl + 1;
	}
	free(buf);
	*jobs_out = jobs;
	*njobs_out = njobs;
}

static void parse_one_job(mux_job *j, int idx, const str_vec *global_opts, const str_vec *shared_args,
			  const struct load_plan *shared_plan, const str_vec *jargs, const char *def_prelude,
			  const char *def_cache, long def_cache_max, int def_cache_verify)
{
	str_vec tmp = {NULL, 0, 0};
	int k, i;
	memset(j, 0, sizeof *j);
	j->index = idx;
	j->opt.workers = 1;
	j->prelude = def_prelude;
	j->cache = def_cache;
	j->cache_max = def_cache_max;
	j->cache_verify = def_cache_verify;
	j->prefix = "kit";

	/* Combine global options + job args so ctil_take_options_into computes the exact same opt & keyed string
	 * as a cold single-job ctil invocation. */
	sv_push(&tmp, (char *)(ctil_argv0 ? ctil_argv0 : "ctil"));
	for (k = 0; k < global_opts->n; k++)
		sv_push(&tmp, global_opts->v[k]);
	for (k = 0; k < jargs->n; k++)
		sv_push(&tmp, jargs->v[k]);
	sv_push(&tmp, NULL);
	{
		int targc = tmp.n - 1;
		ctil_take_options_into(&targc, tmp.v, &j->opt, &j->time_on, NULL);
		if (targc < 2) {
			fprintf(stderr, "ctil: --mux: job %d has no mode (--eval, --check, --emit, --cbc, --cbc-native)\n",
				idx);
			exit(2);
		}
		if (!strcmp(tmp.v[1], "--eval") || !strcmp(tmp.v[1], "--check")) {
			j->mode = !strcmp(tmp.v[1], "--check") ? MMODE_CHECK : MMODE_EVAL;
			j->mode_name = j->mode == MMODE_CHECK ? "check" : "eval";
			snprintf(j->mode_key, sizeof j->mode_key, "%s", j->mode_name);
			j->res = "";
			j->prefix = "";
			i = 2;
			for (;;) {
				if (i + 1 < targc && !strcmp(tmp.v[i], "--cache")) {
					j->cache = tmp.v[i + 1];
					i += 2;
				} else if (i < targc && !strcmp(tmp.v[i], "--cache-verify")) {
					j->cache_verify = 1;
					i++;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "--cache-max")) {
					j->cache_max = ctil_cache_max_arg(tmp.v[i + 1]);
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "-P")) {
					j->prelude = tmp.v[i + 1];
					i += 2;
				} else
					break;
			}
		} else if (!strcmp(tmp.v[1], "--emit") && targc >= 3) {
			j->mode = MMODE_EMIT;
			j->mode_name = "emit";
			j->outp = tmp.v[2];
			i = 3;
			for (;;) {
				if (i + 1 < targc && !strcmp(tmp.v[i], "--cache")) {
					j->cache = tmp.v[i + 1];
					i += 2;
				} else if (i < targc && !strcmp(tmp.v[i], "--cache-verify")) {
					j->cache_verify = 1;
					i++;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "--cache-max")) {
					j->cache_max = ctil_cache_max_arg(tmp.v[i + 1]);
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "-P")) {
					j->prelude = tmp.v[i + 1];
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "-R")) {
					j->res = tmp.v[i + 1];
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "--prefix")) {
					if (!ctil_valid_prefix(tmp.v[i + 1])) {
						fprintf(stderr, "ctil: --mux: job %d: invalid --prefix %s\n", idx,
							tmp.v[i + 1]);
						exit(2);
					}
					j->prefix = tmp.v[i + 1];
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "--engine")) {
					j->engine = tmp.v[i + 1];
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "--emit-host-h")) {
					j->opt.emit_host_h = tmp.v[i + 1];
					i += 2;
				} else
					break;
			}
			if (!j->res)
				j->res = j->engine ? "" : "unix";
			if (j->engine && j->opt.emit_parts > 1) {
				fprintf(stderr, "ctil: --mux: job %d: --emit-parts %ld cannot be used with --engine %s\n",
					idx, j->opt.emit_parts, j->engine);
				exit(2);
			}
			snprintf(j->mode_key, sizeof j->mode_key, "emit%s%.80s%s", j->engine ? " --engine " : "",
				 j->engine ? j->engine : "", j->opt.emit_host_h ? " --emit-host-h" : "");
		} else if ((!strcmp(tmp.v[1], "--cbc") || !strcmp(tmp.v[1], "--cbc-native")) && targc >= 3) {
			j->mode = !strcmp(tmp.v[1], "--cbc-native") ? MMODE_CBC_NATIVE : MMODE_CBC;
			j->mode_name = j->mode == MMODE_CBC_NATIVE ? "cbc-native" : "cbc";
			snprintf(j->mode_key, sizeof j->mode_key, "%s", j->mode_name);
			j->res = "";
			i = 2;
			for (;;) {
				if (i + 1 < targc && !strcmp(tmp.v[i], "-o")) {
					j->outp = tmp.v[i + 1];
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "--cache")) {
					j->cache = tmp.v[i + 1];
					i += 2;
				} else if (i < targc && !strcmp(tmp.v[i], "--cache-verify")) {
					j->cache_verify = 1;
					i++;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "--cache-max")) {
					j->cache_max = ctil_cache_max_arg(tmp.v[i + 1]);
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "-P")) {
					j->prelude = tmp.v[i + 1];
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "-R")) {
					j->res = tmp.v[i + 1];
					i += 2;
				} else if (i + 1 < targc && !strcmp(tmp.v[i], "--prefix")) {
					if (!ctil_valid_prefix(tmp.v[i + 1])) {
						fprintf(stderr, "ctil: --mux: job %d: invalid --prefix %s\n", idx,
							tmp.v[i + 1]);
						exit(2);
					}
					j->prefix = tmp.v[i + 1];
					i += 2;
				} else
					break;
			}
			if (!j->outp && i + 1 < targc)
				j->outp = tmp.v[i++];
			if (!j->outp || i >= targc) {
				fprintf(stderr, "ctil: --mux: job %d: missing output or input for --%s\n", idx,
					j->mode_name);
				exit(2);
			}
		} else {
			fprintf(stderr, "ctil: --mux: job %d: unsupported mode '%s'\n", idx, tmp.v[1]);
			exit(2);
		}
		if (j->cache_verify && !j->cache) {
			fprintf(stderr, "ctil: --mux: job %d: --cache-verify requires --cache DIR\n", idx);
			exit(2);
		}
		if (j->cache_verify && j->opt.profile) {
			fprintf(stderr, "ctil: --mux: job %d: --cache-verify cannot be used with --profile\n", idx);
			exit(2);
		}
		j->plan = ctil_parse_load_plan(targc - i, tmp.v + i, shared_plan->nfiles);
		ctil_append_keyed(&j->opt, shared_plan->alias_key);
		ctil_append_keyed(&j->opt, j->plan.alias_key);

		/* Build standalone command line for runcache cmd lines and cold child execution. */
		sv_push(&j->cmd_argv, xstrdup(ctil_argv0 ? ctil_argv0 : "ctil"));
		for (k = 0; k < global_opts->n; k++)
			sv_push(&j->cmd_argv, xstrdup(global_opts->v[k]));
		if (j->mode == MMODE_EVAL)
			sv_push(&j->cmd_argv, xstrdup("--eval"));
		else if (j->mode == MMODE_CHECK)
			sv_push(&j->cmd_argv, xstrdup("--check"));
		else if (j->mode == MMODE_EMIT) {
			sv_push(&j->cmd_argv, xstrdup("--emit"));
			sv_push(&j->cmd_argv, xstrdup(j->outp));
		} else if (j->mode == MMODE_CBC) {
			sv_push(&j->cmd_argv, xstrdup("--cbc"));
			sv_push(&j->cmd_argv, xstrdup("-o"));
			sv_push(&j->cmd_argv, xstrdup(j->outp));
		} else {
			sv_push(&j->cmd_argv, xstrdup("--cbc-native"));
			sv_push(&j->cmd_argv, xstrdup("-o"));
			sv_push(&j->cmd_argv, xstrdup(j->outp));
		}
		if (j->cache) {
			sv_push(&j->cmd_argv, xstrdup("--cache"));
			sv_push(&j->cmd_argv, xstrdup(j->cache));
			if (j->cache_max > 0) {
				char mb[32];
				snprintf(mb, sizeof mb, "%ld", j->cache_max);
				sv_push(&j->cmd_argv, xstrdup("--cache-max"));
				sv_push(&j->cmd_argv, xstrdup(mb));
			}
			if (j->cache_verify)
				sv_push(&j->cmd_argv, xstrdup("--cache-verify"));
		}
		if (strcmp(j->prelude, ctil_lisp_paths[0]) != 0) {
			sv_push(&j->cmd_argv, xstrdup("-P"));
			sv_push(&j->cmd_argv, xstrdup(j->prelude));
		}
		if (j->mode == MMODE_EMIT || j->mode == MMODE_CBC || j->mode == MMODE_CBC_NATIVE) {
			if (j->res && j->res[0]) {
				sv_push(&j->cmd_argv, xstrdup("-R"));
				sv_push(&j->cmd_argv, xstrdup(j->res));
			} else if (j->mode == MMODE_EMIT && !j->engine) {
				sv_push(&j->cmd_argv, xstrdup("-R"));
				sv_push(&j->cmd_argv, xstrdup(""));
			}
			if (j->prefix && strcmp(j->prefix, "kit") != 0) {
				sv_push(&j->cmd_argv, xstrdup("--prefix"));
				sv_push(&j->cmd_argv, xstrdup(j->prefix));
			}
			if (j->engine) {
				sv_push(&j->cmd_argv, xstrdup("--engine"));
				sv_push(&j->cmd_argv, xstrdup(j->engine));
			}
			if (j->opt.emit_host_h) {
				sv_push(&j->cmd_argv, xstrdup("--emit-host-h"));
				sv_push(&j->cmd_argv, xstrdup(j->opt.emit_host_h));
			}
		}
		/* Forward per-job options (like --set, --recognise, --multi-target, etc.) from jargs */
		for (k = 0; k < jargs->n; k++) {
			const char *a = jargs->v[k];
			if (!strcmp(a, "--workers") || !strcmp(a, "--set") || !strcmp(a, "--gc-stress") ||
			    !strcmp(a, "--independent") || !strcmp(a, "--gpu-cal") || !strcmp(a, "--gpu-backends") ||
			    !strcmp(a, "--profile") || !strcmp(a, "--profile-us") || !strcmp(a, "--emit-parts")) {
				if (!strcmp(a, "--workers"))
					j->workers_explicit = 1;
				sv_push(&j->cmd_argv, xstrdup(a));
				if (k + 1 < jargs->n)
					sv_push(&j->cmd_argv, xstrdup(jargs->v[++k]));
			} else if (!strcmp(a, "--time") || !strcmp(a, "--gc-stats") || !strcmp(a, "--indep-debug") ||
				   !strcmp(a, "--recognise") || !strcmp(a, "--multi-target") ||
				   !strcmp(a, "--plan-debug") || !strcmp(a, "--gpu-plan") || !strcmp(a, "--gpu-stats")) {
				sv_push(&j->cmd_argv, xstrdup(a));
			}
		}
		for (k = 0; k < shared_args->n; k++)
			sv_push(&j->cmd_argv, xstrdup(shared_args->v[k]));
		for (k = i; k < targc; k++)
			sv_push(&j->cmd_argv, xstrdup(tmp.v[k]));
	}
	free(tmp.v);
}

/* execute the mode action after all shared + job files have been loaded */
static int exec_job_action(const mux_job *j)
{
	fflush(stdout);
	if (j->mode == MMODE_EVAL) {
		return 0;
	}
	if (j->mode == MMODE_CHECK) {
		uint64_t t0 = ctil_time_on ? ctil_now_us() : 0;
		lower_program(NULL, "", NULL);
		if (ctil_time_on)
			ctil_time_note("check", "<check>", ctil_now_us() - t0);
		return 0;
	}
	if (j->mode == MMODE_EMIT) {
		FILE *out = fopen(worker_is_child() ? MUX_NULL_DEV : j->outp, "w");
		uint64_t t0;
		if (!out) {
			fprintf(stderr, "ctil: cannot write %s\n", j->outp);
			return 1;
		}
		t0 = ctil_time_on ? ctil_now_us() : 0;
		ctil_opt.emit_out_path = worker_is_child() ? NULL : j->outp;
		lower_program(out, j->res, j->engine);
		ctil_opt.emit_out_path = NULL;
		if (ctil_time_on)
			ctil_time_note("lower", j->outp, ctil_now_us() - t0);
		if (fclose(out) != 0) {
			fprintf(stderr, "ctil: cannot write %s\n", j->outp);
			return 1;
		}
		return 0;
	}
	/* MMODE_CBC / MMODE_CBC_NATIVE */
	{
		FILE *out = fopen(worker_is_child() ? MUX_NULL_DEV : j->outp, "wb");
		uint64_t t0;
		if (!out) {
			fprintf(stderr, "ctil: cannot write %s\n", j->outp);
			return 1;
		}
		t0 = ctil_time_on ? ctil_now_us() : 0;
		lower_program_cbc(out, j->res, j->mode == MMODE_CBC_NATIVE);
		if (ctil_time_on)
			ctil_time_note("lower-cbc", j->outp, ctil_now_us() - t0);
		if (fclose(out) != 0) {
			fprintf(stderr, "ctil: cannot write %s\n", j->outp);
			return 1;
		}
		return 0;
	}
}

static char **job_files_with_cal(const mux_job *j, int *out_n)
{
	int n = j->plan.nfiles + (j->opt.gpu_cal ? 1 : 0);
	char **v = malloc((size_t)(n ? n : 1) * sizeof *v);
	int k;
	if (!v) {
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	for (k = 0; k < j->plan.nfiles; k++)
		v[k] = j->plan.files[k];
	if (j->opt.gpu_cal)
		v[j->plan.nfiles] = (char *)j->opt.gpu_cal;
	*out_n = n;
	return v;
}

#ifdef CTIL_HAVE_WIN32
static void write_raw_std(int fd, FILE *f, const char *data, size_t n)
{
	HANDLE h;
	size_t off = 0;
	if (!data || !n)
		return;
	fflush(f);
	h = (HANDLE)(intptr_t)_get_osfhandle(fd);
	if (h == INVALID_HANDLE_VALUE)
		return;
	while (off < n) {
		DWORD chunk = (n - off > (size_t)0x40000000u) ? (DWORD)0x40000000u : (DWORD)(n - off);
		DWORD wrote = 0;
		if (!WriteFile(h, data + off, chunk, &wrote, NULL) || wrote == 0)
			break;
		off += wrote;
	}
}
#endif

static void flush_job_streams(const mux_job *j)
{
#ifdef CTIL_HAVE_WIN32
	write_raw_std(1, stdout, j->cap_out, j->cap_out_n);
	write_raw_std(2, stderr, j->cap_err, j->cap_err_n);
#else
	if (j->cap_out && j->cap_out_n > 0) {
		fwrite(j->cap_out, 1, j->cap_out_n, stdout);
		fflush(stdout);
	}
	if (j->cap_err && j->cap_err_n > 0) {
		fwrite(j->cap_err, 1, j->cap_err_n, stderr);
		fflush(stderr);
	}
#endif
}

static int has_profile_collision(const mux_job *jobs, int njobs)
{
	int i, j;
	for (i = 0; i < njobs; i++) {
		if (jobs[i].done || !jobs[i].opt.profile)
			continue;
		for (j = i + 1; j < njobs; j++) {
			if (jobs[j].done || !jobs[j].opt.profile)
				continue;
			if (!strcmp(jobs[i].opt.profile, jobs[j].opt.profile))
				return 1;
		}
	}
	return 0;
}

static void cap_append(char **buf, size_t *len, size_t *cap, const char *data, size_t n)
{
	if (!n)
		return;
	if (*len + n + 1 > *cap) {
		size_t ncap = *cap ? *cap * 2 : 4096;
		char *nb;
		while (ncap < *len + n + 1)
			ncap *= 2;
		nb = realloc(*buf, ncap);
		if (!nb) {
			fputs("ctil: --mux: out of memory buffering child output\n", stderr);
			exit(1);
		}
		*buf = nb;
		*cap = ncap;
	}
	memcpy(*buf + *len, data, n);
	*len += n;
	(*buf)[*len] = '\0';
}

#ifdef CTIL_HAVE_FORK
static void mux_end_with_parent(void)
{
#if defined(__linux__)
	(void)prctl(PR_SET_PDEATHSIG, (unsigned long)SIGKILL, 0UL, 0UL, 0UL);
#elif defined(__FreeBSD__)
	int sig = SIGKILL;
	(void)procctl(P_PID, 0, PROC_PDEATHSIG_CTL, &sig);
#endif
}

static int run_jobs_fork(mux_job *jobs, int njobs, long global_workers, int nshared, char **shared_files,
			 unsigned char **shared_bytes, size_t *shared_lens, const char *shared_out,
			 size_t shared_out_n, const char *shared_err, size_t shared_err_n)
{
	int max_slots = (int)(global_workers > 1 ? global_workers : 1);
	int n_uncached = 0, i, next_q = 0, active = 0, first_err = 0;
	int *queue = malloc((size_t)(njobs ? njobs : 1) * sizeof *queue);
	struct slot_s {
		int job_idx;
		pid_t pid;
		int out_fd, err_fd;
	} *slots;
	struct pollfd *pfds;
	pid_t parent_pid = getpid();
	if (!queue) {
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	for (i = 0; i < njobs; i++)
		if (!jobs[i].done)
			queue[n_uncached++] = i;
	if (max_slots > n_uncached)
		max_slots = n_uncached;
	if (has_profile_collision(jobs, njobs))
		max_slots = 1;
	if (max_slots < 1)
		max_slots = 1;
	slots = calloc((size_t)max_slots, sizeof *slots);
	pfds = calloc((size_t)(max_slots * 2), sizeof *pfds);
	if (!slots || !pfds) {
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	for (i = 0; i < max_slots; i++) {
		slots[i].job_idx = -1;
		slots[i].out_fd = slots[i].err_fd = -1;
	}

	while (active > 0 || (next_q < n_uncached && !first_err)) {
		/* Launch jobs into free slots while no failure has occurred */
		while (!first_err && active < max_slots && next_q < n_uncached) {
			int s, jidx = queue[next_q++];
			mux_job *j = &jobs[jidx];
			int pout[2], perr[2];
			pid_t pid;
			for (s = 0; s < max_slots; s++)
				if (slots[s].job_idx < 0)
					break;
			if (pipe(pout) < 0) {
				fprintf(stderr, "ctil: --mux: cannot create pipe: %s\n", strerror(errno));
				first_err = 1;
				break;
			}
			if (pipe(perr) < 0) {
				fprintf(stderr, "ctil: --mux: cannot create pipe: %s\n", strerror(errno));
				close(pout[0]);
				close(pout[1]);
				first_err = 1;
				break;
			}
			fflush(stdout);
			fflush(stderr);
			pid = fork();
			if (pid < 0) {
				fprintf(stderr, "ctil: --mux: fork failed: %s\n", strerror(errno));
				close(pout[0]);
				close(pout[1]);
				close(perr[0]);
				close(perr[1]);
				first_err = 1;
				break;
			}
			if (pid == 0) {
				int k;
				jmp_buf child_top;
				int rc;
				mux_end_with_parent();
				if (getppid() != parent_pid)
					_exit(3);
				for (k = 0; k < max_slots; k++) {
					if (slots[k].out_fd >= 0)
						close(slots[k].out_fd);
					if (slots[k].err_fd >= 0)
						close(slots[k].err_fd);
				}
				close(pout[0]);
				close(perr[0]);
				dup2(pout[1], 1);
				dup2(perr[1], 2);
				close(pout[1]);
				close(perr[1]);
				if (j->needs_cold) {
					int extra = (!j->workers_explicit && max_slots > 1) ? 2 : 0;
					char **eargv = malloc((size_t)(j->cmd_argv.n + extra + 1) * sizeof *eargv);
					char sub_buf[32];
					if (!eargv) {
						fputs("ctil: --mux: out of memory\n", stderr);
						_exit(1);
					}
					for (k = 0; k < j->cmd_argv.n; k++)
						eargv[k] = j->cmd_argv.v[k];
					if (extra) {
						long sub = global_workers / max_slots;
						snprintf(sub_buf, sizeof sub_buf, "%ld", sub >= 1 ? sub : 1);
						eargv[k++] = "--workers";
						eargv[k++] = sub_buf;
					}
					eargv[k] = NULL;
					execvp(eargv[0], eargv);
					fprintf(stderr, "ctil: --mux: exec %s failed: %s\n", eargv[0], strerror(errno));
					_exit(127);
				}
				/* Warm forked child */
				ctil_opt = j->opt;
				if (!j->workers_explicit && max_slots > 1) {
					long sub = global_workers / max_slots;
					ctil_opt.workers = sub >= 1 ? sub : 1;
				}
				ctil_apply_gpu_opts(&ctil_opt);
				ctil_mux_set_share(max_slots);
				ctil_prefix = j->prefix;
				ctil_time_on = j->time_on;
				ctil_cache_verify = j->cache_verify;
				ctil_err_jmp = &child_top;
				if (CTIL_SETJMP(child_top)) {
					worker_fail(ctil_err_msg);
					fprintf(stderr, "ctil: %s\n", ctil_err_msg);
					runcache_abort();
					ctil_gpu_stats_say();
					fflush(stdout);
					fflush(stderr);
					_exit(1);
				}
				if (ctil_opt.profile && !worker_is_child())
					prof_start(ctil_opt.profile, ctil_opt.profile_us ? ctil_opt.profile_us : 1000);
				if (j->cache && !worker_is_child() && !ctil_opt.profile &&
				    (!ctil_opt.gpu_plan || ctil_opt.gpu_cal)) {
					int njf = 0;
					char **jf = job_files_with_cal(j, &njf);
					runcache_mux_begin_child(j->cache, j->cache_max, j->mode_key, j->outp, j->res,
								 j->prefix, nshared, shared_files, shared_bytes,
								 shared_lens, njf, jf, j->cmd_argv.n, j->cmd_argv.v,
								 shared_out, shared_out_n, shared_err, shared_err_n);
					free(jf);
				}
				if (ctil_opt.gpu_cal && !ctil_gpu_load_cal(ctil_opt.gpu_cal))
					ctil_error(ABSENT, "--gpu-cal %s: cannot read calibration", ctil_opt.gpu_cal);
				ctil_exec_load_plan(&j->plan);
				rc = exec_job_action(j);
				if (rc == 0) {
					if (!worker_is_child()) {
						runcache_keep();
						ctil_time_report();
						prof_report();
					}
				} else {
					runcache_abort();
				}
				ctil_gpu_stats_say();
				fflush(stdout);
				fflush(stderr);
				_exit(rc);
			}
			close(pout[1]);
			close(perr[1]);
			if (!j->needs_cold) {
				if (shared_out_n > 0)
					cap_append(&j->cap_out, &j->cap_out_n, &j->cap_out_cap, shared_out,
						   shared_out_n);
				if (shared_err_n > 0)
					cap_append(&j->cap_err, &j->cap_err_n, &j->cap_err_cap, shared_err,
						   shared_err_n);
			}
			slots[s].job_idx = jidx;
			slots[s].pid = pid;
			slots[s].out_fd = pout[0];
			slots[s].err_fd = perr[0];
			active++;
		}
		if (active == 0)
			break;
		/* Poll all open child pipes */
		{
			int nfds = 0, s, pr;
			for (s = 0; s < max_slots; s++) {
				if (slots[s].job_idx < 0)
					continue;
				if (slots[s].out_fd >= 0) {
					pfds[nfds].fd = slots[s].out_fd;
					pfds[nfds].events = POLLIN;
					pfds[nfds].revents = 0;
					nfds++;
				}
				if (slots[s].err_fd >= 0) {
					pfds[nfds].fd = slots[s].err_fd;
					pfds[nfds].events = POLLIN;
					pfds[nfds].revents = 0;
					nfds++;
				}
			}
			if (nfds > 0) {
				pr = poll(pfds, (nfds_t)nfds, -1);
				if (pr < 0) {
					if (errno == EINTR)
						continue;
					fprintf(stderr, "ctil: --mux: poll failed: %s\n", strerror(errno));
					first_err = 1;
					for (s = 0; s < max_slots; s++) {
						if (slots[s].out_fd >= 0) {
							close(slots[s].out_fd);
							slots[s].out_fd = -1;
						}
						if (slots[s].err_fd >= 0) {
							close(slots[s].err_fd);
							slots[s].err_fd = -1;
						}
					}
				} else {
					for (s = 0; s < max_slots; s++) {
						char buf[16384];
						mux_job *j;
						int k;
						if (slots[s].job_idx < 0)
							continue;
						j = &jobs[slots[s].job_idx];
						for (k = 0; k < nfds; k++) {
							ssize_t got;
							if (pfds[k].fd == slots[s].out_fd &&
							    (pfds[k].revents & (POLLIN | POLLHUP | POLLERR))) {
								got = read(slots[s].out_fd, buf, sizeof buf);
								if (got > 0)
									cap_append(&j->cap_out, &j->cap_out_n,
										   &j->cap_out_cap, buf, (size_t)got);
								else if (got == 0 || (got < 0 && errno != EINTR)) {
									close(slots[s].out_fd);
									slots[s].out_fd = -1;
								}
							} else if (pfds[k].fd == slots[s].err_fd &&
								   (pfds[k].revents & (POLLIN | POLLHUP | POLLERR))) {
								got = read(slots[s].err_fd, buf, sizeof buf);
								if (got > 0)
									cap_append(&j->cap_err, &j->cap_err_n,
										   &j->cap_err_cap, buf, (size_t)got);
								else if (got == 0 || (got < 0 && errno != EINTR)) {
									close(slots[s].err_fd);
									slots[s].err_fd = -1;
								}
							}
						}
					}
				}
			}
			/* Reap any slot whose pipes are both closed */
			for (s = 0; s < max_slots; s++) {
				if (slots[s].job_idx >= 0 && slots[s].out_fd < 0 && slots[s].err_fd < 0) {
					int st = 0, code;
					mux_job *j = &jobs[slots[s].job_idx];
					while (waitpid(slots[s].pid, &st, 0) < 0 && errno == EINTR)
						;
					code = WIFEXITED(st) ? WEXITSTATUS(st) : WIFSIGNALED(st) ? 128 + WTERMSIG(st) : 1;
					j->status = code;
					j->done = 1;
					if (code != 0 && !first_err)
						first_err = code;
					slots[s].job_idx = -1;
					slots[s].pid = 0;
					active--;
				}
			}
		}
	}
	free(queue);
	free(slots);
	free(pfds);
	for (i = 0; i < njobs; i++)
		flush_job_streams(&jobs[i]);
	return first_err;
}
#else
/* Non-fork fallback (Windows / MS-DOS): isolated child invocations via @rsp files. */
static void write_rsp_arg(FILE *f, const char *s)
{
	int need_q = !*s;
	const char *p;
	for (p = s; *p; p++)
		if (is_space_ch((unsigned char)*p) || *p == '"' || *p == '\'')
			need_q = 1;
	if (!need_q) {
		fputs(s, f);
		return;
	}
	if (!strchr(s, '"')) {
		fprintf(f, "\"%s\"", s);
		return;
	}
	if (!strchr(s, '\'')) {
		fprintf(f, "'%s'", s);
		return;
	}
	/* Contains both " and ': emit adjacent quoted segments that rsp_expand_file concatenates. */
	p = s;
	while (*p) {
		if (*p == '"') {
			fputs("'\"'", f);
			p++;
		} else {
			fputc('"', f);
			while (*p && *p != '"')
				fputc(*p++, f);
			fputc('"', f);
		}
	}
}

static int write_rsp_file_nf(const char *path, int argc, char **argv, long sub_workers)
{
	FILE *f = fopen(path, "wb");
	int i;
	if (!f)
		return -1;
	for (i = 1; i < argc; i++) {
		if (i > 1)
			fputc('\n', f);
		write_rsp_arg(f, argv[i]);
	}
	if (sub_workers > 0) {
		if (argc > 1)
			fputc('\n', f);
		fprintf(f, "--workers\n%ld", sub_workers);
	}
	fputc('\n', f);
	return fclose(f) == 0 ? 0 : -1;
}

static int run_jobs_nofork(mux_job *jobs, int njobs, long global_workers)
{
	int i, first_err = 0;
#ifdef CTIL_HAVE_WIN32
	char tdir[MAX_PATH];
	DWORD tdlen = GetTempPathA(sizeof tdir, tdir);
	int max_slots = (int)(global_workers > 1 ? global_workers : 1);
	int n_uncached = 0, next_q = 0, active = 0;
	int *queue = malloc((size_t)(njobs ? njobs : 1) * sizeof *queue);
	HANDLE *procs;
	int *slot_job;
	char (*rsp_paths)[MAX_PATH];
	char (*out_paths)[MAX_PATH];
	char (*err_paths)[MAX_PATH];
	if (!queue) {
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	if (!tdlen || tdlen >= sizeof tdir)
		strcpy(tdir, ".\\");
	if (max_slots > MAXIMUM_WAIT_OBJECTS)
		max_slots = MAXIMUM_WAIT_OBJECTS;
	for (i = 0; i < njobs; i++)
		if (!jobs[i].done)
			queue[n_uncached++] = i;
	if (max_slots > n_uncached)
		max_slots = n_uncached;
	if (has_profile_collision(jobs, njobs))
		max_slots = 1;
	if (max_slots < 1)
		max_slots = 1;
	procs = calloc((size_t)max_slots, sizeof *procs);
	slot_job = calloc((size_t)max_slots, sizeof *slot_job);
	rsp_paths = calloc((size_t)max_slots, sizeof *rsp_paths);
	out_paths = calloc((size_t)max_slots, sizeof *out_paths);
	err_paths = calloc((size_t)max_slots, sizeof *err_paths);
	if (!procs || !slot_job || !rsp_paths || !out_paths || !err_paths) {
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	while (active > 0 || (next_q < n_uncached && !first_err)) {
		while (!first_err && active < max_slots && next_q < n_uncached) {
			int jidx = queue[next_q++];
			char cmdline[MAX_PATH * 2 + 32];
			SECURITY_ATTRIBUTES sa;
			STARTUPINFOA si;
			PROCESS_INFORMATION pi;
			HANDLE ho, he;
			long sub = (!jobs[jidx].workers_explicit && max_slots > 1)
				       ? (global_workers / max_slots >= 1 ? global_workers / max_slots : 1)
				       : 0;
			snprintf(rsp_paths[active], MAX_PATH, "%sctil_mux_%ld_%d.rsp", tdir, (long)_getpid(), jidx);
			snprintf(out_paths[active], MAX_PATH, "%sctil_mux_%ld_%d.out", tdir, (long)_getpid(), jidx);
			snprintf(err_paths[active], MAX_PATH, "%sctil_mux_%ld_%d.err", tdir, (long)_getpid(), jidx);
			if (write_rsp_file_nf(rsp_paths[active], jobs[jidx].cmd_argv.n, jobs[jidx].cmd_argv.v, sub) != 0) {
				first_err = 1;
				break;
			}
			memset(&sa, 0, sizeof sa);
			sa.nLength = sizeof sa;
			sa.bInheritHandle = TRUE;
			ho = CreateFileA(out_paths[active], GENERIC_WRITE,
					 FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, &sa, CREATE_ALWAYS,
					 FILE_ATTRIBUTE_TEMPORARY, NULL);
			he = CreateFileA(err_paths[active], GENERIC_WRITE,
					 FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, &sa, CREATE_ALWAYS,
					 FILE_ATTRIBUTE_TEMPORARY, NULL);
			if (ho == INVALID_HANDLE_VALUE || he == INVALID_HANDLE_VALUE) {
				if (ho != INVALID_HANDLE_VALUE)
					CloseHandle(ho);
				if (he != INVALID_HANDLE_VALUE)
					CloseHandle(he);
				_unlink(rsp_paths[active]);
				_unlink(out_paths[active]);
				_unlink(err_paths[active]);
				first_err = 1;
				break;
			}
			snprintf(cmdline, sizeof cmdline, "\"%s\" \"@%s\"", ctil_argv0 ? ctil_argv0 : "ctil",
				 rsp_paths[active]);
			memset(&si, 0, sizeof si);
			si.cb = sizeof si;
			si.dwFlags = STARTF_USESTDHANDLES;
			si.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
			si.hStdOutput = ho;
			si.hStdError = he;
			memset(&pi, 0, sizeof pi);
			if (!CreateProcessA(NULL, cmdline, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi)) {
				CloseHandle(ho);
				CloseHandle(he);
				_unlink(rsp_paths[active]);
				_unlink(out_paths[active]);
				_unlink(err_paths[active]);
				first_err = 1;
				break;
			}
			CloseHandle(ho);
			CloseHandle(he);
			CloseHandle(pi.hThread);
			procs[active] = pi.hProcess;
			slot_job[active] = jidx;
			active++;
		}
		if (active == 0)
			break;
		{
			DWORD w = WaitForMultipleObjects((DWORD)active, procs, FALSE, INFINITE);
			int done_s;
			DWORD ec = 1;
			int jidx;
			unsigned char *ob, *eb;
			size_t on = 0, en = 0;
			if (w == WAIT_FAILED || w < WAIT_OBJECT_0 || w >= WAIT_OBJECT_0 + (DWORD)active) {
				fprintf(stderr, "ctil: --mux: WaitForMultipleObjects failed (%lu)\n",
					(unsigned long)GetLastError());
				first_err = 1;
				for (i = 0; i < active; i++) {
					WaitForSingleObject(procs[i], INFINITE);
					CloseHandle(procs[i]);
					_unlink(rsp_paths[i]);
					_unlink(out_paths[i]);
					_unlink(err_paths[i]);
				}
				active = 0;
				break;
			}
			done_s = (int)(w - WAIT_OBJECT_0);
			jidx = slot_job[done_s];
			GetExitCodeProcess(procs[done_s], &ec);
			CloseHandle(procs[done_s]);
			ob = ctil_read_whole(out_paths[done_s], &on);
			if (ob) {
				cap_append(&jobs[jidx].cap_out, &jobs[jidx].cap_out_n, &jobs[jidx].cap_out_cap,
					   (const char *)ob, on);
				free(ob);
			}
			eb = ctil_read_whole(err_paths[done_s], &en);
			if (eb) {
				cap_append(&jobs[jidx].cap_err, &jobs[jidx].cap_err_n, &jobs[jidx].cap_err_cap,
					   (const char *)eb, en);
				free(eb);
			}
			_unlink(rsp_paths[done_s]);
			_unlink(out_paths[done_s]);
			_unlink(err_paths[done_s]);
			jobs[jidx].status = (int)ec;
			jobs[jidx].done = 1;
			if (ec != 0 && !first_err)
				first_err = (int)ec;
			active--;
			if (done_s < active) {
				procs[done_s] = procs[active];
				slot_job[done_s] = slot_job[active];
				memcpy(rsp_paths[done_s], rsp_paths[active], MAX_PATH);
				memcpy(out_paths[done_s], out_paths[active], MAX_PATH);
				memcpy(err_paths[done_s], err_paths[active], MAX_PATH);
			}
		}
	}
	free(queue);
	free(procs);
	free(slot_job);
	free(rsp_paths);
	free(out_paths);
	free(err_paths);
	for (i = 0; i < njobs; i++)
		flush_job_streams(&jobs[i]);
#else
	(void)global_workers;
	for (i = 0; i < njobs; i++) {
		if (jobs[i].done) {
			flush_job_streams(&jobs[i]);
			continue;
		}
		if (!first_err) {
			char rpath[128], cmd[512];
			int rc;
			snprintf(rpath, sizeof rpath, "ctil_mux_%d.rsp", i);
			if (write_rsp_file_nf(rpath, jobs[i].cmd_argv.n, jobs[i].cmd_argv.v, 0) != 0) {
				first_err = 1;
				continue;
			}
			snprintf(cmd, sizeof cmd, "\"%s\" \"@%s\"", ctil_argv0 ? ctil_argv0 : "ctil", rpath);
			rc = system(cmd);
			remove(rpath);
			if (rc != 0)
				first_err = rc;
		}
	}
#endif
	return first_err;
}
#endif

static int run_single_job_inproc(mux_job *jobs, int njobs, int only_idx, const struct load_plan *shared_plan)
{
	mux_job *j = &jobs[only_idx];
	jmp_buf top;
	int i, rc;
	if (!worker_is_child())
		for (i = 0; i < only_idx; i++)
			flush_job_streams(&jobs[i]);
	gc_init(&top);
	ctil_opt = j->opt;
	ctil_prefix = j->prefix;
	ctil_time_on = j->time_on;
	ctil_cache_verify = j->cache_verify;
	ctil_apply_gpu_opts(&ctil_opt);
	worker_set_argv(j->cmd_argv.n, j->cmd_argv.v);
	runcache_command(j->cmd_argv.n, j->cmd_argv.v);
	if (ctil_opt.profile && !worker_is_child())
		prof_start(ctil_opt.profile, ctil_opt.profile_us ? ctil_opt.profile_us : 1000);
	lisp_init_symbols();
	add_feature(":CTIL");
	ctil_err_jmp = &top;
	if (CTIL_SETJMP(top)) {
		worker_fail(ctil_err_msg);
		fprintf(stderr, "ctil: %s\n", ctil_err_msg);
		return 1;
	}
	if (j->cache && !worker_is_child() && !ctil_opt.profile && (!ctil_opt.gpu_plan || ctil_opt.gpu_cal)) {
		int nall = 2 + shared_plan->nfiles + j->plan.nfiles + (ctil_opt.gpu_cal ? 1 : 0);
		char **all = malloc((size_t)nall * sizeof *all);
		int k, at = 0, taken;
		if (!all) {
			fputs("ctil: --mux: out of memory\n", stderr);
			exit(1);
		}
		all[at++] = (char *)j->prelude;
		all[at++] = (char *)ctil_lisp_paths[1];
		for (k = 0; k < shared_plan->nfiles; k++)
			all[at++] = shared_plan->files[k];
		for (k = 0; k < j->plan.nfiles; k++)
			all[at++] = j->plan.files[k];
		if (ctil_opt.gpu_cal)
			all[at++] = (char *)ctil_opt.gpu_cal;
		taken = runcache_take(j->cache, j->cache_max, j->mode_key, j->outp, j->res, j->prefix, at, all);
		free(all);
		if (taken) {
			for (i = only_idx + 1; i < njobs; i++)
				flush_job_streams(&jobs[i]);
			return 0;
		}
	}
	ctil_init_runtime();
	if (ctil_opt.gpu_cal && !ctil_gpu_load_cal(ctil_opt.gpu_cal))
		ctil_error(ABSENT, "--gpu-cal %s: cannot read calibration", ctil_opt.gpu_cal);
	ctil_load_started_with(j->prelude);
	ctil_load_started_with(ctil_lisp_paths[1]);
	SYM_VALUE(intern("*PACKAGE*")) = pkg_user->obj;
	ctil_exec_load_plan(shared_plan);
	ctil_exec_load_plan(&j->plan);
	rc = exec_job_action(j);
	if (rc == 0 && !worker_is_child()) {
		runcache_keep();
		ctil_time_report();
		prof_report();
	}
	if (!worker_is_child())
		for (i = only_idx + 1; i < njobs; i++)
			flush_job_streams(&jobs[i]);
	return rc;
}

#ifdef CTIL_HAVE_FORK
static char *read_tmpfile_all(FILE *f, size_t *out_n)
{
	long sz;
	char *buf;
	*out_n = 0;
	if (!f)
		return NULL;
	if (fseek(f, 0, SEEK_END) != 0)
		return NULL;
	sz = ftell(f);
	if (sz <= 0)
		return NULL;
	if (fseek(f, 0, SEEK_SET) != 0)
		return NULL;
	buf = malloc((size_t)sz + 1);
	if (!buf) {
		fputs("ctil: --mux: out of memory reading shared output\n", stderr);
		exit(1);
	}
	*out_n = fread(buf, 1, (size_t)sz, f);
	buf[*out_n] = '\0';
	return buf;
}
#endif

int ctil_mux_run(int argc, char **argv)
{
	str_vec owned = {NULL, 0, 0};
	str_vec global_opts = {NULL, 0, 0};
	str_vec shared_args = {NULL, 0, 0};
	str_vec *job_vecs = NULL;
	int njobs = 0, jcap = 0;
	const char *mux_prelude = ctil_lisp_paths[0], *mux_cache = NULL;
	long mux_cache_max = 0;
	int mux_cache_verify = 0;
	int cli_has_prelude = 0, cli_has_cache = 0, cli_has_cache_max = 0, cli_has_cache_verify = 0;
	int mux_pos = -1, i, k;
	struct ctil_opts base_opt;
	int base_time_on = 0, base_workers_explicit = 0;
	struct load_plan shared_plan;
	mux_job *jobs = NULL;
	int nshared_all = 0;
	char **shared_files = NULL;
	unsigned char **shared_bytes = NULL;
	size_t *shared_lens = NULL;
	char *shared_out = NULL, *shared_err = NULL;
	size_t shared_out_n = 0, shared_err_n = 0;
	int n_uncached = 0, only_uncached = -1;
	int ret = 0;

	/* Locate --mux; everything before it is global options */
	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "--mux")) {
			mux_pos = i;
			break;
		}
		sv_push(&global_opts, argv[i]);
	}
	if (mux_pos < 0 || mux_pos + 1 >= argc)
		mux_usage();

	/* Parse --mux top-level options until --shared, --job, or manifest/shared files */
	i = mux_pos + 1;
	for (;;) {
		if (i + 1 < argc && !strcmp(argv[i], "--cache")) {
			mux_cache = argv[i + 1];
			cli_has_cache = 1;
			i += 2;
		} else if (i < argc && !strcmp(argv[i], "--cache-verify")) {
			mux_cache_verify = 1;
			cli_has_cache_verify = 1;
			i++;
		} else if (i + 1 < argc && !strcmp(argv[i], "--cache-max")) {
			mux_cache_max = ctil_cache_max_arg(argv[i + 1]);
			cli_has_cache_max = 1;
			i += 2;
		} else if (i + 1 < argc && !strcmp(argv[i], "-P")) {
			mux_prelude = argv[i + 1];
			cli_has_prelude = 1;
			i += 2;
		} else if (i < argc && (!strcmp(argv[i], "--workers") || !strcmp(argv[i], "--set") ||
					!strcmp(argv[i], "--gc-stress") || !strcmp(argv[i], "--independent") ||
					!strcmp(argv[i], "--gpu-cal") || !strcmp(argv[i], "--gpu-backends") ||
					!strcmp(argv[i], "--profile") || !strcmp(argv[i], "--profile-us") ||
					!strcmp(argv[i], "--emit-parts")) &&
			   i + 1 < argc) {
			sv_push(&global_opts, argv[i]);
			sv_push(&global_opts, argv[i + 1]);
			i += 2;
		} else if (i < argc && (!strcmp(argv[i], "--time") || !strcmp(argv[i], "--gc-stats") ||
					!strcmp(argv[i], "--indep-debug") || !strcmp(argv[i], "--recognise") ||
					!strcmp(argv[i], "--multi-target") || !strcmp(argv[i], "--plan-debug") ||
					!strcmp(argv[i], "--gpu-plan") || !strcmp(argv[i], "--gpu-stats"))) {
			sv_push(&global_opts, argv[i]);
			i++;
		} else
			break;
	}
	if (i >= argc)
		mux_usage();

	/* Check if inline (--shared / --job) or manifest file */
	{
		int has_job_flag = 0;
		for (k = i; k < argc; k++)
			if (!strcmp(argv[k], "--job")) {
				has_job_flag = 1;
				break;
			}
		if (!has_job_flag) {
			str_vec man_opts = {NULL, 0, 0};
			if (i + 1 != argc)
				mux_usage();
			parse_manifest(argv[i], &owned, &man_opts, &shared_args, &job_vecs, &njobs, &mux_prelude,
				       cli_has_prelude, &mux_cache, cli_has_cache, &mux_cache_max, cli_has_cache_max,
				       &mux_cache_verify, cli_has_cache_verify);
			/* Manifest opt directives come before CLI global_opts so CLI options take precedence. */
			if (man_opts.n > 0) {
				str_vec merged = {NULL, 0, 0};
				for (k = 0; k < man_opts.n; k++)
					sv_push(&merged, man_opts.v[k]);
				for (k = 0; k < global_opts.n; k++)
					sv_push(&merged, global_opts.v[k]);
				free(global_opts.v);
				global_opts = merged;
			}
			free(man_opts.v);
		} else {
			int cur_job = -1;
			for (k = i; k < argc; k++) {
				if (!strcmp(argv[k], "--shared") && cur_job < 0)
					continue;
				if (!strcmp(argv[k], "--job")) {
					if (njobs == jcap) {
						jcap = jcap ? jcap * 2 : 16;
						job_vecs = realloc(job_vecs, (size_t)jcap * sizeof *job_vecs);
						if (!job_vecs) {
							fputs("ctil: --mux: out of memory\n", stderr);
							exit(1);
						}
					}
					memset(&job_vecs[njobs], 0, sizeof job_vecs[njobs]);
					cur_job = njobs++;
				} else if (cur_job < 0) {
					sv_push(&shared_args, argv[k]);
				} else {
					sv_push(&job_vecs[cur_job], argv[k]);
				}
			}
		}
	}
	if (njobs <= 0) {
		fputs("ctil: --mux: no jobs specified\n", stderr);
		exit(2);
	}

	/* Parse base global options */
	memset(&base_opt, 0, sizeof base_opt);
	base_opt.workers = 1;
	{
		str_vec gtmp = {NULL, 0, 0};
		int gargc;
		sv_push(&gtmp, (char *)(ctil_argv0 ? ctil_argv0 : "ctil"));
		for (k = 0; k < global_opts.n; k++)
			sv_push(&gtmp, global_opts.v[k]);
		sv_push(&gtmp, NULL);
		gargc = gtmp.n - 1;
		ctil_take_options_into(&gargc, gtmp.v, &base_opt, &base_time_on, &base_workers_explicit);
		if (gargc > 1) {
			fprintf(stderr, "ctil: --mux: unexpected option '%s'\n", gtmp.v[1]);
			exit(2);
		}
		free(gtmp.v);
	}

	shared_plan = ctil_parse_load_plan(shared_args.n, shared_args.v, 0);
	jobs = calloc((size_t)njobs, sizeof *jobs);
	if (!jobs) {
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	for (i = 0; i < njobs; i++)
		parse_one_job(&jobs[i], i, &global_opts, &shared_args, &shared_plan, &job_vecs[i], mux_prelude,
			      mux_cache, mux_cache_max, mux_cache_verify);

	/* Preload shared file bytes once for runcache pre-probe and child rc.loaded seeding */
	nshared_all = 2 + shared_plan.nfiles;
	shared_files = calloc((size_t)nshared_all, sizeof *shared_files);
	shared_bytes = calloc((size_t)nshared_all, sizeof *shared_bytes);
	shared_lens = calloc((size_t)nshared_all, sizeof *shared_lens);
	if (!shared_files || !shared_bytes || !shared_lens) {
		fputs("ctil: --mux: out of memory\n", stderr);
		exit(1);
	}
	shared_files[0] = (char *)mux_prelude;
	shared_files[1] = (char *)ctil_lisp_paths[1];
	for (k = 0; k < shared_plan.nfiles; k++)
		shared_files[2 + k] = shared_plan.files[k];
	{
		int need_shared_bytes = 0;
		for (i = 0; i < njobs; i++)
			if (jobs[i].cache)
				need_shared_bytes = 1;
		if (need_shared_bytes) {
			for (k = 0; k < nshared_all; k++)
				shared_bytes[k] = ctil_read_whole(shared_files[k], &shared_lens[k]);
		}
	}

	/* Phase 1: Fast runcache pre-probe for every job BEFORE initializing Lisp or loading shared files */
	for (i = 0; i < njobs; i++) {
		mux_job *j = &jobs[i];
		if (!worker_is_child() && j->cache && !j->cache_verify && !j->opt.profile &&
		    (!j->opt.gpu_plan || j->opt.gpu_cal) && !strcmp(j->prelude, mux_prelude)) {
			int njf = 0;
			char **jf = job_files_with_cal(j, &njf);
			struct ctil_opts saved_opt = ctil_opt;
			ctil_opt = j->opt;
			if (runcache_mux_try_take(j->cache, j->cache_max, j->mode_key, j->outp, j->res, j->prefix,
						  nshared_all, shared_files, shared_bytes, shared_lens, njf, jf,
						  &j->cap_out, &j->cap_out_n, &j->cap_err, &j->cap_err_n)) {
				j->done = 1;
				j->status = 0;
			}
			ctil_opt = saved_opt;
			free(jf);
		}
		if (!j->done) {
			n_uncached++;
			only_uncached = i;
		}
	}

	/* All jobs served from cache! */
	if (n_uncached == 0) {
		if (!worker_is_child())
			for (i = 0; i < njobs; i++)
				flush_job_streams(&jobs[i]);
		ret = 0;
		goto cleanup;
	}

	/* Single uncached job: run directly in-process with zero fork overhead */
	if (n_uncached == 1) {
		ret = run_single_job_inproc(jobs, njobs, only_uncached, &shared_plan);
		goto cleanup;
	}

#ifdef CTIL_HAVE_FORK
	/* Phase 2: Load shared prefix ONCE into warm state, then fork parallel CoW children */
	{
		jmp_buf top;
		int any_warm = 0;
		FILE *cap_out_f = NULL, *cap_err_f = NULL;
		int saved_out = -1, saved_err = -1;
		for (i = 0; i < njobs; i++) {
			if (jobs[i].done)
				continue;
			if (strcmp(jobs[i].prelude, mux_prelude) != 0 || jobs[i].cache_verify)
				jobs[i].needs_cold = 1;
			else
				any_warm = 1;
		}
		if (any_warm) {
			gc_init(&top);
			ctil_opt = base_opt;
			ctil_time_on = base_time_on;
			lisp_init_symbols();
			add_feature(":CTIL");
			fflush(stdout);
			fflush(stderr);
			cap_out_f = tmpfile();
			cap_err_f = tmpfile();
			if (cap_out_f && cap_err_f) {
				saved_out = dup(1);
				saved_err = dup(2);
				if (saved_out >= 0 && saved_err >= 0) {
					dup2(fileno(cap_out_f), 1);
					dup2(fileno(cap_err_f), 2);
				} else {
					if (saved_out >= 0)
						close(saved_out);
					if (saved_err >= 0)
						close(saved_err);
					saved_out = saved_err = -1;
				}
			}
			ctil_err_jmp = &top;
			if (CTIL_SETJMP(top)) {
				worker_fail(ctil_err_msg);
				fflush(stdout);
				fflush(stderr);
				if (saved_out >= 0) {
					dup2(saved_out, 1);
					close(saved_out);
				}
				if (saved_err >= 0) {
					dup2(saved_err, 2);
					close(saved_err);
				}
				shared_out = read_tmpfile_all(cap_out_f, &shared_out_n);
				shared_err = read_tmpfile_all(cap_err_f, &shared_err_n);
				if (cap_out_f)
					fclose(cap_out_f);
				if (cap_err_f)
					fclose(cap_err_f);
				if (shared_out && shared_out_n > 0)
					fwrite(shared_out, 1, shared_out_n, stdout);
				if (shared_err && shared_err_n > 0)
					fwrite(shared_err, 1, shared_err_n, stderr);
				fflush(stdout);
				fflush(stderr);
				fprintf(stderr, "ctil: %s\n", ctil_err_msg);
				ret = 1;
				goto cleanup;
			}
			ctil_init_runtime();
			digest_mux_record_start();
			runcache_mux_record_start();
			ctil_load_started_with(mux_prelude);
			ctil_load_started_with(ctil_lisp_paths[1]);
			SYM_VALUE(intern("*PACKAGE*")) = pkg_user->obj;
			ctil_exec_load_plan(&shared_plan);
			digest_mux_record_stop();
			runcache_mux_record_stop();
			fflush(stdout);
			fflush(stderr);
			if (saved_out >= 0) {
				dup2(saved_out, 1);
				close(saved_out);
			}
			if (saved_err >= 0) {
				dup2(saved_err, 2);
				close(saved_err);
			}
			shared_out = read_tmpfile_all(cap_out_f, &shared_out_n);
			shared_err = read_tmpfile_all(cap_err_f, &shared_err_n);
			if (cap_out_f)
				fclose(cap_out_f);
			if (cap_err_f)
				fclose(cap_err_f);
		}
		for (i = 0; i < njobs; i++) {
			if (jobs[i].done || jobs[i].needs_cold)
				continue;
			if (digest_mux_setting_conflict(&jobs[i].opt))
				jobs[i].needs_cold = 1;
		}
		ret = run_jobs_fork(jobs, njobs, base_opt.workers, nshared_all, shared_files, shared_bytes,
				    shared_lens, shared_out, shared_out_n, shared_err, shared_err_n);
	}
#else
	ret = run_jobs_nofork(jobs, njobs, base_opt.workers);
#endif

cleanup:
	free(shared_out);
	free(shared_err);
	for (k = 0; k < nshared_all; k++)
		free(shared_bytes[k]);
	free(shared_files);
	free(shared_bytes);
	free(shared_lens);
	for (i = 0; i < njobs; i++) {
		ctil_free_load_plan(&jobs[i].plan);
		free(jobs[i].opt.keyed);
		free(jobs[i].cap_out);
		free(jobs[i].cap_err);
		for (k = 0; k < jobs[i].cmd_argv.n; k++)
			free(jobs[i].cmd_argv.v[k]);
		free(jobs[i].cmd_argv.v);
		free(job_vecs[i].v);
	}
	free(jobs);
	free(job_vecs);
	ctil_free_load_plan(&shared_plan);
	free(base_opt.keyed);
	free(global_opts.v);
	free(shared_args.v);
	for (k = 0; k < owned.n; k++)
		free(owned.v[k]);
	free(owned.v);
	return ret;
}
