/* unix.c - the unix resolute's out-of-line host functions and start-up.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#define _DEFAULT_SOURCE /* glibc: mmap flags and clock_gettime under -std=c99 */
#define _FILE_OFFSET_BITS 64
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <pthread.h>
#include <sched.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#if defined(__linux__)
#include <sys/syscall.h>
#endif
#include <time.h>
#include <unistd.h>

#include "ctilrt.h"
#include "unix.h"
#ifdef CTIL_HAVE_SDL3
#include "sdl3.h"
#endif

uint8_t *CTIL_N(mem);

void CTIL_N(trap)(const char *what, const char *where)
{
	fflush(stdout);
	fprintf(stderr, CTIL_NAME ": trap: %s at %s\n", what, where);
	abort();
}

/* where the console text goes: stdout, or stderr while it is an error's (host_console_error) */
static int console_error;
#define CONSOLE (console_error ? stderr : stdout)

void CTIL_N(host_write_string)(const char *s) { fputs(s, CONSOLE); }
void CTIL_N(host_write_dec)(int64_t x) { fprintf(CONSOLE, "%" PRId64, x); }
void CTIL_N(host_write_udec)(uint64_t x) { fprintf(CONSOLE, "%" PRIu64, x); }
void CTIL_N(host_write_hex)(uint64_t x, uint8_t digits) { fprintf(CONSOLE, "%0*" PRIX64, (int)digits, x); }
void CTIL_N(host_newline)(void) { putc('\n', CONSOLE); }

/* The file a setting names (KIT_<SETTING>=PATH), opened: one that does not open is said, with the setting, the
 * path, why, and what the run does WITHOUT it */
static FILE *setting_file(const char *setting, const char *path, const char *mode, const char *without)
{
	FILE *f = fopen(path, mode);
	if (!f)
		fprintf(stderr, CTIL_NAME ": " CTIL_ENV_PREFIX "%s=%s: cannot open it (%s): %s\n", setting, path,
			strerror(errno), without);
	return f;
}

/* A setting whose one word is none (VAR its variable, KIT_<SETTING>) -> 1 when it says none. Another word is
 * said once, with what the run does WITH it as it is */
static int setting_none(const char *var, int *said, const char *with)
{
	const char *v = getenv(var);
	if (!v || !*v)
		return 0;
	if (!strcmp(v, "none"))
		return 1;
	if (!*said) {
		*said = 1;
		fprintf(stderr, CTIL_NAME ": %s=%s: the one value it takes is none: %s\n", var, v, with);
	}
	return 0;
}

/* what a save state's load adds to the host's monotonic clock, so the guest's clock goes on from the saved one
 * on another boot (where the host's starts again from 0) */
static int64_t guest_clock_shift_ns;

/* the guest's clock: the host's monotonic nanoseconds, shifted */
static uint64_t guest_clock_ns(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000000u + (uint64_t)ts.tv_nsec + (uint64_t)guest_clock_shift_ns;
}

uint64_t CTIL_N(host_timebase)(void)
{
	uint64_t ns = guest_clock_ns();
	/* 79 800 000 ticks per second */
	return ns / 1000000000u * 79800000u + ns % 1000000000u * 798u / 10000u;
}

uint64_t CTIL_N(host_a64_counter)(void)
{
	uint64_t ns = guest_clock_ns();
	/* 19 200 000 ticks per second */
	return ns / 1000000000u * 19200000u + ns % 1000000000u * 192u / 10000u;
}

uint64_t CTIL_N(host_a32_counter)(void) { return CTIL_N(host_a64_counter)(); }

/* ---- host files (src/lib/hosts.lisp) ---- */

#define HOST_FILE_MAX 16
static int host_fd[HOST_FILE_MAX] = {-1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1};
static int CTIL_N(argc);
static char **CTIL_N(argv);
static char last_opened[4096]; /* the host file opened last: the image a disc key is for */

/* the LEN guest bytes at EA as a NUL-terminated string in BUF; 0 if too long */
static char *guest_string(uint32_t ea, uint32_t len, char *buf, size_t size)
{
	uint32_t i;
	if (len >= size)
		return NULL;
	for (i = 0; i < len; i++)
		buf[i] = (char)*CTIL_N(mem_at)((uint32_t)(ea + i));
	buf[len] = 0;
	return buf;
}

int32_t CTIL_N(host_file_open)(uint32_t path, uint32_t len)
{
	char name[4096];
	int h, fd;
	if (!guest_string(path, len, name, sizeof name))
		return -1;
	for (h = 0; h < HOST_FILE_MAX && host_fd[h] >= 0; h++)
		;
	if (h == HOST_FILE_MAX)
		return -6;
	fd = open(name, O_RDONLY);
	if (fd < 0)
		return -1;
	host_fd[h] = fd;
	snprintf(last_opened, sizeof last_opened, "%s", name);
	return h;
}

static int host_file_fd(uint32_t h) { return h < HOST_FILE_MAX ? host_fd[h] : -1; }

int64_t CTIL_N(host_file_size)(uint32_t h)
{
	struct stat st;
	int fd = host_file_fd(h);
	if (fd < 0)
		return -4;
	if (fstat(fd, &st) != 0)
		return -5;
	return (int64_t)st.st_size;
}

int64_t CTIL_N(host_file_read)(uint32_t h, uint64_t off, uint32_t ea, uint32_t n)
{
	int fd = host_file_fd(h);
	uint64_t done = 0, room = CTIL_N(mem_room)(ea);
	if (fd < 0)
		return -4;
	if (n > room)
		n = (uint32_t)room;
	while (done < n) {
		ssize_t k = pread(fd, CTIL_N(mem) + ea + done, (size_t)(n - done), (off_t)(off + done));
		if (k < 0)
			return -5;
		if (k == 0)
			break;
		done += (uint64_t)k;
	}
	return (int64_t)done;
}

int32_t CTIL_N(host_file_close)(uint32_t h)
{
	int fd = host_file_fd(h);
	if (fd < 0)
		return -4;
	close(fd);
	host_fd[h] = -1;
	return 0;
}

void CTIL_N(host_write_bytes)(uint32_t ea, uint32_t len)
{
	uint32_t i;
	for (i = 0; i < len; i++)
		putchar(*CTIL_N(mem_at)((uint32_t)(ea + i)));
}

int32_t CTIL_N(host_arg)(uint32_t i, uint32_t ea, uint32_t max)
{
	size_t n;
	if ((int64_t)i + 1 >= CTIL_N(argc))
		return -1;
	n = strlen(CTIL_N(argv)[i + 1]);
	if (n > max)
		n = max;
	if (n > CTIL_N(mem_room)(ea))
		n = (size_t)CTIL_N(mem_room)(ea);
	memcpy(CTIL_N(mem) + ea, CTIL_N(argv)[i + 1], n);
	return (int32_t)n;
}

/* 32 hex digits -> 16 bytes at guest EA; 0, or -1 when S is not that */
static int32_t put_hex_key(const char *s, uint32_t ea)
{
	int i;
	if (!s || strlen(s) != 32)
		return -1;
	for (i = 0; i < 16; i++) {
		unsigned v;
		if (sscanf(s + 2 * i, "%2x", &v) != 1)
			return -1;
		*CTIL_N(mem_at)((uint32_t)(ea + i)) = (uint8_t)v;
	}
	return 0;
}

/* ---- the PS3 loader's host interfaces (src/sys/ps3/loader/hosts.lisp) ---- */

/* the first 32 characters of the file PATH (a .dkey holds the key as hex) */
static int read_key_file(const char *path, char *hex)
{
	FILE *f = fopen(path, "rb");
	size_t k;
	if (!f)
		return -1;
	k = fread(hex, 1, 32, f);
	fclose(f);
	hex[k] = 0;
	return k == 32 ? 0 : -1;
}

/* the disc key, in this order: $KIT_DISC_KEY as 32 hex digits, or the name of
 * a .dkey file; else <dir>/<image name>.dkey, the image being the host file
 * opened last (the loader asks right after opening it), <dir> $KIT_KEYS_DIR
 * or else the directory "keys" beside the image. The key is never printed. */
int32_t CTIL_N(host_disc_key)(uint32_t ea)
{
	const char *k = getenv(CTIL_ENV("DISC_KEY")), *dir = getenv(CTIL_ENV("KEYS_DIR"));
	char hex[33], path[8192], image[4096], *base, *dot;
	int n;
	if (k && *k)
		return put_hex_key(k, ea) == 0 || (read_key_file(k, hex) == 0 && put_hex_key(hex, ea) == 0) ? 0 : -1;
	if (!last_opened[0])
		return -1;
	snprintf(image, sizeof image, "%s", last_opened);
	base = strrchr(image, '/');
	if (base)
		*base++ = 0;
	else
		base = image;
	dot = strrchr(base, '.');
	if (dot)
		*dot = 0;
	if (dir && *dir)
		n = snprintf(path, sizeof path, "%s/%s.dkey", dir, base);
	else
		n = snprintf(path, sizeof path, "%s/keys/%s.dkey", base == image ? "." : image, base);
	/* a path cut short would name another file: no key, not that file's */
	if (n < 0 || (size_t)n >= sizeof path)
		return -1;
	return read_key_file(path, hex) == 0 && put_hex_key(hex, ea) == 0 ? 0 : -1;
}

/* an NPDRM license: $KIT_RAP_DIR/<content id>.rap, else $KIT_KLICENSEE
 * (32 hex digits) */
int32_t CTIL_N(host_npdrm_license)(uint32_t cid, uint32_t ea)
{
	const char *dir = getenv(CTIL_ENV("RAP_DIR"));
	char id[49], path[4096];
	if (dir && guest_string(cid, 48, id, sizeof id)) {
		FILE *f;
		snprintf(path, sizeof path, "%s/%s.rap", dir, id);
		f = fopen(path, "rb");
		if (f) {
			uint8_t rap[16];
			size_t k = fread(rap, 1, 16, f);
			fclose(f);
			if (k == 16) {
				memcpy(CTIL_N(mem_at)(ea + 15) - 15, rap, 16);
				return 1;
			}
		}
	}
	return put_hex_key(getenv(CTIL_ENV("KLICENSEE")), ea) == 0 ? 2 : -1;
}

/* ---- the host interfaces of src/sys/ps3/lv2 (hosts.lisp, fsdir.lisp, audio.lisp) ---- */

void CTIL_N(host_hle_log)(uint32_t what, const char *module, const char *name, uint32_t id)
{
	switch (what) {
	case 0: printf("hle: unknown NID %s 0x%08" PRIX32 "\n", module, id); break;
	case 1: printf("hle: TODO %s::%s (0x%08" PRIX32 ")\n", module, name, id); break;
	case 2: printf("lv2: unknown syscall %" PRIu32 "\n", id); break;
	default: printf("lv2: TODO syscall %" PRIu32 " %s\n", id, name); break;
	}
}

