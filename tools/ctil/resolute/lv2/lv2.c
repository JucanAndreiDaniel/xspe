/* lv2.c - the lv2 resolute's core: the PS3's own operating system as a kit's host, by LV2's syscalls alone.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * What the console cannot give is refused, said once by name, and answers as "not there", as dos.c does.
 *
 * The program's folder (argv[0]'s: /dev_hdd0/game/<id>/USRDIR for one installed) holds what is the user's:
 *   xspe.txt      options, for the XMB passes none: each line one option, its value after the first blank
 *                 ("--scale 2"), or a file's name; a line that starts with # is a comment. The options that LV2
 *                 gives come after them
 *   xspe.log      the run's text, line by line as it is said, each with the seconds since the start before it; the run
 *                 before is xspe.old.log. Its last line is "exit status N", or "starts PATH" where another program
 *                 came in its place: a log without either is of a program that LV2 ended (an exception of the CPU)
 *   fs/           the guest's files (saves), unless --fs-root names another folder
 *
 * A folder can have more programs than EBOOT.BIN, which is the one that the system starts: a menu, bar.self, and the
 * programs that it starts. Each has options and a log of its own name (kit.gba: kit.gba.txt, kit.gba.log). When one that
 * the menu started ends, the menu is started again, but where the system asked for the end. L3 and R3 held for a second
 * end it. Such a program is a plain signed one, not a store's (NPDRM) as EBOOT.BIN is: a console of 4.92 starts the
 * first from a running program and not the second, so nobody comes back to EBOOT.BIN (tests/lv2/spawn.c).
 *
 * Guest memory is one area of CTIL_MEM_WINDOW bytes of addresses. LV2 has no pages that come when touched, so only
 * the parts that the build names have memory behind them: CTIL_LV2_PARTS, a list of { offset, MiB }. An access
 * anywhere else in the window ends the run with its offset (mem_watch).
 */
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "ctilrt.h"
#include "lv2.h"
#include "lv2sc.h"
#include "lv2prx.h"
#include "lv2core.h"
#include "concodes.h"
#include "standstill.h"
#include "lv2parts.h" /* CTIL_LV2_PARTS, the build's (cmake/lv2plat.cmake) */

uint8_t *CTIL_N(mem);
uint8_t *CTIL_N(wmem);
#ifndef CTIL_HAVE_HOST_VAR_STOP_SIGNAL
volatile int32_t lv2_stop;
#endif

#define SELF_BYTES 512u  /* the program's folder */
#define PATH_BYTES 1024u /* a path LV2 takes, its 0 included (CELL_FS_MAX_FS_PATH_LENGTH) */

static char self_dir[SELF_BYTES];

/* the program is one that the folder's menu starts */
int32_t lv2_second;

/* ---- LV2's files: the calls the rest is made of. Each answers 0 or more, or LV2's error, negative ---- */

/* CellFsStat (src/sys/ps3/lv2/fs.lisp, cell-fs-stat): 52 bytes, its 64-bit words on 4 */
struct __attribute__((packed, aligned(4))) lv2_stat {
	uint32_t mode;
	int32_t uid, gid;
	int64_t atime, mtime, ctime;
	uint64_t size, blksize;
};
#define S_FMT 0170000u
#define S_DIR 0040000u

/* ---- conhost.h's files over LV2's ---- */

static uint32_t fs_said; /* LV2's own number behind the last code of fs_error, for log_open */

/* LV2's error as host_fs_*'s code */
static int32_t fs_error(int64_t r)
{
	fs_said = (uint32_t)r;
	switch ((uint32_t)r) {
	case LV2_ENOENT: return CON_FS_ENOENT;
	case LV2_EEXIST: return CON_FS_EEXIST;
	case LV2_EISDIR: return CON_FS_EISDIR;
	case LV2_EBADF: return CON_FS_EBADF;
	case LV2_ENFILE:
	case LV2_EMFILE: return CON_FS_EMFILE;
	case LV2_EINVAL: return CON_FS_EINVAL;
	case LV2_ENOTDIR: return CON_FS_ENOTDIR;
	case LV2_ENOTEMPTY: return CON_FS_ENOTEMPTY;
	}
	return CON_FS_EIO;
}

/* the error of LV2's that stands for the code QUIET, 0 for none */
static uint32_t quiet_error(int32_t quiet)
{
	return quiet == CON_FS_ENOENT ? LV2_ENOENT : quiet == CON_FS_EEXIST ? LV2_EEXIST : 0;
}

static int64_t fs_answer(int64_t r) { return r < 0 ? fs_error(r) : r; }

static int64_t gfs_open(const char *path, uint32_t flags)
{
	int32_t fd = -1;
	/* that a file is not there is for the caller to say */
	int64_t r = LV2_CALL(LV2_ENOENT, path, sys_fs_open, lv2_ptr(path), flags, lv2_ptr(&fd),
			     flags & CON_O_CREATE ? 0666 : 0, 0, 0);
	if (r)
		return fs_error(r);
	/* a new file is everybody's to read (the FTP server's): the mode given to the open is not enough for LV2
	   [PSL1GHT] (ppu/librt/open.c). A FAT drive has no modes, so what this answers does not matter */
	if (flags & CON_O_CREATE)
		LV2_SC(sys_fs_chmod, lv2_ptr(path), 0666);
	return fd;
}

static int64_t gfs_seek(int32_t fd, int64_t off, uint32_t whence)
{
	uint64_t pos = 0;
	int64_t r = LV2_CALL(0, "a file's position", sys_fs_lseek, fd, off, whence, lv2_ptr(&pos));
	return r ? fs_error(r) : (int64_t)pos;
}

static int64_t gfs_size(int32_t fd)
{
	struct lv2_stat st = { 0 };
	int64_t r = LV2_CALL(0, "a file's size", sys_fs_fstat, fd, lv2_ptr(&st));
	return r ? fs_error(r) : (int64_t)st.size;
}

/* up to N bytes -> the bytes read, fewer at the file's end only */
static int64_t gfs_read(int32_t fd, void *p, uint64_t n)
{
	uint64_t done = 0;
	while (done < n) {
		uint64_t k = 0;
		int64_t r = LV2_CALL(0, "a file's bytes", sys_fs_read, fd, lv2_ptr((uint8_t *)p + done), n - done,
				     lv2_ptr(&k));
		if (r)
			return fs_error(r);
		if (k == 0)
			break;
		done += k;
		lv2_heartbeat();
	}
	return (int64_t)done;
}

/* all N bytes -> N; a call that takes none and gives no error is CON_FS_EINVAL here */
static int64_t gfs_write(int32_t fd, const void *p, uint64_t n)
{
	uint64_t done = 0;
	while (done < n) {
		uint64_t k = 0;
		int64_t r = LV2_CALL(0, "a file's bytes", sys_fs_write, fd, lv2_ptr((const uint8_t *)p + done), n - done,
				     lv2_ptr(&k));
		if (r)
			return fs_error(r);
		if (k == 0)
			return CON_FS_EINVAL;
		done += k;
	}
	return (int64_t)done;
}

static int64_t gfs_close(int32_t fd) { return fs_answer(LV2_CALL(0, "a file", sys_fs_close, fd)); }
static int64_t gfs_sync(int32_t fd, const char *what) { return fs_answer(LV2_CALL(0, what, sys_fs_fsync, fd)); }

static int64_t gfs_stat(const char *path, int *is_dir, uint64_t *size, int32_t quiet)
{
	struct lv2_stat st = { 0 };
	int64_t r = LV2_CALL(quiet_error(quiet), path, sys_fs_stat, lv2_ptr(path), lv2_ptr(&st));
	if (r)
		return fs_error(r);
	*is_dir = (st.mode & S_FMT) == S_DIR;
	*size = st.size;
	return 0;
}

static int64_t gfs_mkdir(const char *path, int32_t quiet)
{
	return fs_answer(LV2_CALL(quiet_error(quiet), path, sys_fs_mkdir, lv2_ptr(path), 0777));
}

static int64_t gfs_unlink(const char *path, int32_t quiet)
{
	return fs_answer(LV2_CALL(quiet_error(quiet), path, sys_fs_unlink, lv2_ptr(path)));
}

/* LV2 renames onto no file that is there [RPCS3] (lv2/sys_fs.cpp, facts only) */
static int64_t gfs_rename(const char *from, const char *to, int32_t quiet)
{
	return fs_answer(LV2_CALL(quiet_error(quiet), from, sys_fs_rename, lv2_ptr(from), lv2_ptr(to)));
}

static int64_t gfs_opendir(const char *path, uint64_t *dir, int32_t quiet)
{
	int32_t fd = -1;
	int64_t r = LV2_CALL(quiet_error(quiet), path, sys_fs_opendir, lv2_ptr(path), lv2_ptr(&fd));
	*dir = (uint64_t)fd;
	return fs_answer(r);
}

static int64_t gfs_readdir(uint64_t dir, char name[256], int *is_dir)
{
	/* CellFsDirent (src/sys/ps3/lv2/fsdir.lisp, cell-fs-dirent): type 1 is a folder */
	struct {
		uint8_t type, len;
		char name[256];
	} e = { 0, 0, { 0 } };
	uint64_t got = 0;
	int64_t r = LV2_CALL(0, "a folder", sys_fs_readdir, (int32_t)dir, lv2_ptr(&e), lv2_ptr(&got));
	if (r)
		return fs_error(r);
	if (got == 0)
		return 0;
	memcpy(name, e.name, 256);
	*is_dir = e.type == 1;
	return 1;
}

static void gfs_closedir(uint64_t dir) { LV2_CALL(0, "a folder", sys_fs_closedir, (int32_t)dir); }

#ifdef CTIL_LV2_LISP_HOST
#define CON_NO_HOST_FILES
#endif
#define CON_SYSTEM "LV2"
#define CON_PATH_BYTES PATH_BYTES
#define CON_PATH_DRIVE 1
static void con_fatal(const char *what, const char *where) { lv2_fatal(what, where); }
static void con_tty(int err, const char *buf, unsigned n)
{
	uint32_t done = 0;
	LV2_SC(sys_tty_write, err ? 1 : 0, lv2_ptr(buf), n, lv2_ptr(&done));
}
static uint64_t con_usec(void) { return lv2_usec(); }
static const char *con_dir(void) { return self_dir; }

#include "conhost.h"

/* ---- the console, under the names the resolute's other files use ---- */

void lv2_flush(void) { con_flush(); }
void lv2_putc(int c) { con_putc(c); }
void lv2_puts(const char *s) { text_puts(s); }

#define REFUSE(what)                                                                                                   \
	do {                                                                                                           \
		static unsigned said_;                                                                                 \
		text_refuse("LV2", what, &said_);                                                                      \
	} while (0)

int64_t lv2_answer(const char *call, uint32_t nr, const char *what, uint32_t expected, int64_t r)
{
	if ((int32_t)r >= 0 || (uint32_t)r == expected)
		return r;
	CTIL_N(host_fresh_line)();
	lv2_puts(CTIL_NAME ": ");
	lv2_puts(call);
	if (nr) {
		lv2_puts(" (");
		put_num(nr, 10, 1);
		lv2_putc(')');
	}
	lv2_puts(" answered ");
	put_num((uint32_t)r, 16, 8);
	lv2_puts(": ");
	lv2_puts(what);
	lv2_putc('\n');
	return r;
}

#define DIR_TMP "/dev_hdd0/tmp"
static void log_open(void)
{
	uint32_t said;
	fs_said = LV2_EINVAL; /* a folder whose name leaves no room for the log's: no call is made */
	if (!log_open_in(self_dir))
		return;
	said = fs_said;
	LV2_CALL(LV2_EEXIST, DIR_TMP, sys_fs_mkdir, lv2_ptr(DIR_TMP), 0777);
	if (log_open_in(DIR_TMP) == 0) {
		lv2_puts(CTIL_NAME ": the log is in " DIR_TMP ", for ");
		lv2_puts(self_dir);
		lv2_puts(" takes none: ");
		put_num(said, 16, 8);
		lv2_putc('\n');
	}
}

/* ---- the clock: the time base ---- */

uint64_t lv2_tick_hz;

uint64_t lv2_ticks(void)
{
	uint64_t t;
	/* a time base whose low half reads 0 is read again [PSL1GHT] (ppu/include/ppu-asm.h, __gettime) */
	do
		__asm__ __volatile__("mftb %0" : "=r"(t));
	while ((uint32_t)t == 0);
	return t;
}

/* ticks * 10^6 / Hz in two parts: no overflow for 2^64 / 10^6 ticks */
uint64_t lv2_usec(void)
{
	uint64_t t = lv2_ticks();
	return t / lv2_tick_hz * 1000000u + t % lv2_tick_hz * 1000000u / lv2_tick_hz;
}

/* the clock of a device's waits: any origin (12.5 ns resolution from mftb on PS3) */
uint64_t CTIL_N(host_dev_now_ns)(void)
{
	uint64_t t = lv2_ticks();
	if (lv2_tick_hz == 0)
		return 0;
	if (lv2_tick_hz <= 10000000000ull)
		return (t / lv2_tick_hz) * 1000000000ull + ((t % lv2_tick_hz) * 1000000000ull) / lv2_tick_hz;
	return lv2_usec() * 1000ull;
}