/* the TTY on stdout, or appended to the file $KIT_TTY_OUT when it is set */
uint32_t CTIL_N(host_tty_write)(uint32_t ch, uint32_t ea, uint32_t len)
{
	static FILE *tty;
	static int opened;
	uint32_t i;
	(void)ch;
	if (!opened) {
		const char *path = getenv(CTIL_ENV("TTY_OUT"));
		opened = 1;
		tty = path && *path ? setting_file("TTY_OUT", path, "ab", "the guest's TTY goes to stdout") : NULL;
	}
	for (i = 0; i < len; i++)
		putc(*CTIL_N(mem_at)((uint32_t)(ea + i)), tty ? tty : stdout);
	if (tty)
		fflush(tty);
	return len;
}

/* clock 0: monotonic microseconds since the first query; 1: since the epoch */
uint64_t CTIL_N(host_time_usec)(uint32_t clock)
{
	static uint64_t start;
	static int started;
	struct timespec ts;
	uint64_t us;
	if (clock != 0) {
		clock_gettime(CLOCK_REALTIME, &ts);
		return (uint64_t)ts.tv_sec * 1000000u + (uint64_t)ts.tv_nsec / 1000u;
	}
	clock_gettime(CLOCK_MONOTONIC, &ts);
	us = (uint64_t)ts.tv_sec * 1000000u + (uint64_t)ts.tv_nsec / 1000u;
	if (!started) {
		start = us;
		started = 1;
	}
	return us - start;
}

/* the run loop stops on *hle-stop*; the line matches the reference */
void CTIL_N(host_process_exit)(int32_t status)
{
	printf("process exit %" PRId32 "\n", status);
	fflush(stdout);
}

/* -- scripted pad 0: a pad script, the control mode -- */

/* CellPadData's digital bytes: digital1 in bits 0-7, digital2 in bits 8-15
   (the sdl3 resolute's mapping) */
static const struct {
	const char *name;
	uint32_t bit;
} pad_names[] = {
	{"select", 0x01}, {"l3", 0x02}, {"r3", 0x04}, {"start", 0x08}, {"up", 0x10}, {"right", 0x20},
	{"down", 0x40}, {"left", 0x80}, {"l2", 0x100}, {"r2", 0x200}, {"l1", 0x400}, {"r1", 0x800},
	{"triangle", 0x1000}, {"circle", 0x2000}, {"cross", 0x4000}, {"square", 0x8000},
};

static int pad_scripted;                /* a script or the control mode drives pad 0 */
static uint32_t pad_digital, pad_axes = 0x80808080u;
static FILE *pad_script, *pad_log;
static char pad_line[512];
static int pad_pending;                 /* pad_line holds the next script line */
static uint64_t pad_line_frame;
static uint64_t pad_frame;              /* the frame the last command applied at */
static uint64_t pad_touch[2];           /* the touch panels: host_pointer's value, 0 when not touched */

static uint32_t pad_axis(const char *v)
{
	double x = atof(v);
	long b = (long)(128.0 + x * 127.5);
	return (uint32_t)(b < 0 ? 0 : b > 255 ? 255 : b);
}

/* a place 0..1 across the window as host_pointer's 0..65535 */
static uint64_t pad_place(const char *v)
{
	double x = atof(v);
	long b = (long)(x * 65535.0 + 0.5);
	return (uint64_t)(b < 0 ? 0 : b > 65535 ? 65535 : b);
}

/* one pad command: press NAME, release NAME, stick L|R X Y (-1..1, y down
   positive), touch front|rear X Y (0..1 from the top left), untouch
   front|rear, neutral -> 0, or -1 when it is not a pad command */
static int pad_command(const char *line)
{
	char verb[32], a[32], b[32], c[32];
	size_t i;
	int n = sscanf(line, "%31s %31s %31s %31s", verb, a, b, c);
	if (n >= 2 && (!strcmp(verb, "press") || !strcmp(verb, "release"))) {
		for (i = 0; i < sizeof pad_names / sizeof pad_names[0]; i++)
			if (!strcmp(a, pad_names[i].name)) {
				if (verb[0] == 'p')
					pad_digital |= pad_names[i].bit;
				else
					pad_digital &= ~pad_names[i].bit;
				return 0;
			}
		return -1;
	}
	if (n == 4 && !strcmp(verb, "stick")) {
		uint32_t x = pad_axis(b), y = pad_axis(c);
		if (a[0] == 'L' || a[0] == 'l')
			pad_axes = (pad_axes & 0xFFFF0000u) | x << 8 | y;
		else
			pad_axes = (pad_axes & 0x0000FFFFu) | x << 24 | y << 16;
		return 0;
	}
	if (n == 4 && !strcmp(verb, "touch") && (!strcmp(a, "front") || !strcmp(a, "rear"))) {
		pad_touch[a[0] == 'r'] = (uint64_t)1 << 32 | pad_place(b) << 16 | pad_place(c);
		return 0;
	}
	if (n == 2 && !strcmp(verb, "untouch") && (!strcmp(a, "front") || !strcmp(a, "rear"))) {
		pad_touch[a[0] == 'r'] = 0;
		return 0;
	}
	if (n >= 1 && !strcmp(verb, "neutral")) {
		pad_digital = 0;
		pad_axes = 0x80808080u;
		pad_touch[0] = pad_touch[1] = 0;
		return 0;
	}
	return -1;
}

static void pad_logged(uint64_t frame, const char *line)
{
	if (!pad_log) {
		static int tried;
		const char *path = getenv(CTIL_ENV("CONTROL_LOG"));
		if (!path || !*path || tried)
			return;
		tried = 1;
		pad_log = setting_file("CONTROL_LOG", path, "w", "the pad commands are not logged");
		if (!pad_log)
			return;
	}
	fprintf(pad_log, "%" PRIu64 " %s\n", frame, line);
	fflush(pad_log);
}

/* the pad script ($KIT_PAD_SCRIPT): lines "FRAME COMMAND" in frame order, a
   pad command applied once FRAME flips have happened; # starts a comment */
void CTIL_N(host_pad_script_step)(uint64_t frame)
{
	if (!pad_script && !pad_pending) {
		const char *path = getenv(CTIL_ENV("PAD_SCRIPT"));
		if (!path || !*path || pad_scripted == 2)
			return;
		pad_script = fopen(path, "r");
		pad_scripted = 2;
		if (!pad_script) {
			fprintf(stderr, "pad script %s: cannot open it\n", path);
			return;
		}
	}
	for (;;) {
		if (!pad_pending) {
			char *s;
			if (!pad_script || !fgets(pad_line, sizeof pad_line, pad_script))
				return;
			s = strchr(pad_line, '#');
			if (s)
				*s = 0;
			s = pad_line + strspn(pad_line, " \t");
			if (!*s || *s == '\n')
				continue;
			pad_line_frame = strtoull(s, &s, 10);
			memmove(pad_line, s + strspn(s, " \t"), strlen(s + strspn(s, " \t")) + 1);
			pad_line[strcspn(pad_line, "\n")] = 0;
			pad_pending = 1;
		}
		if (pad_line_frame > frame)
			return;
		if (pad_command(pad_line))
			fprintf(stderr, "pad script: not a pad command: %s\n", pad_line);
		pad_logged(frame, pad_line);
		pad_pending = 0;
	}
}

/* the control mode's next command from stdin. Pad commands are applied here
   and logged with FRAME (the log, $KIT_CONTROL_LOG, is a pad script).
   -> 0 quit (or the end of input), 1 run ARG frames, 2 a pad command done,
   3 shot, 4 status, 5 not a command, 6 save, 7 load (a state: the file in
   control_path), 8 trace ARG frames' draws */
static uint64_t control_arg;
static char control_path[4096]; /* the last save or load command's file */

uint32_t CTIL_N(host_control_read)(uint64_t frame)
{
	char line[512];
	pad_scripted = pad_scripted ? pad_scripted : 1;
	pad_frame = frame;
	if (!fgets(line, sizeof line, stdin))
		return 0;
	line[strcspn(line, "\r\n")] = 0;
	if (!strncmp(line, "run", 3)) {
		control_arg = strtoull(line + 3, NULL, 10);
		if (control_arg == 0)
			control_arg = 1;
		return 1;
	}
	if (!strncmp(line, "trace", 5)) {
		control_arg = strtoull(line + 5, NULL, 10);
		return 8;
	}
	if (!strcmp(line, "quit"))
		return 0;
	if (!strcmp(line, "shot"))
		return 3;
	if (!strcmp(line, "status"))
		return 4;
	if ((!strncmp(line, "save ", 5) || !strncmp(line, "load ", 5)) && line[5]) {
		snprintf(control_path, sizeof control_path, "%s", line + 5);
		return line[0] == 's' ? 6 : 7;
	}
	if (pad_command(line) == 0) {
		pad_logged(frame, line);
		return 2;
	}
	return 5;
}

uint64_t CTIL_N(host_control_arg)(void)
{
	return control_arg;
}

#ifdef CTIL_HAVE_SDL3
/* KIT_INPUT=none: no SDL input */
static int input_none(void)
{
	static int said;
	return setting_none(CTIL_ENV("INPUT"), &said, "the keyboard and the first gamepad are read");
}
#endif

/* pad 0 is connected; its buttons and sticks come from a pad script or the
 * control mode when one drives it, else from SDL 3 (the sdl3 resolute: a
 * gamepad, the window's keyboard) in a build with it, unless $KIT_INPUT is
 * "none"; otherwise nothing is pressed */
static int pad_read(uint32_t port, uint32_t *digital, uint32_t *axes)
{
	if (pad_scripted) {
		*digital = port == 0 ? pad_digital : 0;
		*axes = port == 0 ? pad_axes : 0x80808080u;
		return port == 0 ? 0 : -1;
	}
#ifdef CTIL_HAVE_SDL3
	if (!input_none() && CTIL_N(sdl3_pad)(port, digital, axes) == 0)
		return 0;
#endif
	*digital = 0;
	*axes = 0x80808080u;
	return port == 0 ? 0 : -1;
}

uint64_t CTIL_N(host_pad_state)(uint32_t port)
{
	uint32_t d, a;
	return pad_read(port, &d, &a) == 0 ? (uint64_t)1 << 32 | d : 0;
}

uint32_t CTIL_N(host_pad_axes)(uint32_t port)
{
	uint32_t d, a;
	pad_read(port, &d, &a);
	return a;
}

/* a touch panel: the pad script's or the control mode's touch commands when
 * one drives the pad, else the window's mouse (SDL 3), else none */
uint64_t CTIL_N(host_pointer)(uint32_t panel)
{
	if (panel > 1)
		return 0;
	if (pad_scripted)
		return pad_touch[panel];
#ifdef CTIL_HAVE_SDL3
	{
		uint32_t x, y;
		if (!input_none() && CTIL_N(sdl3_pointer)(panel, &x, &y) == 0)
			return (uint64_t)1 << 32 | (uint64_t)x << 16 | y;
	}
#endif
	return 0;
}

/* -- the guest file system -- */