uint64_t CTIL_N(host_real_usec)(void) { return lv2_usec() - usec_start + 1; }

uint64_t CTIL_N(host_time_usec)(uint32_t clock)
{
	uint64_t sec = 0, nsec = 0;
	if (clock == 0)
		return lv2_usec() - usec_start;
	if (LV2_CALL(0, "the date", sys_time_get_current_time, lv2_ptr(&sec), lv2_ptr(&nsec)))
		lv2_fatal("the date: sys_time_get_current_time failed", "host_time_usec");
	return sec * 1000000u + nsec / 1000u;
}

void CTIL_N(host_sleep_usec)(uint64_t us)
{
	lv2_flush();
	/* 32 bits of microseconds a call, about 71 minutes */
	while (us > 0) {
		uint64_t step = us > 0xFFFFFFFFu ? 0xFFFFFFFFu : us;
		if (LV2_CALL(0, "a sleep", sys_timer_usleep, step))
			return;
		us -= step;
	}
}

/* ---- the end ---- */

static int32_t exit_status;

void CTIL_N(host_exit_status)(int32_t status) { exit_status = status; }
#ifndef CTIL_HOST_BODY_HOST_STOP_REQUESTED
int32_t CTIL_N(host_stop_requested)(void) { return lv2_stop; }
#endif

/* ---- another program in the place of this one ---- */

/* sysPrxForUser's: ARGV and ENVP are arrays of 32-bit addresses with a 0 at their end; the new program has PATH before
 * ARGV's. Only an error comes back, and it does not say which. The priority and the stack (1 MiB) are what the
 * console's homebrew gives [PSL1GHT] (samples/network/ps3load/source/main.c) */
LV2_PRX(void, sys_game_process_exitspawn2, uint32_t path, uint32_t argv, uint32_t envp, uint32_t data, uint32_t size, int32_t priority, uint64_t flags);
enum { START_PRIORITY = 1001, START_STACK_1M = 0x70, LEAVE_US = 5000000 };

static const char menu_name[] = "bar.self";

static void (*closers[8])(void);
static uint32_t closers_n;
static uint32_t closing;
static int step_verbose = 1;
static volatile uint32_t leaving; /* the number of the exit/start guard that goes on, 0 for none */
static uint32_t leave_seq;
static int leave_dying;
static volatile uint32_t watchdog_beat;
static volatile uint32_t beat_from; /* the code that beat last */
static uint64_t main_storage;       /* r13 of the thread that runs the machine */
static volatile uint32_t watchdog_stop_req;
static uint32_t watchdog_secs;
/* --hang-guard: a run with no sign of life for so long ends. The slowest that worked on a console took 2.5 s a frame
 * (an interpreted N64), and a start 2 s before its first one */
enum { GUARD_SECS = 60 };
static uint32_t guard_secs = GUARD_SECS;
static int guard_given;
static int watchdog_running;
static struct still watched;

/* when lv2rsx.c is linked, non-blocking atomic RSX context release for emergency/watchdog exits */
extern void lv2rsx_emergency_close(void) __attribute__((weak));

static void leave_watch(void *start);
static void last_start(void);

void lv2_closer(void (*close)(void))
{
	uint32_t i;
	for (i = 0; i < closers_n; i++)
		if (closers[i] == close)
			return;
	if (closers_n == sizeof closers / sizeof closers[0])
		lv2_fatal("more than 8 parts of the host are to be closed", "lv2_closer");
	closers[closers_n++] = close;
}

void lv2_step(const char *what)
{
	if (!step_verbose)
		return;
	lv2_puts(CTIL_NAME ": ");
	lv2_puts(what);
	lv2_putc('\n');
	log_sync();
}

static uint64_t thread_storage(void)
{
	uint64_t r13;
	__asm__ __volatile__("mr %0, 13" : "=r"(r13));
	return r13;
}

/* the machine's thread alone: another one that goes on (a sound's, a pad's) says nothing of the run */
void lv2_heartbeat(void)
{
	if (thread_storage() != main_storage)
		return;
	beat_from = (uint32_t)(uintptr_t)__builtin_return_address(0);
	__atomic_fetch_add(&watchdog_beat, 1u, __ATOMIC_RELAXED);
}

/* what changes while the run gets on: the beats, and the run loop's own words, one of which changes with each of its
 * turns (src/run/machine.lisp, WATCHDOG-STEP) */
static uint64_t life_sign(void)
{
	uint64_t sign = __atomic_load_n(&watchdog_beat, __ATOMIC_RELAXED);
#ifdef CTIL_HAVE_HOST_VAR_RUN_FRAMES
	sign += __atomic_load_n(&CTIL_N(run_frames), __ATOMIC_RELAXED) << 40;
	sign += __atomic_load_n(&CTIL_N(run_still_us), __ATOMIC_RELAXED);
#endif
	return sign;
}

static void close_all(int verbose)
{
	if (__atomic_exchange_n(&closing, 1u, __ATOMIC_ACQ_REL))
		return;
	step_verbose = verbose;
	while (closers_n) {
		void (*fn)(void) = closers[--closers_n];
		fn();
	}
	step_verbose = 1;
	__atomic_store_n(&closing, 0u, __ATOMIC_RELEASE);
}

/* the menu's path in BUF -> 1 when this program's end starts it again */
static int menu_again(char *buf)
{
	int is_dir = 0;
	uint64_t size = 0;
	return lv2_second && lv2_stop != LV2_STOP_SYSTEM && path_join(buf, self_dir, menu_name) == 0 &&
	       gfs_stat(buf, &is_dir, &size, CON_FS_ENOENT) == 0;
}

/* the end of a run that cannot go on: tear down RSX/window/audio/pads under a bounded guard before _sys_process_exit(70)
 * so a fault never leaves the console hung with an active RSX context */
static __attribute__((noreturn)) void die(void)
{
	static uint32_t die_once;
	__atomic_store_n(&watchdog_stop_req, 1u, __ATOMIC_RELEASE);
	last_start();
	if (!__atomic_exchange_n(&die_once, 1u, __ATOMIC_ACQ_REL)) {
		if (closers_n) {
			uint64_t id = 0;
			uint32_t seq = __atomic_add_fetch(&leave_seq, 1u, __ATOMIC_ACQ_REL);
			leave_dying = 1;
			leaving = seq;
			lv2_thread_start(&id, leave_watch, (void *)(uintptr_t)seq, 500, 0x4000, "leave");
			close_all(0);
			leaving = 0;
		}
		log_end(70);
	} else if (lv2rsx_emergency_close) {
		lv2rsx_emergency_close();
	}
	lv2_exit(70);
}

/* the return addresses from the frame at SP up: a frame's first word is the frame above, whose third is where the
 * code that made this one goes on (the ELFv2 ABI, "The Stack Frame"). llvm-symbolizer names them from the kit */
static void say_calls(uint64_t sp)
{
	unsigned n;
	lv2_puts(CTIL_NAME ": called from");
	for (n = 0; n < 24 && sp && !(sp & 15) && sp < 0xFFFFFFF0u; n++) {
		uint64_t up = *(const uint64_t *)(uintptr_t)sp;
		if (up <= sp || up >= 0xFFFFFFE0u)
			break;
		lv2_putc(' ');
		put_num(*(const uint64_t *)(uintptr_t)(up + 16), 16, 8);
		sp = up;
	}
	lv2_putc('\n');
}

static void say_when(void)
{
	lv2_puts(CTIL_NAME ": after ");
	put_num((lv2_usec() - usec_start) / 1000u, 10, 1);
	lv2_puts(" ms\n");
}

void lv2_fatal(const char *what, const char *where)
{
	static int dying;
	/* a fault while the last words are said: what is said by now is in the log */
	if (dying++)
		die();
	CTIL_N(host_console_error)(1);
	CTIL_N(host_fresh_line)();
	lv2_puts(CTIL_NAME ": ");
	lv2_puts(what);
	lv2_puts(" at ");
	lv2_puts(where);
	lv2_putc('\n');
	say_calls((uint64_t)(uintptr_t)__builtin_frame_address(0));
	say_when();
	/* the guest's files are left as they are: a save being replaced keeps its old contents (host_fs_close) */
	die();
}

#if CTIL_KIT_EBCDIC != CTIL_EXEC_EBCDIC
void CTIL_N(trap_host)(const char *what, const char *where)
{
	CTIL_N(host_fresh_line)();
	lv2_puts(CTIL_NAME ": trap:\n");
	lv2_fatal(what, where);
}
#endif

void CTIL_N(trap)(const char *what, const char *where)
{
	char wbuf[256], lbuf[256];
	CTIL_N(host_fresh_line)();
	lv2_puts(CTIL_NAME ": trap:\n");
	lv2_fatal(ctil_kit_str(what, wbuf, sizeof wbuf), ctil_kit_str(where, lbuf, sizeof lbuf));
}

void CTIL_N(host_mem_outside)(uint32_t ea)
{
	CTIL_N(host_fresh_line)();
	lv2_puts(CTIL_NAME ": guest memory offset ");
	put_num(ea, 16, 8);
	lv2_puts(" is past the window\n");
	lv2_fatal("an access outside guest memory", "host_mem_outside");
}

/* ---- threads and their locks ---- */

/* liblv2 makes a thread, starts it and ends it: a thread's storage has an area of the firmware's own in front (its
 * modules keep the thread's id and errno there), which it alone lays out. The rest is LV2's */
LV2_PRX(int32_t, sys_ppu_thread_create, uint32_t id, uint32_t entry, uint64_t arg, int32_t prio, uint64_t stack, uint64_t flags, uint32_t name);
LV2_PRX(void, sys_ppu_thread_exit, uint64_t status);

/* a thread's floating point as C has it: round to nearest, no exceptions, and denormals kept in the vector unit
 * too, whose NJ bit (VSCR) flushes them when it is set */
static void fp_init(void)
{
	double zero = 0.0;
	__asm__ __volatile__("mtfsf 0xFF, %0" : : "f"(zero));
	__asm__ __volatile__("vspltisw 0, 0\n\tmtvscr 0" : : : "v0");
}

/* what a thread's entry takes: one word, and the descriptor is the same for all */
struct thread_start {
	void (*fn)(void *);
	void *arg;
};
#define THREADS_MAX 16u
static struct thread_start thread_starts[THREADS_MAX];
static uint32_t thread_count;

__attribute__((used)) static void thread_enter(uint64_t start)
{
	const struct thread_start *s = (const struct thread_start *)(uintptr_t)start;
	fp_init();
	s->fn(s->arg);
	sys_ppu_thread_exit(0);
}
LV2_OPD(lv2_thread_opd, thread_enter);

int64_t lv2_thread_start(uint64_t *id, void (*fn)(void *), void *arg, int32_t prio, uint32_t stack, const char *name)
{
	struct thread_start *s;
	uint32_t slot = __atomic_fetch_add(&thread_count, 1, __ATOMIC_RELAXED);
	if (slot >= THREADS_MAX)
		lv2_fatal("more than 16 threads were started: the last is", name);
	s = &thread_starts[slot];
	s->fn = fn;
	s->arg = arg;
	return lv2_answer("sys_ppu_thread_create", 0, name, 0,
			  sys_ppu_thread_create(lv2_ptr(id), lv2_ptr(&lv2_thread_opd), lv2_ptr(s), prio, stack,
						1 /* joinable */, lv2_ptr(name)));
}

int64_t lv2_thread_join(uint64_t id)
{
	uint64_t status = 0;
	return LV2_CALL(0, "a thread's end", sys_ppu_thread_join, id, lv2_ptr(&status));
}

/* the way out: a program that is still there LEAVE_US after it was to go ends, and the system's menu comes back */
static void leave_watch(void *start)
{
	LV2_SC(sys_timer_usleep, LEAVE_US);
	if (leaving != (uint32_t)(uintptr_t)start)
		return;
	if (lv2rsx_emergency_close)
		lv2rsx_emergency_close();
	step_verbose = 1;
	lv2_step(leave_dying ? "teardown did not finish in 5 seconds: this one ends"
			     : "the next program did not come in 5 seconds: this one ends");
	last_start();
	lv2_exit(70);
}

/* the thread that looks for a sign of life every 50 ms, before the main thread in LV2's order. It has two limits
 * (standstill.h): --hang-guard's, on by default, ends the program, and the menu is back; --rsx-watchdog's, off by
 * default, starts the console again (sys_sm_shutdown, 379), for runs with nobody beside it */
enum { WATCHDOG_POLL_US = 50000u, LV2_SM_SOFT_REBOOT = 0x0200u };
#ifndef CTIL_LV2_LAST_US /* a test's is shorter */
#define CTIL_LV2_LAST_US 10000000u
#endif

/* a program that asked to end and is still there: on a console of 4.92 one of two runs with the same fault did not come
 * back from _sys_process_exit, and nothing but the button on the case ended that. Where LV2 stops this thread before it
 * hangs, this does not help either */