enum { FS_ENOENT = -1, FS_EEXIST = -2, FS_EISDIR = -3, FS_EBADF = -4, FS_EIO = -5, FS_EMFILE = -6,
       FS_EINVAL = -7, FS_ENOTDIR = -8, FS_ENOTEMPTY = -9 };

static int fs_error(int e)
{
	switch (e) {
	case ENOENT: return FS_ENOENT;
	case EEXIST: return FS_EEXIST;
	case EISDIR: return FS_EISDIR;
	case EBADF: return FS_EBADF;
	case EMFILE: case ENFILE: return FS_EMFILE;
	case EINVAL: return FS_EINVAL;
	case ENOTDIR: return FS_ENOTDIR;
	case ENOTEMPTY: return FS_ENOTEMPTY;
	default: return FS_EIO;
	}
}

static const char *fs_root(void)
{
	static int made;
	const char *root = getenv(CTIL_ENV("FS_ROOT"));
	char p[4096];
	if (!root || !*root)
		root = CTIL_NAME "-fs";
	if (!made) {
		static const char *mounts[] = {"/dev_hdd0", "/dev_hdd1", "/dev_usb000", "/dev_bdvd", "/app_home"};
		unsigned i;
		made = 1;
		mkdir(root, 0777);
		for (i = 0; i < sizeof mounts / sizeof *mounts; i++) {
			snprintf(p, sizeof p, "%s%s", root, mounts[i]);
			mkdir(p, 0777);
		}
	}
	return root;
}

/* the host path of guest path G in BUF: under the disc's, app_home's or
 * the fs root, as they are now; NULL when it does not fit */
static char *fs_host_path(const char *g, char *buf, size_t size)
{
	const char *bdvd = getenv(CTIL_ENV("BDVD")), *home = getenv(CTIL_ENV("APP_HOME"));
	int n;
	if (bdvd && *bdvd && !strncmp(g, "/dev_bdvd", 9) && (g[9] == 0 || g[9] == '/'))
		n = snprintf(buf, size, "%s%s", bdvd, g + 9);
	else if (home && *home && !strncmp(g, "/app_home", 9) && (g[9] == 0 || g[9] == '/'))
		n = snprintf(buf, size, "%s%s", home, g + 9);
	else
		n = snprintf(buf, size, "%s%s", fs_root(), g);
	return n < 0 || (size_t)n >= size ? NULL : buf;
}

/* the host path of the LEN-byte guest path at EA (checked by fs.lisp) in
 * BUF; NULL when it does not fit */
static char *fs_path(uint32_t ea, uint32_t len, char *buf, size_t size)
{
	char g[1024];
	return guest_string(ea, len, g, sizeof g) ? fs_host_path(g, buf, size) : NULL;
}

#define FS_MAX 64
static int fs_fd[FS_MAX];
static int fs_fd_used[FS_MAX];
static uint32_t fs_fd_flags[FS_MAX];
static char *fs_fd_path[FS_MAX];  /* the host path */
static char *fs_fd_guest[FS_MAX]; /* the guest path it was opened by: a save state names the file by it */

static int fs_handle(uint32_t h) { return h < FS_MAX && fs_fd_used[h] ? fs_fd[h] : -1; }

/* The time of the files and directories the guest changes. A system whose clock is virtual (LV2 on the
 * deterministic scheduler) defines the entry fs_clock, which gives the guest's date through
 * host_fs_guest_time, so that a file's time reads the same in every run; with no entry, or a date below 0
 * (host threads), the host's own times stand. */
#if defined(__APPLE__)
__attribute__((weak)) void CTIL_N(fs_clock)(void) {}
#elif defined(__GNUC__)
__attribute__((weak))
void CTIL_N(fs_clock)(void);
#else
void CTIL_N(fs_clock)(void);
#endif
static int64_t fs_guest_seconds = -1;

void CTIL_N(host_fs_guest_time)(int64_t seconds) { fs_guest_seconds = seconds; }

static int fs_guest_now(struct timespec ts[2])
{
	if (!CTIL_N(fs_clock))
		return 0;
	fs_guest_seconds = -1;
	CTIL_N(fs_clock)();
	if (fs_guest_seconds < 0)
		return 0;
	ts[0].tv_sec = ts[1].tv_sec = (time_t)fs_guest_seconds;
	ts[0].tv_nsec = ts[1].tv_nsec = 0;
	return 1;
}

static void fs_stamp_fd(int fd)
{
	struct timespec ts[2];
	if (fs_guest_now(ts))
		futimens(fd, ts);
}

static void fs_stamp_path(const char *p)
{
	struct timespec ts[2];
	if (fs_guest_now(ts))
		utimensat(AT_FDCWD, p, ts, 0);
}

/* the directory that holds P, whose entries changed */
static void fs_stamp_parent(const char *p)
{
	char d[4096];
	char *slash;
	size_t n = strlen(p);
	if (n >= sizeof d)
		return;
	memcpy(d, p, n + 1);
	slash = strrchr(d, '/');
	if (!slash || slash == d)
		return;
	*slash = 0;
	fs_stamp_path(d);
}

int32_t CTIL_N(host_fs_open)(uint32_t path, uint32_t len, uint32_t flags)
{
	char g[1024], p[4096];
	struct stat st;
	int h, fd, of;
	if (!guest_string(path, len, g, sizeof g) || !fs_host_path(g, p, sizeof p))
		return FS_EINVAL;
	for (h = 0; h < FS_MAX && fs_fd_used[h]; h++)
		;
	if (h == FS_MAX)
		return FS_EMFILE;
	switch (flags & 3) {
	case 0: of = O_RDONLY; break;
	case 1: of = O_WRONLY; break;
	default: of = O_RDWR; break;
	}
	if (flags & 0100) of |= O_CREAT;
	if (flags & 0200) of |= O_EXCL;
	if (flags & 01000) of |= O_TRUNC;
	if (flags & 02000) of |= O_APPEND;
	{
		int existed = stat(p, &st) == 0;
		if (existed && S_ISDIR(st.st_mode))
			return FS_EISDIR;
		fd = open(p, of, 0666);
		if (fd < 0)
			return fs_error(errno);
		if (!existed)
			fs_stamp_parent(p);
		if (!existed || (of & O_TRUNC))
			fs_stamp_fd(fd);
	}
	fs_fd[h] = fd;
	fs_fd_used[h] = 1;
	fs_fd_flags[h] = flags;
	free(fs_fd_path[h]);
	fs_fd_path[h] = strdup(p);
	free(fs_fd_guest[h]);
	fs_fd_guest[h] = strdup(g);
	return h;
}

int32_t CTIL_N(host_fs_close)(uint32_t h)
{
	int fd = fs_handle(h);
	if (fd < 0)
		return FS_EBADF;
	close(fd);
	fs_fd_used[h] = 0;
	return 0;
}

int64_t CTIL_N(host_fs_read)(uint32_t h, uint32_t ea, uint64_t n)
{
	int fd = fs_handle(h);
	uint64_t done = 0, room = CTIL_N(mem_room)(ea);
	if (fd < 0)
		return FS_EBADF;
	if (n > room)
		n = room;
	while (done < n) {
		ssize_t k = read(fd, CTIL_N(mem) + ea + done, (size_t)(n - done));
		if (k < 0)
			return FS_EIO;
		if (k == 0)
			break;
		done += (uint64_t)k;
	}
	return (int64_t)done;
}

int64_t CTIL_N(host_fs_write)(uint32_t h, uint32_t ea, uint64_t n)
{
	int fd = fs_handle(h);
	uint64_t done = 0, room = CTIL_N(mem_room)(ea);
	if (fd < 0)
		return FS_EBADF;
	if (n > room)
		n = room;
	while (done < n) {
		ssize_t k = write(fd, CTIL_N(mem) + ea + done, (size_t)(n - done));
		if (k <= 0)
			return FS_EIO;
		done += (uint64_t)k;
	}
	fs_stamp_fd(fd);
	return (int64_t)done;
}

int64_t CTIL_N(host_fs_seek)(uint32_t h, int64_t off, uint32_t whence)
{
	int fd = fs_handle(h);
	off_t r;
	if (fd < 0)
		return FS_EBADF;
	r = lseek(fd, (off_t)off, whence == 0 ? SEEK_SET : whence == 1 ? SEEK_CUR : SEEK_END);
	return r < 0 ? FS_EINVAL : (int64_t)r;
}

int64_t CTIL_N(host_fs_size)(uint32_t h)
{
	int fd = fs_handle(h);
	struct stat st;
	if (fd < 0)
		return FS_EBADF;
	return fstat(fd, &st) == 0 ? (int64_t)st.st_size : FS_EIO;
}

int64_t CTIL_N(host_fs_stat)(uint32_t path, uint32_t len)
{
	char p[4096];
	struct stat st;
	if (!fs_path(path, len, p, sizeof p))
		return FS_EINVAL;
	if (stat(p, &st) != 0)
		return fs_error(errno);
	return S_ISDIR(st.st_mode) ? FS_EISDIR : (int64_t)st.st_size;
}

int32_t CTIL_N(host_fs_mkdir)(uint32_t path, uint32_t len)
{
	char p[4096];
	if (!fs_path(path, len, p, sizeof p))
		return FS_EINVAL;
	if (mkdir(p, 0777) != 0)
		return fs_error(errno);
	fs_stamp_path(p);
	fs_stamp_parent(p);
	return 0;
}

int32_t CTIL_N(host_fs_unlink)(uint32_t path, uint32_t len)
{
	char p[4096];
	struct stat st;
	if (!fs_path(path, len, p, sizeof p))
		return FS_EINVAL;
	if (stat(p, &st) != 0)
		return fs_error(errno);
	if (S_ISDIR(st.st_mode))
		return FS_EISDIR;
	if (unlink(p) != 0)
		return fs_error(errno);
	fs_stamp_parent(p);
	return 0;
}

int32_t CTIL_N(host_fs_rmdir)(uint32_t path, uint32_t len)
{
	char p[4096];
	struct stat st;
	if (!fs_path(path, len, p, sizeof p))
		return FS_EINVAL;
	if (stat(p, &st) != 0)
		return fs_error(errno);
	if (!S_ISDIR(st.st_mode))
		return FS_ENOTDIR;
	if (rmdir(p) == 0) {
		fs_stamp_parent(p);
		return 0;
	}
	return errno == EEXIST ? FS_ENOTEMPTY : fs_error(errno);   /* POSIX allows either */
}

int32_t CTIL_N(host_fs_rename)(uint32_t from, uint32_t flen, uint32_t to, uint32_t tlen)
{
	char f[4096], t[4096];
	if (!fs_path(from, flen, f, sizeof f) || !fs_path(to, tlen, t, sizeof t))
		return FS_EINVAL;
	if (rename(f, t) == 0) {
		fs_stamp_parent(f);
		fs_stamp_parent(t);
		return 0;
	}
	return errno == EEXIST ? FS_ENOTEMPTY : fs_error(errno);
}

static int fs_name_cmp(const void *a, const void *b)
{
	return strcmp(*(char *const *)a, *(char *const *)b);
}