static void last_resort(void *arg)
{
	(void)arg;
	LV2_SC(sys_timer_usleep, CTIL_LV2_LAST_US);
	step_verbose = 1;
	lv2_step("the program was to end and did not: the console starts again");
	if (lv2rsx_emergency_close)
		lv2rsx_emergency_close();
	LV2_CALL(0, "the last way out", sys_sm_shutdown, LV2_SM_SOFT_REBOOT, 0, 0);
	log_end(70);
	lv2_exit(70);
}

static void last_start(void)
{
	static uint32_t once;
	uint64_t id = 0;
	if (guard_secs && !__atomic_exchange_n(&once, 1u, __ATOMIC_ACQ_REL))
		lv2_thread_start(&id, last_resort, NULL, 0, 0x4000, "last");
}

static void stood_still(uint64_t us);

static void watch(void *arg)
{
	(void)arg;
	still_begin(&watched, life_sign(), lv2_usec());
	for (;;) {
		LV2_SC(sys_timer_usleep, WATCHDOG_POLL_US);
		if (__atomic_load_n(&watchdog_stop_req, __ATOMIC_ACQUIRE))
			return;
		switch (still_step(&watched, life_sign(), lv2_usec(), guard_secs * 1000000ull, watchdog_secs * 1000000ull)) {
		case STILL_CLOSE:
			stood_still(watched.us);
			return;
		case STILL_RESET:
			CTIL_N(host_console_error)(1);
			CTIL_N(host_fresh_line)();
			lv2_puts(CTIL_NAME ": RSX watchdog: no heartbeat for ");
			put_num(watchdog_secs, 10, 1);
			lv2_puts(" s; rebooting\n");
			log_sync();
			if (lv2rsx_emergency_close)
				lv2rsx_emergency_close();
			LV2_CALL(0, "RSX watchdog reboot", sys_sm_shutdown, LV2_SM_SOFT_REBOOT, 0, 0);
			log_end(70);
			lv2_exit(70);
		}
	}
}

static void watchdog_start(void)
{
	uint64_t id = 0;
	if ((!watchdog_secs && !guard_secs) || watchdog_running)
		return;
	__atomic_store_n(&watchdog_stop_req, 0u, __ATOMIC_RELEASE);
	if (watchdog_secs) {
		lv2_puts(CTIL_NAME ": RSX watchdog armed for ");
		put_num(watchdog_secs, 10, 1);
		lv2_puts(" s\n");
	}
	if (lv2_thread_start(&id, watch, NULL, 500, 0x4000, "watch") == 0)
		watchdog_running = 1;
	else
		lv2_puts(CTIL_NAME ": no watch: a run that stands still does not end by itself\n");
}

/* the thread ends at its next look. Nobody waits for that: the sound's port, still open, would play its blocks again */
static void watchdog_stop(void)
{
	if (!watchdog_running)
		return;
	__atomic_store_n(&watchdog_stop_req, 1u, __ATOMIC_RELEASE);
	watchdog_running = 0;
	if (guard_given) { /* what a limit is chosen by */
		lv2_puts(CTIL_NAME ": the longest without a sign of life was ");
		put_num(__atomic_load_n(&watched.longest, __ATOMIC_RELAXED) / 1000u, 10, 1);
		lv2_puts(" ms\n");
	}
}

/* the program at PATH in the place of this one, with ARGV (sys_game_process_exitspawn2's); it comes back when that did
 * not start. A kit with a port of cellAudio open went into the call and never ended (a console of 4.92), so all that
 * the modules have open is closed first, each step with a line before it: the log's last one names what hangs */
static void start_other(const char *path, uint32_t argv)
{
	uint64_t id = 0;
	uint32_t seq;
	watchdog_stop();
	seq = __atomic_add_fetch(&leave_seq, 1u, __ATOMIC_ACQ_REL);
	leave_dying = 0;
	leaving = seq;
	lv2_thread_start(&id, leave_watch, (void *)(uintptr_t)seq, 500, 0x4000, "leave");
	close_all(1);
	lv2_puts(CTIL_NAME ": starts ");
	lv2_puts(path);
	lv2_putc('\n');
	log_sync();
	sys_game_process_exitspawn2(lv2_ptr(path), argv, 0, 0, 0, START_PRIORITY, START_STACK_1M);
	leaving = 0;
	lv2_puts(CTIL_NAME ": it did not start\n");
}

/* the thread machinery's host mode: none yet (XSPE_THREADS_HOST off). The guest's threads take turns on this one, so its
 * lock keeps nobody out; its other functions are in no kit without host threads */
void CTIL_N(host_sched_lock)(void) {}
void CTIL_N(host_sched_unlock)(void) {}
void CTIL_N(host_sched_wait)(uint32_t who, uint64_t usec)
{
	(void)who;
	CTIL_N(host_sleep_usec)(usec);
}
void CTIL_N(host_sched_signal)(uint32_t who) { (void)who; }

/* a name's letters in LV2's 8 bytes, the last one 0 */
static void name8(char out[8], const char *name)
{
	unsigned i;
	for (i = 0; i < 8; i++)
		out[i] = i < 7 && *name ? *name++ : 0;
}

/* the attributes (src/sys/ps3/lv2/sync.lisp, sys-mutex-attribute and sys-cond-attribute): the waiter of the highest
 * priority first (2), not recursive (20h), this process's own (200h), not adaptive (2000h) */
int64_t lv2_mutex_make(uint32_t *m, const char *name)
{
	struct {
		uint32_t protocol, recursive, pshared, adaptive;
		uint64_t key;
		uint32_t flags, pad;
		char name[8];
	} a = { .protocol = 2, .recursive = 0x20, .pshared = 0x200, .adaptive = 0x2000 };
	name8(a.name, name);
	return LV2_CALL(0, name, sys_mutex_create, lv2_ptr(m), lv2_ptr(&a));
}
int64_t lv2_mutex_lock(uint32_t m) { return LV2_CALL(0, "a mutex", sys_mutex_lock, m, 0); }
int64_t lv2_mutex_unlock(uint32_t m) { return LV2_CALL(0, "a mutex", sys_mutex_unlock, m); }
int64_t lv2_mutex_free(uint32_t m) { return LV2_CALL(0, "a mutex", sys_mutex_destroy, m); }