/* entry INDEX of the directory, sorted by name, without . and .. */
/* entry INDEX of the host directory P, by name in byte order: its name (at
   most MAX bytes) at guest NAME -> its length, | 0x10000 for a directory */
static int32_t dir_entry(const char *p, uint32_t index, uint32_t name, uint32_t max)
{
	char q[4096];
	char **names = NULL;
	size_t n = 0, cap = 0, i;
	struct dirent *e;
	struct stat st;
	int32_t r = FS_ENOENT;
	DIR *d;
	if (stat(p, &st) != 0)
		return fs_error(errno);
	if (!S_ISDIR(st.st_mode))
		return FS_ENOTDIR;
	d = opendir(p);
	if (!d)
		return fs_error(errno);
	while ((e = readdir(d)) != NULL) {
		if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, ".."))
			continue;
		if (n == cap) {
			char **m = realloc(names, (cap = cap ? 2 * cap : 32) * sizeof *names);
			if (!m)
				break;
			names = m;
		}
		names[n] = strdup(e->d_name);
		if (names[n])
			n++;
	}
	closedir(d);
	qsort(names, n, sizeof *names, fs_name_cmp);
	if (index < n) {
		size_t k = strlen(names[index]);
		int m;
		if (k > max)
			k = max;
		if (k)
			memcpy(CTIL_N(mem_at)((uint32_t)(name + k - 1)) - (k - 1), names[index], k);
		/* a path cut short would name another entry: not asked about */
		m = snprintf(q, sizeof q, "%s/%s", p, names[index]);
		r = (int32_t)k + (m >= 0 && (size_t)m < sizeof q && stat(q, &st) == 0 && S_ISDIR(st.st_mode) ? 0x10000 : 0);
	}
	for (i = 0; i < n; i++)
		free(names[i]);
	free(names);
	return r;
}

int32_t CTIL_N(host_fs_dirent)(uint32_t path, uint32_t len, uint32_t index, uint32_t name, uint32_t max)
{
	char p[4096];
	if (!fs_path(path, len, p, sizeof p))
		return FS_EINVAL;
	return dir_entry(p, index, name, max);
}

/* the same, of a host directory named by its own path (a game's folder) */
int32_t CTIL_N(host_file_dirent)(uint32_t path, uint32_t len, uint32_t index, uint32_t name, uint32_t max)
{
	char p[4096];
	if (!guest_string(path, len, p, sizeof p))
		return FS_EINVAL;
	return dir_entry(p, index, name, max);
}

int64_t CTIL_N(host_fs_mtime)(uint32_t path, uint32_t len)
{
	char p[4096];
	struct stat st;
	if (!fs_path(path, len, p, sizeof p))
		return FS_EINVAL;
	return stat(p, &st) == 0 ? (int64_t)st.st_mtime : fs_error(errno);
}

/* the longest name that a folder of the guest file system takes: NAME_MAX
 * of its root (255 when the host does not say) */
uint32_t CTIL_N(host_fs_name_max)(void)
{
	long n = pathconf(fs_root(), _PC_NAME_MAX);
	return n > 0 && n < 65536 ? (uint32_t)n : 255;
}

int32_t CTIL_N(host_fs_ftruncate)(uint32_t h, uint64_t size)
{
	int fd = fs_handle(h);
	if (fd < 0 || (fs_fd_flags[h] & 3) == 0)
		return FS_EBADF;
	if (ftruncate(fd, (off_t)size) != 0)
		return fs_error(errno);
	fs_stamp_fd(fd);
	return 0;
}

/* -- audio: the ports' blocks are mixed to stereo 48 kHz s16le, then
 * written raw to $KIT_AUDIO_OUT when it is set; otherwise played through
 * SDL3 (built with CTIL_HAVE_SDL3, tools/ctil/resolute/sdl3), or dropped.
 * $KIT_AUDIO=none drops it even with SDL3. -- */

#ifdef CTIL_HAVE_SDL3
#define AUDIO_MAX_QUEUED_MS 200 /* the emulator may run ahead of real time */
#endif

static float audio_mix[256][2];
static FILE *audio_out;
static int audio_opened;
static int audio_sdl;

static void audio_open(void)
{
	static int said;
	const char *path = getenv(CTIL_ENV("AUDIO_OUT"));
	int none = setting_none(CTIL_ENV("AUDIO"), &said, "the audio plays");
	audio_opened = 1;
	if (path && *path) {
		audio_out = setting_file("AUDIO_OUT", path, "wb", "the audio is neither written nor played");
		return;
	}
#ifdef CTIL_HAVE_SDL3
	if (!none)
		audio_sdl = CTIL_N(sdl3_audio_open)() == 0;
#else
	(void)none;
#endif
}

static float audio_sample(uint32_t ea)
{
	uint32_t u = CTIL_N(host_mem_read32)(ea);
	float f;
	memcpy(&f, &u, sizeof f);
	return f;
}

void CTIL_N(host_audio_block)(uint32_t port, uint32_t ea, uint32_t channels, uint32_t level)
{
	float lv;
	uint32_t i;
	(void)port;
	if (!audio_opened)
		audio_open();
	if (!audio_out && !audio_sdl)
		return;
	memcpy(&lv, &level, sizeof lv);
	for (i = 0; i < 256; i++) {
		uint32_t s = ea + i * channels * 4;
		float l = audio_sample(s), r = channels > 1 ? audio_sample(s + 4) : l;
		if (channels >= 6) {
			/* L R C LFE Ls Rs (Lb Rb): fold the centre and surrounds in */
			float c = audio_sample(s + 8) * 0.7071f;
			l += c + audio_sample(s + 16) * 0.7071f;
			r += c + audio_sample(s + 20) * 0.7071f;
			if (channels >= 8) {
				l += audio_sample(s + 24) * 0.7071f;
				r += audio_sample(s + 28) * 0.7071f;
			}
		}
		audio_mix[i][0] += l * lv;
		audio_mix[i][1] += r * lv;
	}
}

void CTIL_N(host_audio_period)(uint64_t counter)
{
	unsigned char out[256 * 4];
	int i, c;
	(void)counter;
	if (!audio_out && !audio_sdl)
		return;
	for (i = 0; i < 256; i++)
		for (c = 0; c < 2; c++) {
			float x = audio_mix[i][c] * 32767.0f;
			long v = x > 32767.0f ? 32767 : x < -32768.0f ? -32768 : (long)x;
			out[4 * i + 2 * c] = (unsigned char)(v & 0xFF);
			out[4 * i + 2 * c + 1] = (unsigned char)((v >> 8) & 0xFF);
			audio_mix[i][c] = 0;
		}
	if (audio_out) {
		fwrite(out, 1, sizeof out, audio_out);
		fflush(audio_out);
	}
#ifdef CTIL_HAVE_SDL3
	if (audio_sdl)
		CTIL_N(sdl3_audio_push)(out, sizeof out, AUDIO_MAX_QUEUED_MS);
#endif
}

/* ---- save states (src/run/hosts.lisp; docs/run.md, "Save states") ----
 *
 * A state file holds the description's state globals (CTIL_N(state)[],
 * which ctil generates from core's define-state, empty without one), the
 * platform's share of the machine (pad 0, the guest's open host files) and
 * the guest memory's resident pages that are not all zero
 * (mincore: a page swapped out would be missed; the servers this runs on
 * have no swap, and a build for one that does should save every page the
 * guest mapped instead). Layout, host byte order (a state is for the
 * building system, like the binary):
 *
 *   "KITSTAT4" | pad digital u32, axes u32 | guest clock u64 | files u32, each:
 *   handle u32, flags u32, position s64, kind u32, path length u32, path |
 *   globals u32, each: name length u32, name, size u64, bytes | pages: index
 *   u32 and 4096 bytes each, then index 0xFFFFFFFF
 *
 * The guest clock is the nanoseconds the timebase and the counters read at
 * the save; loading shifts the host's monotonic clock so they go on from it,
 * on another boot too.
 *
 * A file's path is the guest's (kind 1), which loading maps again as an open
 * does, under the fs, disc and app_home roots it runs with; kind 0, a host
 * path, is reopened as it is.
 *
 * A state of an earlier version is refused, naming both: before KITSTAT4 the
 * PS3's and the Switch's held none of the thread machinery's globals
 * (src/sched: the threads, their waits, the clock).
 *
 * Loading checks the globals first (a size that differs is an error: the
 * build's machine changed; a global missing on either side is reported and
 * keeps its value), then replaces guest memory with a fresh zero mapping
 * and the saved pages. */

#define STATE_PAGE 4096u

static const char *state_path(void)
{
	const char *p = getenv(CTIL_ENV("LOAD_STATE"));
	return control_path[0] ? control_path : p && *p ? p : NULL;
}

static int state_put(FILE *f, const void *p, size_t n) { return fwrite(p, 1, n, f) == n ? 0 : -1; }
static int state_get(FILE *f, void *p, size_t n) { return fread(p, 1, n, f) == n ? 0 : -1; }

extern const struct ctil_state_var CTIL_N(state)[];

/* MAP_FIXED that is refused where there is a mapping: FreeBSD's MAP_EXCL, Linux's MAP_FIXED_NOREPLACE */
#if defined(MAP_EXCL)
#define MAP_EXCL_IF_ANY MAP_EXCL
#elif defined(MAP_FIXED_NOREPLACE)
#define MAP_EXCL_IF_ANY MAP_FIXED_NOREPLACE
#else
#define MAP_EXCL_IF_ANY 0
#endif

/* the residency of each host page of guest memory (mincore's vector), a
   region not mapped (XSPE_HOST_MEM=regions) none */
static int mem_resident(char *resident)
{
#ifdef CTIL_MEM_REGIONS
	size_t host_page = (size_t)sysconf(_SC_PAGESIZE), per = ((size_t)1 << 28) / host_page;
	unsigned r;
	for (r = 0; r < 16; r++) {
		if (!(CTIL_MEM_REGIONS & (1u << r)))
			memset(resident + r * per, 0, per);
		else if (mincore(CTIL_N(mem) + ((size_t)r << 28), (size_t)1 << 28, (void *)(resident + r * per)) != 0)
			return -1;
	}
	return 0;
#else
	return mincore(CTIL_N(mem), (size_t)CTIL_MEM_SIZE, (void *)resident);
#endif
}

/* (re)map guest memory, zero: the window or 4 GiB at CTIL_N(mem), or each region; FIXED: over the
   mapping there is (a state load) -> 0, or -1 */
static int mem_map(int fixed)
{
#ifdef CTIL_MEM_REGIONS
	unsigned r;
	for (r = 0; r < 16; r++) {
		void *at = (void *)((uintptr_t)r << 28), *m;
		if (!(CTIL_MEM_REGIONS & (1u << r)))
			continue;
		/* MAP_EXCL: refused where the host has a mapping, the first time */
		m = mmap(at, (size_t)1 << 28, PROT_READ | PROT_WRITE,
			 MAP_PRIVATE | MAP_ANON | MAP_FIXED | (fixed ? 0 : MAP_EXCL_IF_ANY), -1, 0);
		if (m != at) {
			fprintf(stderr, CTIL_NAME ": guest memory region %u (%08x..%08x) is not free in this process\n",
				r, r << 28, (r << 28) | 0x0FFFFFFFu);
			return -1;
		}
	}
	CTIL_N(mem) = NULL;
	return 0;
#else
	void *m = mmap(fixed ? CTIL_N(mem) : NULL, (size_t)CTIL_MEM_SIZE, PROT_READ | PROT_WRITE,
		       MAP_PRIVATE | MAP_ANON | (fixed ? MAP_FIXED : 0), -1, 0);
	if (m == MAP_FAILED)
		return -1;
	CTIL_N(mem) = m;
	return 0;
#endif
}

void CTIL_N(host_mem_outside)(uint32_t ea)
{
	fprintf(stderr, CTIL_NAME ": guest memory offset %08x is past the window of %llu bytes (XSPE_HOST_MEM)\n", ea,
		(unsigned long long)CTIL_MEM_SIZE);
	abort();
}

uint8_t CTIL_N(host_state_given)(void) { return state_path() ? 1 : 0; }

int32_t CTIL_N(host_state_save)(void)
{
	const char *path = state_path();
	const struct ctil_state_var *v;
	uint32_t n, h, page, end = 0xFFFFFFFFu;
	size_t host_page = (size_t)sysconf(_SC_PAGESIZE), i;
	char *resident;
	FILE *f;
	uint64_t clock_ns;
	int err = 0;
	if (!path || !CTIL_N(state)[0].name)
		return -1;
	f = fopen(path, "wb");
	if (!f)
		return -2;
	setvbuf(f, NULL, _IOFBF, (size_t)1 << 20);
	clock_ns = guest_clock_ns();
	err |= state_put(f, "KITSTAT4", 8);
	err |= state_put(f, &pad_digital, 4);
	err |= state_put(f, &pad_axes, 4);
	err |= state_put(f, &clock_ns, 8);
	for (n = 0, h = 0; h < FS_MAX; h++)
		n += (uint32_t)fs_fd_used[h];
	err |= state_put(f, &n, 4);
	for (h = 0; h < FS_MAX; h++)
		if (fs_fd_used[h]) {
			int64_t pos = (int64_t)lseek(fs_fd[h], 0, SEEK_CUR);
			uint32_t kind = fs_fd_guest[h] ? 1 : 0;
			const char *name = kind ? fs_fd_guest[h] : fs_fd_path[h];
			uint32_t len = (uint32_t)strlen(name);
			err |= state_put(f, &h, 4);
			err |= state_put(f, &fs_fd_flags[h], 4);
			err |= state_put(f, &pos, 8);
			err |= state_put(f, &kind, 4);
			err |= state_put(f, &len, 4);
			err |= state_put(f, name, len);
		}
	for (n = 0, v = CTIL_N(state); v->name; v++)
		n++;
	err |= state_put(f, &n, 4);
	for (v = CTIL_N(state); v->name; v++) {
		uint32_t len = (uint32_t)strlen(v->name);
		uint64_t size = v->size;
		err |= state_put(f, &len, 4);
		err |= state_put(f, v->name, len);
		err |= state_put(f, &size, 8);
		err |= state_put(f, v->at, v->size);
	}
	/* the resident pages that are not all zero */
	resident = malloc((size_t)(CTIL_MEM_SIZE / host_page));
	if (!resident || mem_resident(resident) != 0) {
		free(resident);
		fclose(f);
		return -3;
	}
	for (i = 0; i < (size_t)(CTIL_MEM_SIZE / host_page); i++) {
		if (!(resident[i] & 1))
			continue;
		for (page = (uint32_t)(i * host_page / STATE_PAGE); page < (i + 1) * host_page / STATE_PAGE; page++) {
			const uint64_t *w = (const uint64_t *)(CTIL_N(mem) + (size_t)page * STATE_PAGE);
			size_t k;
			for (k = 0; k < STATE_PAGE / 8 && !w[k]; k++)
				;
			if (k == STATE_PAGE / 8)
				continue;
			err |= state_put(f, &page, 4);
			err |= state_put(f, w, STATE_PAGE);
		}
	}
	free(resident);
	err |= state_put(f, &end, 4);
	if (fclose(f) != 0 || err)
		return -2;
	return 0;
}

int32_t CTIL_N(host_state_load)(void)
{
	const char *path = state_path();
	const struct ctil_state_var *v;
	char magic[8], name[256];
	uint32_t n, i, h, page;
	uint8_t *saved;
	size_t at, cap, k;
	FILE *f;
	uint64_t clock_ns = 0;
	struct timespec ts;
	if (!path)
		return 1;
	if (!CTIL_N(state)[0].name)
		return -1;
	f = fopen(path, "rb");
	if (!f)
		return -2;
	setvbuf(f, NULL, _IOFBF, (size_t)1 << 20);
	if (state_get(f, magic, 8) || memcmp(magic, "KITSTAT", 7))
		goto bad;
	if (magic[7] >= '1' && magic[7] <= '3') {
		fprintf(stderr, "state: %s is a KITSTAT%c state, and this kit loads KITSTAT4 only: before 4 a state held "
				"none of the thread machinery (its threads, their waits, the clock), so it is not loaded\n",
			path, magic[7]);
		goto bad;
	}
	if (magic[7] != '4' || state_get(f, &pad_digital, 4) || state_get(f, &pad_axes, 4) ||
	    state_get(f, &clock_ns, 8) || state_get(f, &n, 4))
		goto bad;
	for (h = 0; h < FS_MAX; h++)
		if (fs_fd_used[h]) {
			close(fs_fd[h]);
			fs_fd_used[h] = 0;
		}
	for (i = 0; i < n; i++) {
		uint32_t flags, len, kind = 0;
		int64_t pos;
		char saved_name[1024], p[4096];
		int of, fd;
		if (state_get(f, &h, 4) || state_get(f, &flags, 4) || state_get(f, &pos, 8) ||
		    state_get(f, &kind, 4) || state_get(f, &len, 4) || h >= FS_MAX || kind > 1 ||
		    len >= sizeof saved_name || state_get(f, saved_name, len))
			goto bad;
		saved_name[len] = 0;
		if (kind ? !fs_host_path(saved_name, p, sizeof p) : snprintf(p, sizeof p, "%s", saved_name) < 0) {
			fprintf(stderr, "state: cannot reopen %s: its host path does not fit in %zu bytes\n", saved_name,
				sizeof p);
			continue;
		}
		of = (flags & 3) == 0 ? O_RDONLY : (flags & 3) == 1 ? O_WRONLY : O_RDWR;
		fd = open(p, of | ((flags & 02000) ? O_APPEND : 0));
		if (fd < 0) {
			if (kind)
				fprintf(stderr, "state: cannot reopen %s, saved as the guest's %s: %s\n", p, saved_name,
					strerror(errno));
			else
				fprintf(stderr, "state: cannot reopen %s, saved as that host path: %s\n", p, strerror(errno));
			continue;
		}
		lseek(fd, (off_t)pos, SEEK_SET);
		fs_fd[h] = fd;
		fs_fd_used[h] = 1;
		fs_fd_flags[h] = flags;
		free(fs_fd_path[h]);
		fs_fd_path[h] = strdup(p);
		free(fs_fd_guest[h]);
		fs_fd_guest[h] = kind ? strdup(saved_name) : NULL;
	}
	/* the globals: read and checked before anything changes */
	if (state_get(f, &n, 4))
		goto bad;
	saved = NULL;
	at = cap = 0;
	for (i = 0; i < n; i++) {
		uint32_t len;
		uint64_t size;
		if (state_get(f, &len, 4) || len >= sizeof name || state_get(f, name, len) || state_get(f, &size, 8))
			goto bad_saved;
		name[len] = 0;
		if (cap < at + len + 1 + 8 + size) {
			cap = (at + len + 1 + 8 + size) * 2;
			uint8_t *grown = realloc(saved, cap);
			if (!grown)
				goto bad_saved;
			saved = grown;
		}
		memcpy(saved + at, name, len + 1);
		memcpy(saved + at + len + 1, &size, 8);
		if (state_get(f, saved + at + len + 1 + 8, size))
			goto bad_saved;
		for (v = CTIL_N(state); v->name && strcmp(v->name, name); v++)
			;
		if (v->name && v->size != size) {
			fprintf(stderr, "state: %s has %" PRIu64 " bytes, this build %zu: not this machine's\n", name, size,
				v->size);
			goto bad_saved;
		}
		at += len + 1 + 8 + size;
	}
	for (v = CTIL_N(state); v->name; v++) {
		for (k = 0; k < at; ) {
			size_t len = strlen((char *)saved + k);
			uint64_t size;
			memcpy(&size, saved + k + len + 1, 8);
			if (!strcmp((char *)saved + k, v->name))
				break;
			k += len + 1 + 8 + size;
		}
		if (k < at)
			memcpy(v->at, saved + k + strlen(v->name) + 1 + 8, v->size);
		else
			fprintf(stderr, "state: %s is not in the file: it keeps its value\n", v->name);
	}
	for (k = 0; k < at; ) {
		size_t len = strlen((char *)saved + k);
		uint64_t size;
		memcpy(&size, saved + k + len + 1, 8);
		for (v = CTIL_N(state); v->name && strcmp(v->name, (char *)saved + k); v++)
			;
		if (!v->name)
			fprintf(stderr, "state: %s is not in this build: dropped\n", (char *)saved + k);
		k += len + 1 + 8 + size;
	}
	free(saved);
	/* guest memory: a fresh zero mapping, then the saved pages */
	if (mem_map(1) != 0)
		CTIL_N(trap)("mmap of guest memory failed", "CTIL_N(host_state_load)");
	for (;;) {
		/* the globals are in: a short file now leaves a machine that cannot go on */
		if (state_get(f, &page, 4))
			CTIL_N(trap)("the state file ends early", "CTIL_N(host_state_load)");
		if (page == 0xFFFFFFFFu)
			break;
		if (page >= CTIL_MEM_SIZE / STATE_PAGE ||
		    state_get(f, CTIL_N(mem) + (size_t)page * STATE_PAGE, STATE_PAGE))
			CTIL_N(trap)("the state file ends early", "CTIL_N(host_state_load)");
	}
	fclose(f);
	clock_gettime(CLOCK_MONOTONIC, &ts);
	guest_clock_shift_ns = (int64_t)(clock_ns - ((uint64_t)ts.tv_sec * 1000000000u + (uint64_t)ts.tv_nsec));
	control_path[0] = 0;
	return 0;
bad_saved:
	free(saved);
bad:
	fclose(f);
	return -3;
}

/* ---- the recompiler's code cache (src/rec/hosts.lisp) ---- */

#define CODE_SIZE ((size_t)256 << 20) /* +code-size+ */
#define CODE_FULL 0xFFFFFFFFu        /* +code-full+ */

static uint8_t *code_base; /* the region where code runs: read-execute */
static uint8_t *code_view; /* the same memory, where blocks are written: read-write */
static size_t code_used;