int64_t lv2_cond_make(uint32_t *c, uint32_t m, const char *name)
{
	struct {
		uint32_t pshared, flags;
		uint64_t key;
		char name[8];
	} a = { .pshared = 0x200 };
	name8(a.name, name);
	return LV2_CALL(0, name, sys_cond_create, lv2_ptr(c), m, lv2_ptr(&a));
}
int64_t lv2_cond_wait(uint32_t c, uint64_t usec) { return LV2_CALL(LV2_ETIMEDOUT, "a condition", sys_cond_wait, c, usec); }
int64_t lv2_cond_signal(uint32_t c) { return LV2_CALL(0, "a condition", sys_cond_signal, c); }
int64_t lv2_cond_free(uint32_t c) { return LV2_CALL(0, "a condition", sys_cond_destroy, c); }

/* ---- memory ---- */

#define PAGE_1M 0x400u  /* SYS_MEMORY_PAGE_SIZE_1M and _64K (src/sys/ps3/lv2/lv2.lisp) */
#define PAGE_64K 0x200u
#define ACCESS_ANY 0xFu /* SYS_MEMORY_ACCESS_RIGHT_ANY */
/* SPU threads may cause page faults too: LV2 watches no area that they may enter and that does not say so (a PS3 of 4.92,
 * tests/lv2/fault.c). They may enter this one, so that a kit's SPU programs can read guest memory */
#define FAULTS_SPU 0x10000u
#define PROT_RW 0x40000u
#define NO_SHM_KEY 0xFFFF000000000000ull
#define AREA_UNIT 0x10000000u /* an area's size and place are whole 256 MiB */
#define MIB 0x100000u

void *lv2_alloc(uint32_t bytes, int64_t *error)
{
	uint32_t at = 0;
	*error = LV2_CALL(0, "the resolute's own memory", sys_memory_allocate,
			  ((uint64_t)bytes + 0xFFFFu) & ~(uint64_t)0xFFFFu, PAGE_64K, lv2_ptr(&at));
	if (*error)
		return NULL;
	return memset((void *)(uintptr_t)at, 0, bytes);
}

static const struct mem_part {
	uint32_t at, mib;
} mem_parts[] = { CTIL_LV2_PARTS };
#define MEM_PARTS (sizeof mem_parts / sizeof mem_parts[0])

static void say_free(void)
{
	struct {
		uint32_t total, free;
	} info = { 0, 0 };
	if (LV2_CALL(0, "how much memory is free", sys_memory_get_user_memory_size, lv2_ptr(&info)))
		return;
	lv2_puts(CTIL_NAME ": LV2 has ");
	put_num(info.free >> 10, 10, 1);
	lv2_puts(" KiB free of ");
	put_num(info.total >> 10, 10, 1);
	lv2_putc('\n');
}

/* the window's area, in pages of PAGE, and memory behind each part -> its address, or 0 with all of it given back.
 * The memory is mapped with 334, which takes the address: 337, PSL1GHT's, looks for a free one itself */
static uint32_t mem_map(uint32_t page)
{
	uint32_t area = 0, id[MEM_PARTS], got, i;
	uint64_t size = (CTIL_MEM_SIZE + AREA_UNIT - 1) / AREA_UNIT * AREA_UNIT;
	if (LV2_CALL(0, "guest memory's addresses", sys_mmapper_allocate_address, size,
		     page | ACCESS_ANY | FAULTS_SPU, AREA_UNIT, lv2_ptr(&area)))
		return 0;
	for (got = 0; got < MEM_PARTS; got++) {
		const struct mem_part *p = &mem_parts[got];
		if (LV2_CALL(0, "a part of guest memory", sys_mmapper_allocate_shared_memory, NO_SHM_KEY,
			     (uint64_t)p->mib * MIB, page, lv2_ptr(&id[got])))
			break;
		if (LV2_CALL(0, "a part of guest memory", sys_mmapper_map_shared_memory, area + p->at, id[got],
			     PROT_RW)) {
			LV2_CALL(0, "a part of guest memory", sys_mmapper_free_shared_memory, id[got]);
			break;
		}
	}
	if (got == MEM_PARTS)
		return area;
	lv2_puts(CTIL_NAME ": that is the part of ");
	put_num(mem_parts[got].mib, 10, 1);
	lv2_puts(" MiB at offset ");
	put_num(mem_parts[got].at, 16, 8);
	lv2_putc('\n');
	say_free();
	for (i = 0; i < got; i++) {
		uint32_t gone = 0;
		LV2_CALL(0, "a part of guest memory", sys_mmapper_unmap_shared_memory, area + mem_parts[i].at,
			 lv2_ptr(&gone));
		LV2_CALL(0, "a part of guest memory", sys_mmapper_free_shared_memory, id[i]);
	}
	LV2_CALL(0, "guest memory's addresses", sys_mmapper_free_address, area);
	return 0;
}

static void mem_watch_start(uint32_t area);

static void mem_init(void)
{
	const char *page = " in pages of 1 MiB";
	uint32_t area = mem_map(PAGE_1M), i;
	if (!area) {
		page = " in pages of 64 KiB, for LV2 gave none of 1 MiB";
		area = mem_map(PAGE_64K);
		if (!area)
			lv2_fatal("LV2 gives no guest memory, neither in pages of 1 MiB nor of 64 KiB", "mem_init");
	}
	lv2_puts(CTIL_NAME ": guest memory is at ");
	put_num(area, 16, 8);
	lv2_puts(page);
	lv2_putc('\n');
	say_free();
	CTIL_N(mem) = (uint8_t *)(uintptr_t)area;
	for (i = 0; i < MEM_PARTS; i++)
		memset(CTIL_N(mem) + mem_parts[i].at, 0, (size_t)mem_parts[i].mib * MIB);
	mem_watch_start(area);
}

/* -- the watch: LV2 stops a thread that touches an address of the area with no memory behind it and sends an event;
 * the watching thread takes it and says the last words. The event (its key, the address, the thread, the cause) and
 * a stopped thread's registers are [RPCS3]'s, lv2/sys_mmapper.h and lv2/sys_ppu_thread.h (facts only) -- */

#define FAULT_KEY 0xFFFE000000000000ull
static uint32_t watch_queue;
static int mem_watched;
/* what STOOD-STILL asks of this thread: where is the main one? */
enum { ASK_NONE, ASK_OPEN, ASK_TAKEN, ASK_OVER };
static uint32_t where_asked;

struct fault_context { /* sys_ppu_thread_icontext_t */
	uint64_t gpr[32];
	uint32_t cr, pad;
	uint64_t xer, lr, ctr, pc;
};