/* a reset fills the code it drops with a trap (int3 on x86-64; zeros are an undefined instruction on
 * AArch64 and RISC-V): a host thread still running there, with no stop around the reset, faults at once
 * rather than running the blocks written over it next */
void CTIL_N(host_code_reset)(void)
{
	if (code_view && code_used) {
#if defined(__x86_64__) || defined(__i386__)
		memset(code_view, 0xCC, code_used);
#else
		memset(code_view, 0, code_used);
#endif
		__builtin___clear_cache((char *)code_base, (char *)(code_base + code_used));
	}
	code_used = 0;
}

uint32_t CTIL_N(host_code_used)(void) { return (uint32_t)code_used; }

/* one memory with no file behind it, mapped twice: a page of code is never
 * writable where it runs, and writing a block never takes the execute right
 * from a page another thread runs (as an mprotect of it would) */
static void code_map(void)
{
#if defined(__linux__)
	int fd = (int)syscall(SYS_memfd_create, "xspe-code", 1u /* MFD_CLOEXEC */);
#else
	int fd = memfd_create("xspe-code", MFD_CLOEXEC);
#endif
	void *rw, *rx;
	if (fd < 0)
		CTIL_N(trap)("memfd_create of the code cache failed", "code_map");
	if (ftruncate(fd, (off_t)CODE_SIZE) != 0)
		CTIL_N(trap)("ftruncate of the code cache failed", "code_map");
	rw = mmap(NULL, CODE_SIZE, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	rx = mmap(NULL, CODE_SIZE, PROT_READ | PROT_EXEC, MAP_SHARED, fd, 0);
	if (rw == MAP_FAILED || rx == MAP_FAILED)
		CTIL_N(trap)("mmap of the code cache failed", "code_map");
	close(fd);
	code_view = rw;
	code_base = rx;
}

/* copy LEN bytes into the region at a 16-byte boundary (the translation lock
 * held, src/rec/hosts.lisp) */
uint32_t CTIL_N(host_code_commit)(const uint8_t *buf, uint32_t len)
{
	size_t at = code_used;
	if (!code_base)
		code_map();
	if (at + len > CODE_SIZE)
		return CODE_FULL;
	memcpy(code_view + at, buf, len);
	/* hosts whose instruction cache does not snoop stores (AArch64, RISC-V)
	 * must see the new code: nothing on x86-64 (docs/isa.md, "The code cache") */
	__builtin___clear_cache((char *)(code_base + at), (char *)(code_base + at + len));
	code_used = (at + len + 15) & ~(size_t)15;
	return (uint32_t)at;
}

/* the host address of guest memory's offset 0, for an IA-32 host's blocks
 * (src/rec/hosts.lisp); a 64-bit host's is not 32 bits and is not used */
uint32_t CTIL_N(host_mem_base)(void) { return (uint32_t)(uintptr_t)CTIL_N(mem); }

/* ---- blocks run by several host threads (src/rec/hosts.lisp) ---- */

/* what several host threads read and write; a 32-bit host (IA-32) runs its blocks on one host thread,
 * and its uint64_t is only 4-aligned */
#if UINTPTR_MAX > 0xFFFFFFFFu
#define REC_ATOMIC_LOAD(p, o) __atomic_load_n((p), (o))
#define REC_ATOMIC_STORE(p, v, o) __atomic_store_n((p), (v), (o))
#else
#define REC_ATOMIC_LOAD(p, o) (*(p))
#define REC_ATOMIC_STORE(p, v, o) ((void)(*(p) = (v)))
#endif

static pthread_mutex_t rec_lock = PTHREAD_MUTEX_INITIALIZER;

uint8_t CTIL_N(host_rec_lock)(void)
{
	if (pthread_mutex_trylock(&rec_lock) == 0)
		return 0;
	pthread_mutex_lock(&rec_lock);
	return 1;
}

void CTIL_N(host_rec_unlock)(void) { pthread_mutex_unlock(&rec_lock); }

__thread struct CTIL_N(rec_counts) CTIL_N(rec_counts_mine);
__thread struct CTIL_N(lcode_thread) CTIL_N(lcode_mine);
static struct CTIL_N(rec_counts) *rec_counts_all; /* every thread's that counted and runs */
static uint64_t rec_counts_gone[REC_COUNTS];       /* those of the threads that ended */
static pthread_mutex_t rec_counts_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_key_t rec_counts_key;
static pthread_once_t rec_counts_once = PTHREAD_ONCE_INIT;

/* a thread that counted ends: its counts stay in the sum */
static void rec_counts_leave(void *p)
{
	struct CTIL_N(rec_counts) *c = p, **q;
	int k;
	pthread_mutex_lock(&rec_counts_lock);
	for (k = 0; k < REC_COUNTS; k++)
		rec_counts_gone[k] += c->n[k];
	for (q = &rec_counts_all; *q; q = &(*q)->next)
		if (*q == c) {
			*q = c->next;
			break;
		}
	pthread_mutex_unlock(&rec_counts_lock);
}

static void rec_counts_key_make(void)
{
	if (pthread_key_create(&rec_counts_key, rec_counts_leave) != 0)
		CTIL_N(trap)("pthread_key_create for the rec counters failed", "rec_counts_key_make");
}

void CTIL_N(rec_counts_join)(void)
{
	struct CTIL_N(rec_counts) *c = &CTIL_N(rec_counts_mine);
	pthread_once(&rec_counts_once, rec_counts_key_make);
	pthread_mutex_lock(&rec_counts_lock);
	c->next = rec_counts_all;
	rec_counts_all = c;
	c->joined = 1;
	pthread_mutex_unlock(&rec_counts_lock);
	if (pthread_setspecific(rec_counts_key, c) != 0)
		CTIL_N(trap)("pthread_setspecific for the rec counters failed", "CTIL_N(rec_counts_join)");
}

uint64_t CTIL_N(host_rec_count)(uint32_t k)
{
	struct CTIL_N(rec_counts) *c;
	uint64_t n;
	CTIL_CHECK(k < REC_COUNTS, "rec counter out of range", "CTIL_N(host_rec_count)");
	pthread_mutex_lock(&rec_counts_lock);
	n = rec_counts_gone[k];
	for (c = rec_counts_all; c; c = c->next)
		n += REC_ATOMIC_LOAD(&c->n[k], __ATOMIC_RELAXED);
	pthread_mutex_unlock(&rec_counts_lock);
	return n;
}

/* a block: uint32_t block(state *cpu, uint8_t *mem) -> instructions run;
 * the same for every guest, whose state type its Lisp declaration gives */
uint32_t CTIL_N(host_code_run)(uint32_t entry, void *cpu)
{
	uint32_t (*fn)(void *, uint8_t *);
	void *p = code_base + entry;
	memcpy(&fn, &p, sizeof fn);
	return fn(cpu, CTIL_N(mem));
}

uint32_t CTIL_N(host_code_run_spu)(uint32_t entry, void *cpu)
{
	return CTIL_N(host_code_run)(entry, cpu);
}

/* ---- links between blocks (src/rec/hosts.lisp): a block's normal exit jumps through its cell
 * straight to the next block's entry when the cell names it, the guest's pc is the cell's and
 * what is left of the budget covers the block; the chain record keeps the instructions run so
 * far (each block's exit adds its own; the exit sequence adds them all to what it returns), the
 * budget left, and the cell of the exit that returned ---- */

#define CODE_LINKS (1u << 20) /* +rec-slots+: a cell per block at most */

struct code_link {
	uint64_t entry; /* the next block's entry (an address in the region), 0 for none */
	uint64_t pc;    /* its guest address */
	uint32_t len;   /* its guest instructions */
	uint32_t taken; /* 1: filled since it was emptied */
};
static struct code_link code_links[CODE_LINKS];
/* the host threads that ran blocks: with more than one, a filled cell names its block until it is emptied (a
 * thread could read an exit's new pc with its old entry); with one, an exit whose next pc varies is filled again
 * (code_link_lock: a thread counts itself under it, and a refill happens under it) */
static pthread_mutex_t code_link_lock = PTHREAD_MUTEX_INITIALIZER;
static uint32_t code_runners;
static __thread int code_runner;
/* each host thread's: its blocks get its address as their third argument */
static __thread struct {
	uint32_t total, left;
	uint64_t last;   /* the address of the cell the run returned from, 0 for an early exit */
	uint32_t native; /* of the instructions run, those run natively */
	uint32_t pending_cell; /* the exit to fill at the next lookup (src/rec/ppcx86.lisp), CODE_FULL: none */
	uint64_t pending_pc;
	uint32_t pending_gen;
	uint32_t unused;
} code_chain = {0, 0, 0, 0, CODE_FULL, 0, 0, 0};

uint64_t CTIL_N(host_code_link_at)(uint32_t cell)
{
	CTIL_CHECK(cell < CODE_LINKS, "link cell out of range", "CTIL_N(host_code_link_at)");
	return (uint64_t)(uintptr_t)&code_links[cell];
}

/* cell CELL names the block at ENTRY (CODE_FULL: none) for guest address PC, LEN instructions.
 * The exit reads the entry first: emptied, it goes first; filled, it goes last, after the pc and
 * length it vouches for. Once another host thread runs blocks, a filled cell keeps its block (code_runners). */
void CTIL_N(host_code_link)(uint32_t cell, uint32_t entry, uint64_t pc, uint32_t len)
{
	struct code_link *l;
	uint64_t e;
	CTIL_CHECK(cell < CODE_LINKS, "link cell out of range", "CTIL_N(host_code_link)");
	l = &code_links[cell];
	if (entry == CODE_FULL) {
		/* a new block's cell (the translation lock held): no thread reads it yet */
		REC_ATOMIC_STORE(&l->entry, 0, __ATOMIC_RELEASE);
		REC_ATOMIC_STORE(&l->pc, pc, __ATOMIC_RELAXED);
		REC_ATOMIC_STORE(&l->len, len, __ATOMIC_RELAXED);
		REC_ATOMIC_STORE(&l->taken, 0, __ATOMIC_RELEASE);
		return;
	}
	e = (uint64_t)(uintptr_t)(code_base + entry);
	if (REC_ATOMIC_LOAD(&l->entry, __ATOMIC_ACQUIRE) == e)
		return;
	if (REC_ATOMIC_LOAD(&l->taken, __ATOMIC_ACQUIRE) && REC_ATOMIC_LOAD(&code_runners, __ATOMIC_ACQUIRE) > 1)
		return;
	pthread_mutex_lock(&code_link_lock);
	if (!(l->taken && code_runners > 1)) {
		REC_ATOMIC_STORE(&l->taken, 1, __ATOMIC_RELAXED);
		REC_ATOMIC_STORE(&l->pc, pc, __ATOMIC_RELAXED);
		REC_ATOMIC_STORE(&l->len, len, __ATOMIC_RELAXED);
		REC_ATOMIC_STORE(&l->entry, e, __ATOMIC_RELEASE);
	}
	pthread_mutex_unlock(&code_link_lock);
}

void CTIL_N(host_rec_pending_set)(uint32_t cell, uint64_t pc, uint32_t gen)
{
	code_chain.pending_cell = cell;
	code_chain.pending_pc = pc;
	code_chain.pending_gen = gen;
}
uint32_t CTIL_N(host_rec_pending_cell)(void) { return code_chain.pending_cell; }
uint64_t CTIL_N(host_rec_pending_pc)(void) { return code_chain.pending_pc; }
uint32_t CTIL_N(host_rec_pending_gen)(void) { return code_chain.pending_gen; }

/* the block at ENTRY and the blocks its exits link to, within LEFT instructions -> those run */
uint32_t CTIL_N(host_code_run_chain)(uint32_t entry, void *cpu, uint32_t left)
{
	uint32_t (*fn)(void *, uint8_t *, void *);
	void *p = code_base + entry;
	if (!code_runner) {
		pthread_mutex_lock(&code_link_lock);
		REC_ATOMIC_STORE(&code_runners, code_runners + 1, __ATOMIC_RELEASE);
		pthread_mutex_unlock(&code_link_lock);
		code_runner = 1;
	}
	code_chain.total = 0;
	code_chain.left = left;
	code_chain.last = 0;
	code_chain.native = 0;
	memcpy(&fn, &p, sizeof fn);
	return fn(cpu, CTIL_N(mem), &code_chain);
}

/* of the instructions the last run ran, those its blocks ran natively */
uint32_t CTIL_N(host_code_chain_native)(void) { return code_chain.native; }

/* the cell of the exit the last run returned from, or CODE_FULL when it left early */
uint32_t CTIL_N(host_code_last_cell)(void)
{
	return code_chain.last ? (uint32_t)((struct code_link *)(uintptr_t)code_chain.last - code_links) : CODE_FULL;
}

/* ---- dumping RSX programs (src/sys/ps3/present.lisp): $KIT_RSX_DUMP/vp-NNNN.txt, fp-NNNN.txt ---- */

static FILE *dump_file;
static unsigned dump_words, dump_count[4];

/* KIT_PS1_GPU_RECORD=FILE: every GPU port word as a Lisp form (w PORT WORD) */
static FILE *gpu_record;
static int gpu_record_state;            /* 0 not yet opened, 1 open, 2 off */

void CTIL_N(host_ps1_gpu_record)(uint32_t port, uint32_t w)
{
	if (gpu_record_state == 0) {
		const char *path = getenv(CTIL_ENV("PS1_GPU_RECORD"));
		gpu_record = path && *path ? setting_file("PS1_GPU_RECORD", path, "w", "the GPU's words are not recorded") : NULL;
		gpu_record_state = gpu_record ? 1 : 2;
	}
	if (gpu_record_state == 1) {
		fprintf(gpu_record, "(w %u %u)\n", (unsigned)port, (unsigned)w);
		if (port == 2)
			fflush(gpu_record);
	}
}

static FILE *rdp_record;
static int rdp_record_state;            /* 0 not yet opened, 1 open, 2 off */
static uint32_t rdp_record_from, rdp_record_to;

/* the N64 RDP's lists for a replay (src/sys/n64/dp.lisp): KIT_N64_RDP_RECORD=FILE,
   KIT_N64_RDP_FRAMES=A-B the frames recorded (default 0-0) */
static void rdp_record_open(void)
{
	const char *path = getenv(CTIL_ENV("N64_RDP_RECORD"));
	const char *frames = getenv(CTIL_ENV("N64_RDP_FRAMES"));
	unsigned long from = 0, to = 0;
	if (frames && *frames) {
		int n = sscanf(frames, "%lu-%lu", &from, &to);
		if (n < 1) {
			from = to = 0;
			fprintf(stderr, CTIL_NAME ": " CTIL_ENV("N64_RDP_FRAMES") "=%s is not A-B or A (frame numbers): the "
				"frames recorded are 0-0\n", frames);
		} else if (n < 2)
			to = from;
	}
	rdp_record_from = (uint32_t)from;
	rdp_record_to = (uint32_t)to;
	rdp_record = path && *path ? setting_file("N64_RDP_RECORD", path, "w", "the RDP's lists are not recorded") : NULL;
	rdp_record_state = rdp_record ? 1 : 2;
}

uint32_t CTIL_N(host_n64_rdp_recorded)(uint32_t frame)
{
	if (rdp_record_state == 0)
		rdp_record_open();
	return rdp_record_state == 1 && frame >= rdp_record_from && frame <= rdp_record_to;
}

void CTIL_N(host_n64_rdp_record)(uint32_t kind, uint32_t a, uint32_t b)
{
	if (rdp_record_state == 0)
		rdp_record_open();
	if (rdp_record_state != 1)
		return;
	fprintf(rdp_record, "(r %u %u %u)\n", (unsigned)kind, (unsigned)a, (unsigned)b);
	if (kind == 3 || kind == 5)
		fflush(rdp_record);
}

int32_t CTIL_N(host_rsx_dump_open)(uint32_t kind, uint64_t id)
{
	const char *dir = getenv(CTIL_ENV("RSX_DUMP"));
	char path[4096];
	if (!dir || !*dir)
		return -1;
	if (kind == 2 || kind > 3)
		return 0;
	mkdir(dir, 0777);
	snprintf(path, sizeof path, "%s/%s-%04u.txt", dir, kind == 3 ? "tx" : kind ? "fp" : "vp", dump_count[kind]++);
	dump_file = fopen(path, "w");
	if (!dump_file)
		return -1;
	if (kind == 3)
		fprintf(dump_file, "tx unit %u address %08" PRIX64 "\n", (unsigned)(id >> 32), id & 0xFFFFFFFFu);
	else if (kind)
		fprintf(dump_file, "fp address %08" PRIX64 "\n", id);
	else
		fprintf(dump_file, "vp id %016" PRIX64 " start %u uploads %u\n", id, (unsigned)(id & 0xFFFF),
			(unsigned)(id >> 16));
	dump_words = 0;
	return 0;
}

void CTIL_N(host_rsx_dump_word)(uint32_t w)
{
	if (dump_file)
		fprintf(dump_file, "%08" PRIX32 "%c", w, ++dump_words % 4 ? ' ' : '\n');
}

void CTIL_N(host_rsx_dump_close)(void)
{
	if (dump_file)
		fclose(dump_file);
	dump_file = NULL;
}

/* ---- an emulator binary's host interfaces (src/run/hosts.lisp) ---- */

static int exit_status;

int32_t CTIL_N(host_arg_byte)(uint32_t i, uint32_t k)
{
	const char *a;
	if ((int64_t)i + 1 >= CTIL_N(argc))
		return -2;
	a = CTIL_N(argv)[i + 1];
	return k < strlen(a) ? (unsigned char)a[k] : -1;
}

/* NAME becomes the environment variable <PREFIX>_NAME, which the resolutes read */
int32_t CTIL_N(host_arg_setting)(const char *name, uint32_t i)
{
	char var[256];
	if ((int64_t)i + 1 >= CTIL_N(argc))
		return -1;
	snprintf(var, sizeof var, CTIL_ENV("%s"), name);
	return setenv(var, CTIL_N(argv)[i + 1], 1) == 0 ? 0 : -1;
}

void CTIL_N(host_write_char)(uint32_t c) { putc((int)c, CONSOLE); }

/* an error's text follows what stdout holds, so that a terminal and a file that takes both show it last */
void CTIL_N(host_console_error)(uint8_t on)
{
	fflush(console_error ? stderr : stdout);
	console_error = on != 0;
}

uint8_t CTIL_N(host_setting_given)(const char *name)
{
	char var[256];
	const char *v;
	snprintf(var, sizeof var, CTIL_ENV("%s"), name);
	v = getenv(var);
	return v != NULL && *v != 0;
}

uint64_t CTIL_N(host_real_usec)(void)
{
	static uint64_t start;
	struct timespec ts;
	uint64_t us;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	us = (uint64_t)ts.tv_sec * 1000000u + (uint64_t)ts.tv_nsec / 1000u;
	if (!start)
		start = us - 1;
	return us - start;
}

void CTIL_N(host_sleep_usec)(uint64_t us)
{
	struct timespec ts;
	fflush(stdout);
	ts.tv_sec = (time_t)(us / 1000000u);
	ts.tv_nsec = (long)(us % 1000000u) * 1000;
	nanosleep(&ts, NULL);
}

void CTIL_N(host_exit_status)(int32_t status) { exit_status = status; }

void CTIL_N(host_mem_alias)(uint64_t ea)
{
	fprintf(stderr, CTIL_NAME ": guest address %016llx: its bits 59:28 are dropped by the {4:28} host map\n",
	        (unsigned long long)ea);
	abort();
}

/* SIGTERM and SIGINT ask the run to stop (host_stop_requested), whatever
   SDL does with them (its handlers only queue an event, which nobody reads
   while the guest does not flip). If the run has not ended STOP_GRACE
   seconds later, the binary ends anyway, and a second signal ends it at once. */
#define STOP_GRACE 5
#define STOP_STR(x) #x
#define STOP_XSTR(x) STOP_STR(x)
static volatile sig_atomic_t stop_signal;

static void stop_late(int s)
{
	static const char m[] = CTIL_NAME ": still running " STOP_XSTR(STOP_GRACE) " s after the stop signal: ended\n";
	ssize_t r;
	(void)s;
	r = write(2, m, sizeof m - 1);
	(void)r;
	_exit(128 + stop_signal);
}

static void stop_asked(int s)
{
	stop_signal = s;
	alarm(STOP_GRACE);
}

static void stop_handlers(void)
{
	struct sigaction sa;
	memset(&sa, 0, sizeof sa);
	sigemptyset(&sa.sa_mask);
	sa.sa_handler = stop_late;
	sigaction(SIGALRM, &sa, NULL);
	sa.sa_handler = stop_asked;
	sa.sa_flags = SA_RESETHAND;     /* the second one is the default: the binary ends */
	sigaction(SIGTERM, &sa, NULL);
	sigaction(SIGINT, &sa, NULL);
}

int32_t CTIL_N(host_stop_requested)(void) { return stop_signal; }

/* the entry the description defines with (define-entry ... "main" ...) */
void CTIL_N(main)(void);

int main(int argc, char **argv)
{
	if (mem_map(0) != 0) {
		perror(CTIL_NAME ": mmap of guest memory");
		return 1;
	}
	CTIL_N(argc) = argc;
	CTIL_N(argv) = argv;
	stop_handlers();
	CTIL_N(main)();
	fflush(stdout);
	return exit_status;
}

/* ---- the wide space (src/core/mem.lisp) ---- */

uint8_t *CTIL_N(wmem);

/* FreeBSD has no MAP_NORESERVE (it removed the flag; its anonymous mappings take memory when touched anyway) */
#ifndef MAP_NORESERVE
#define MAP_NORESERVE 0
#endif

void CTIL_N(host_wmem_reserve)(uint8_t bits)
{
	void *m;
	if (CTIL_N(wmem))
		return;
	/* the space and a page past it, no memory until a page is touched */
	m = mmap(NULL, ((size_t)1 << bits) + 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON | MAP_NORESERVE,
		 -1, 0);
	if (m == MAP_FAILED)
		CTIL_N(trap)("mmap of the wide guest space failed", "CTIL_N(host_wmem_reserve)");
	CTIL_N(wmem) = m;
}

/* the ranges that are from of an alias (unix.h): each one memory with no file behind it, mapped at from */
static struct {
	uint64_t from, size;
	int fd;
} wmem_shared[CTIL_WMEM_ALIASES];
static unsigned wmem_nshared;

static int wmem_share(uint64_t from, uint64_t size)
{
	unsigned i;
	int fd;
	void *view;
	for (i = 0; i < wmem_nshared; i++)
		if (wmem_shared[i].from == from && wmem_shared[i].size >= size)
			return wmem_shared[i].fd;
	for (i = 0; i < wmem_nshared; i++)
		if (wmem_shared[i].from == from)
			break;
	if (i == CTIL_WMEM_ALIASES)
		CTIL_N(trap)("more ranges than CTIL_WMEM_ALIASES are from of an alias", "CTIL_N(host_wmem_alias)");
#if defined(__linux__)
	fd = (int)syscall(SYS_memfd_create, "xspe-wmem", 1u /* MFD_CLOEXEC */);
#else
	fd = memfd_create("xspe-wmem", MFD_CLOEXEC);
#endif
	if (fd < 0 || ftruncate(fd, (off_t)size) != 0)
		CTIL_N(trap)("memfd_create of an alias failed", "CTIL_N(host_wmem_alias)");
	/* the bytes at from now, then the memory in their place */
	view = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if (view == MAP_FAILED)
		CTIL_N(trap)("mmap of an alias failed", "CTIL_N(host_wmem_alias)");
	memcpy(view, CTIL_N(wmem) + from, size);
	munmap(view, size);
	if (mmap(CTIL_N(wmem) + from, size, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_FIXED, fd, 0) == MAP_FAILED)
		CTIL_N(trap)("mmap of an alias failed", "CTIL_N(host_wmem_alias)");
	if (i < wmem_nshared)
		close(wmem_shared[i].fd); /* a smaller memory at from before: its bytes are in the new one */
	else
		wmem_nshared++;
	wmem_shared[i].from = from;
	wmem_shared[i].size = size;
	wmem_shared[i].fd = fd;
	return fd;
}

void CTIL_N(host_wmem_alias)(uint64_t to, uint64_t from, uint64_t size)
{
	int fd = wmem_share(from, size);
	if (mmap(CTIL_N(wmem) + to, size, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_FIXED, fd, 0) == MAP_FAILED)
		CTIL_N(trap)("mmap of an alias failed", "CTIL_N(host_wmem_alias)");
}

void CTIL_N(host_wmem_unalias)(uint64_t to, uint64_t size)
{
	if (mmap(CTIL_N(wmem) + to, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON | MAP_FIXED | MAP_NORESERVE,
		 -1, 0) == MAP_FAILED)
		CTIL_N(trap)("mmap of an unalias failed", "CTIL_N(host_wmem_unalias)");
}

/* the compare-and-swaps the host cannot do in one instruction (unix.h) */
static pthread_mutex_t cas_lock = PTHREAD_MUTEX_INITIALIZER;
void CTIL_N(host_cas_lock)(void) { pthread_mutex_lock(&cas_lock); }
void CTIL_N(host_cas_unlock)(void) { pthread_mutex_unlock(&cas_lock); }

/* the lines' stripes: a spin lock each, 4096 of them, by the line's
   address; two lines of one stripe only wait for each other */
#define LINE_STRIPES 4096
static unsigned char line_stripe[LINE_STRIPES];

void CTIL_N(host_line_lock)(uint64_t ea)
{
	unsigned char *l = &line_stripe[(ea >> 7) & (LINE_STRIPES - 1)];
	while (__atomic_test_and_set(l, __ATOMIC_ACQUIRE))
		while (__atomic_load_n(l, __ATOMIC_RELAXED))
			sched_yield();
}

void CTIL_N(host_line_unlock)(uint64_t ea)
{
	__atomic_clear(&line_stripe[(ea >> 7) & (LINE_STRIPES - 1)], __ATOMIC_RELEASE);
}

uint8_t CTIL_N(host_wmem_cas128)(uint64_t ea, uint64_t oldlo, uint64_t oldhi, uint64_t newlo, uint64_t newhi)
{
	uint8_t r;
#if defined(__x86_64__) && !(defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__)
	if (!(ea & 15)) {
		/* cmpxchg16b: RDX:RAX the old value, RCX:RBX the new, ZF on success */
		uint64_t lo = oldlo, hi = oldhi;
		__asm__ __volatile__("lock cmpxchg16b %1\n\tsete %0"
				     : "=q"(r), "+m"(*(volatile uint64_t(*)[2])(void *)(CTIL_N(wmem) + ea)), "+a"(lo), "+d"(hi)
				     : "b"(newlo), "c"(newhi)
				     : "cc", "memory");
		return r;
	}
#endif
	CTIL_N(host_cas_lock)();
	r = CTIL_N(host_wmem_read64)(ea) == oldlo && CTIL_N(host_wmem_read64)(ea + 8) == oldhi;
	if (r) {
		CTIL_N(host_wmem_write64)(ea, newlo);
		CTIL_N(host_wmem_write64)(ea + 8, newhi);
	}
	CTIL_N(host_cas_unlock)();
	return r;
}

uint64_t CTIL_N(host_mem_hash)(uint32_t ea, uint32_t bytes)
{
	/* byte by byte, as the description's reference */
	uint64_t h = 0xCBF29CE484222325ull;
	uint32_t i;
	for (i = 0; i < bytes; i++)
		h = (h ^ *CTIL_N(mem_at)((uint32_t)(ea + i))) * 0x100000001B3ull;
	return h;
}

void CTIL_N(host_mem_zero)(uint32_t ea, uint32_t bytes)
{
	/* memset where it fits in the memory, else a byte at a time (the wrap, a window's top) */
	if (bytes != 0 && bytes - 1u <= CTIL_MEM_TOP && CTIL_MEM_FITS(ea, bytes)) {
		memset(CTIL_N(mem) + ea, 0, bytes);
		return;
	}
	while (bytes-- > 0)
		*CTIL_N(mem_at)(ea++) = 0;
}

/* ---- the thread machinery's host mode (src/sched/host.lisp) ---- */

/* the slots (src/sched/table.lisp, THREAD-MAX), the run loop, then the units
   (UNIT-MAX: what runs without a guest thread, the PS3's SPUs) */
#define SCHED_SLOTS 64
#define SCHED_UNITS 8
#define SCHED_WHO (SCHED_SLOTS + 1 + SCHED_UNITS)

/* the entry of a guest thread's host thread; weak: a program without the
   machinery has none, and never starts a thread */
#if defined(__APPLE__)
__attribute__((weak)) void CTIL_N(sched_thread)(uint32_t slot) { (void)slot; }
#elif defined(__GNUC__)
__attribute__((weak))
void CTIL_N(sched_thread)(uint32_t slot);
#else
void CTIL_N(sched_thread)(uint32_t slot);
#endif

static pthread_mutex_t sched_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t sched_cond[SCHED_WHO];
static pthread_once_t sched_once = PTHREAD_ONCE_INIT;

/* the condition variables wait on the monotonic clock */
static void sched_init(void)
{
	pthread_condattr_t a;
	int i;
	pthread_condattr_init(&a);
#if !defined(__APPLE__)
	pthread_condattr_setclock(&a, CLOCK_MONOTONIC);
#endif
	for (i = 0; i < SCHED_WHO; i++)
		pthread_cond_init(&sched_cond[i], &a);
	pthread_condattr_destroy(&a);
}

/* the who of this host thread: its slot, a unit's, or the run loop's (SCHED_SLOTS) for the binary's own thread */
static __thread uint32_t sched_self_1; /* the who + 1, 0: the run loop */

static void *sched_main(void *arg)
{
	sched_self_1 = (uint32_t)(uintptr_t)arg + 1u;
	/* the x87's precision control is per thread (ctilrt.h) */
	CTIL_N(fpu_init)();
	CTIL_N(sched_thread)((uint32_t)(uintptr_t)arg);
	return NULL;
}

uint32_t CTIL_N(host_sched_self)(void) { return sched_self_1 ? sched_self_1 - 1u : SCHED_SLOTS; }

int32_t CTIL_N(host_sched_start)(uint32_t slot)
{
	pthread_t t;
	pthread_attr_t a;
	int r;
	/* a guest thread's slot, or a unit's (after the run loop's) */
	if (slot == SCHED_SLOTS || slot >= SCHED_WHO || !CTIL_N(sched_thread))
		return -1;
	pthread_once(&sched_once, sched_init);
	pthread_attr_init(&a);
	pthread_attr_setdetachstate(&a, PTHREAD_CREATE_DETACHED);
	pthread_attr_setstacksize(&a, (size_t)8 << 20);   /* the interpreter recurses little, the HLE some */
	r = pthread_create(&t, &a, sched_main, (void *)(uintptr_t)slot);
	pthread_attr_destroy(&a);
	return r == 0 ? 0 : -1;
}

void CTIL_N(host_sched_lock)(void)
{
	pthread_once(&sched_once, sched_init);
	pthread_mutex_lock(&sched_lock);
}

void CTIL_N(host_sched_unlock)(void) { pthread_mutex_unlock(&sched_lock); }

void CTIL_N(host_sched_wait)(uint32_t who, uint64_t usec)
{
	struct timespec ts;
	if (who >= SCHED_WHO)
		return;
	if (!usec) {
		pthread_cond_wait(&sched_cond[who], &sched_lock);
		return;
	}
#if defined(__APPLE__)
	ts.tv_sec = (time_t)(usec / 1000000u);
	ts.tv_nsec = (long)(usec % 1000000u) * 1000L;
	pthread_cond_timedwait_relative_np(&sched_cond[who], &sched_lock, &ts);
#else
	clock_gettime(CLOCK_MONOTONIC, &ts);
	ts.tv_sec += (time_t)(usec / 1000000u);
	ts.tv_nsec += (long)(usec % 1000000u) * 1000;
	if (ts.tv_nsec >= 1000000000L) {
		ts.tv_sec++;
		ts.tv_nsec -= 1000000000L;
	}
	pthread_cond_timedwait(&sched_cond[who], &sched_lock, &ts);
#endif
}

void CTIL_N(host_sched_signal)(uint32_t who)
{
	if (who < SCHED_WHO)
		pthread_cond_signal(&sched_cond[who]);
}

void CTIL_N(host_sched_broadcast)(void)
{
	int i;
	for (i = 0; i < SCHED_WHO; i++)
		pthread_cond_broadcast(&sched_cond[i]);
}

uint64_t CTIL_N(host_sched_usec)(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000u + (uint64_t)ts.tv_nsec / 1000u;
}