static void mem_watch(void *arg)
{
	static struct fault_context ctx;
	struct lv2_regs e;
	(void)arg;
	do {
		e = (struct lv2_regs){ .r3 = watch_queue };
		lv2_sc_regs(LV2_NR_sys_event_queue_receive, &e);
		if (e.r3)
			return; /* the queue is gone: the process ends */
	} while (e.r4 != FAULT_KEY);
	if (__atomic_load_n(&where_asked, __ATOMIC_ACQUIRE) != ASK_NONE) {
		uint32_t open = ASK_OPEN;
		if (!__atomic_compare_exchange_n(&where_asked, &open, ASK_TAKEN, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
			return; /* too late: STOOD-STILL is at the end already */
		lv2_puts(CTIL_NAME ": it still touches guest memory, now offset ");
		put_num((uint32_t)e.r5 - lv2_ptr(CTIL_N(mem)), 16, 8);
		lv2_putc('\n');
	} else {
		/* the thread that touched it is stopped, so the console is this one's */
		CTIL_N(host_console_error)(1);
		CTIL_N(host_fresh_line)();
		lv2_puts(CTIL_NAME ": guest memory offset ");
		put_num((uint32_t)e.r5 - lv2_ptr(CTIL_N(mem)), 16, 8);
		lv2_puts(" has no memory behind it (address ");
		put_num((uint32_t)e.r5, 16, 8);
		lv2_puts(")\n");
	}
	if (!LV2_CALL(0, "the stopped thread's registers", sys_ppu_thread_get_page_fault_context, (uint32_t)e.r6,
		      lv2_ptr(&ctx))) {
		lv2_puts(CTIL_NAME ": the access is at ");
		put_num(ctx.pc, 16, 8);
		lv2_puts(", its return address ");
		put_num(ctx.lr, 16, 8);
		lv2_putc('\n');
		say_calls(ctx.gpr[1]);
	}
	say_when();
	die();
}

static void mem_watch_start(uint32_t area)
{
	struct {
		uint32_t protocol;
		int32_t type;
		char name[8];
	} a = { .protocol = 2, .type = 1 /* a PPU thread receives */, .name = "memhole" };
	uint64_t id = 0;
	/* LV2 may refuse it: the run goes on without */
	if (LV2_CALL(0, "the watch on guest memory", sys_event_queue_create, lv2_ptr(&watch_queue), lv2_ptr(&a), 0, 4) ||
	    LV2_CALL(0, "the watch on guest memory", sys_mmapper_enable_page_fault_notification, area, watch_queue) ||
	    lv2_thread_start(&id, mem_watch, NULL, 0, 0x4000, "memhole"))
		lv2_puts(CTIL_NAME ": no watch: an access where guest memory has no part ends the run with no word\n");
	else
		mem_watched = 1;
}

/* the end of a run with no sign of life for US. LV2 tells nobody another thread's registers but for one that a page fault
 * stopped, so guest memory is taken away: a main thread that still touches it stops there, and MEM_WATCH says where and
 * ends the program. One that touches none in 200 ms waits in a call or goes round in code of the host's own */
static void stood_still(uint64_t us)
{
	uint32_t i;
	last_start(); /* first: what comes now may hang as the run does */
	CTIL_N(host_console_error)(1);
	CTIL_N(host_fresh_line)();
	lv2_puts(CTIL_NAME ": the run stood still for ");
	put_num(us / 1000000u, 10, 1);
	lv2_puts(" s, so it ends here (--hang-guard); its last sign of life came from ");
	put_num(beat_from, 16, 8);
#ifdef CTIL_HAVE_HOST_VAR_RUN_FRAMES
	lv2_puts(", its last frame was ");
	put_num(CTIL_N(run_frames), 10, 1);
#endif
	lv2_putc('\n');
	log_sync();
	if (mem_watched) {
		uint32_t open = ASK_OPEN;
		__atomic_store_n(&where_asked, ASK_OPEN, __ATOMIC_RELEASE);
		for (i = 0; i < MEM_PARTS; i++) {
			uint32_t gone = 0;
			LV2_CALL(0, "guest memory, to see who touches it", sys_mmapper_unmap_shared_memory,
				 lv2_ptr(CTIL_N(mem)) + mem_parts[i].at, lv2_ptr(&gone));
		}
		LV2_SC(sys_timer_usleep, 200000u);
		if (!__atomic_compare_exchange_n(&where_asked, &open, ASK_OVER, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
			return; /* MEM_WATCH has it */
		lv2_puts(CTIL_NAME ": it touches no guest memory: it waits in a call, or goes round in the host's own code\n");
	}
	say_when();
	die();
}

/* ---- the command line: xspe.txt's options, then LV2's (conhost.h) ---- */

static const char *program = "";

static int parse_u32(const char *s, uint32_t *out)
{
	uint64_t v = 0;
	if (!s || !*s)
		return -1;
	for (; *s; s++) {
		if (*s < '0' || *s > '9')
			return -1;
		v = v * 10u + (uint64_t)(*s - '0');
		if (v > 0xFFFFFFFFu)
			return -1;
	}
	*out = (uint32_t)v;
	return 0;
}

/* the watching thread's options, N or =N, taken out of args[] (xspe.txt's and the system's) before the machine sees them */
static void args_watch(void)
{
	static const struct {
		const char *name;
		uint32_t *secs;
	} opts[] = { { "--rsx-watchdog", &watchdog_secs }, { "--hang-guard", &guard_secs } };
	uint32_t i = 0, out = 0, k;
	while (i < args_n && strcmp(args[i], "--")) {
		const char *a = args[i++], *val = NULL;
		size_t n = 0;
		for (k = 0; k < sizeof opts / sizeof opts[0]; k++) {
			n = strlen(opts[k].name);
			if (!strncmp(a, opts[k].name, n) && (a[n] == 0 || a[n] == '='))
				break;
		}
		if (k == sizeof opts / sizeof opts[0]) {
			args[out++] = a;
			continue;
		}
		if (a[n] == '=')
			val = a + n + 1;
		else if (i < args_n)
			val = args[i++];
		if (parse_u32(val, opts[k].secs) != 0) {
			lv2_puts(CTIL_NAME ": ");
			lv2_puts(opts[k].name);
			lv2_puts(" takes seconds (0: off), not \"");
			lv2_puts(val ? val : "");
			lv2_puts("\": it is ");
			put_num(*opts[k].secs, 10, 1);
			lv2_putc('\n');
		} else if (opts[k].secs == &guard_secs) {
			guard_given = 1;
		}
	}
	while (i < args_n)
		args[out++] = args[i++];
	args_n = out;
}

/* a kit that recompiles (codelv2.c is in it) on a system that keeps its code from being written: it interprets, and says why */
extern int lv2_code_kept(void) __attribute__((weak));
static void args_interpret(void)
{
	uint32_t i;
	for (i = 0; i < args_n; i++)
		if (!strcmp(args[i], "--interp"))
			return;
	if (!lv2_code_kept || !lv2_code_kept())
		return;
	lv2_puts(CTIL_NAME ": this system lets no program write code (with PS3HEN a console does), so the recompiler cannot run: "
			   "--interp, the guest's program is interpreted\n");
	arg_add("--interp");
}

static int self_unknown;
static void self_find(int argc, char **argv)
{
	const char *slash = NULL;
	if (argc > 0 && argv[0]) {
#ifdef LV2_PROGRAM
		program = LV2_PROGRAM; /* a test's: the PS3's kit calls every program EBOOT.BIN */
#else
		program = argv[0];
#endif
		slash = strrchr(program, '/');
	}
	if (slash && slash != program && (size_t)(slash - program) < sizeof self_dir) {
		size_t n = strlen(slash + 1);
		memcpy(self_dir, program, (size_t)(slash - program));
		self_dir[slash - program] = 0;
		if (strcmp(slash + 1, "EBOOT.BIN") && n && n < sizeof con_name) {
			lv2_second = strcmp(slash + 1, menu_name) != 0;
			strcpy(con_name, slash + 1);
			if (n > 5 && !strcmp(con_name + n - 5, ".self"))
				con_name[n - 5] = 0;
		}
		return;
	}
	strcpy(self_dir, DIR_TMP);
	self_unknown = 1;
}

#ifdef CTIL_LV2_LISP_HOST
/* what src/os/lv2/host.lisp, which has these functions in Lisp, calls */

/* the argument block (src/core/kmd.lisp): an argument that LV2 writes through points into it */
static _Alignas(16) uint8_t arg_block[4096];

static uint8_t *arg_at(uint32_t off, uint32_t bytes)
{
	if (off > sizeof arg_block || bytes > sizeof arg_block - off)
		lv2_fatal("an argument block access past its end", "arg_at");
	return arg_block + off;
}

void CTIL_N(host_dev_arg_set64)(uint32_t off, uint64_t v) { memcpy(arg_at(off, 8), &v, 8); }

uint32_t CTIL_N(host_dev_arg_get32)(uint32_t off)
{
	uint32_t v;
	memcpy(&v, arg_at(off, 4), 4);
	return v;
}

uint64_t CTIL_N(host_dev_arg_get64)(uint32_t off)
{
	uint64_t v;
	memcpy(&v, arg_at(off, 8), 8);
	return v;
}

uint64_t CTIL_N(host_dev_arg_addr)(uint32_t off) { return lv2_ptr(arg_at(off, 0)); }

uint64_t CTIL_N(host_dev_guest_addr)(uint32_t ea, uint32_t n)
{
	if (n > CTIL_N(mem_room)(ea))
		CTIL_N(host_mem_outside)(ea);
	return lv2_ptr(CTIL_MEM_PTR(ea));
}

int64_t CTIL_N(host_lv2_answer)(const char *call, uint32_t nr, const char *what, uint32_t expected, int64_t r)
{
	return lv2_answer(call, nr, what, expected, r);
}

static char file_path[PATH_BYTES];

uint32_t CTIL_N(host_lv2_file_path)(uint32_t name, uint32_t len)
{
	char given[PATH_BYTES];
	if (guest_string(name, len, given))
		return 0;
	if (given[0] == '/')
		memcpy(file_path, given, sizeof file_path);
	else if (path_join(file_path, self_dir, given))
		return 0;
	return lv2_ptr(file_path);
}

int32_t CTIL_N(host_lv2_start)(uint32_t path, uint64_t argv)
{
	static char to[PATH_BYTES];
	(void)path; /* FILE_PATH's address */
	memcpy(to, file_path, sizeof to);
	start_other(to, (uint32_t)argv);
	return -1;
}

int32_t CTIL_N(host_self_dir)(uint32_t ea, uint32_t max)
{
	size_t n = strlen(self_dir);
	if (n > max || n > CTIL_N(mem_room)(ea))
		return -1;
	CTIL_N(host_mem_put)((const uint8_t *)self_dir, ea, (uint32_t)n);
	return (int32_t)n;
}

int64_t CTIL_N(host_lv2_file_answer)(const char *call, uint32_t nr, uint32_t expected, int64_t r)
{
	return lv2_answer(call, nr, file_path, expected, r);
}
#endif

/* ---- the abstract HID and window states, and what a build with no back end of theirs answers ---- */

uint64_t CTIL_N(hid_clock_ns)(void) { return lv2_tick_hz ? lv2_usec() * 1000u : 0; }

#ifndef CTIL_INPUT_NONE
#define CTIL_INPUT_EXTERN /* padlv2.c's */
#endif
#include "../hid/hid.c"
#include "../window/window.c"
#include "framenone.h"

#define CON_REFUSE(what) REFUSE(what)
#include "connone.h"

/* ---- the start ---- */

/* the generated C's constructors, in their order (lv2.ld): liblv2 runs none */
extern void (*__init_array_start[])(void);
extern void (*__init_array_end[])(void);

int main(int argc, char **argv, char **envp)
{
	void (**f)(void);
	char menu[PATH_BYTES];
	int i;
	(void)envp;
	fp_init();
	main_storage = thread_storage();
	for (f = __init_array_start; f < __init_array_end; f++)
		(*f)();
	lv2_tick_hz = (uint64_t)LV2_SC(sys_time_get_timebase_frequency);
	usec_start = lv2_usec();
	self_find(argc, argv);
	log_open();
	lv2_puts(CTIL_NAME ": the program is ");
	lv2_puts(program);
	lv2_putc('\n');
	if (self_unknown)
		lv2_puts(CTIL_NAME ": that is no path of LV2's: the options and the files are in " DIR_TMP "\n");
	args_file();
	for (i = 1; i < argc; i++)
		arg_add(argv[i]);
	args_watch();
	args_interpret();
	mem_init();
	watchdog_start();
	CTIL_N(main)();
	watchdog_stop();
	lv2_flush();
	fs_close_all();
	/* (a run that was asked to end has the status of a signal, and nothing is wrong with it) */
	if (lv2_stop && exit_status == 128 + lv2_stop)
		exit_status = 0;
	if (menu_again(menu)) {
		lv2_puts(CTIL_NAME ": the run is over, status ");
		CTIL_N(host_write_dec)(exit_status);
		lv2_putc('\n');
		start_other(menu, 0); /* back here, the end is the system's menu */
	}
	last_start();
	close_all(0);
	log_end(exit_status);
	return exit_status; /* the process's exit is liblv2's (start.c) */
}
