/* fstest.c - the horizon resolute's calls under a main of the test's own: the options, the guest's files with a save
 * made anew over the old one, renames, listings and host files, and the recompiler's code memory with blocks of the
 * test's own. With the option stop-trap or stop-exception it opens
 * files and stops there. With --code-on-a-thread a second thread runs a block, which ends the run, and else host
 * threads run with the machine lock and its waits. SPDX-License-Identifier: GPL-3.0-or-later
 *
 * A check that fails traps with its line.
 */
#include <string.h>

#include "horizon.h"
#include "concodes.h"
#include "setting.h"
#include "step.h"

#define STR2(x) #x
#define STR(x) STR2(x)
#define CHECK(c)                                                                                                       \
	do {                                                                                                           \
		if (!(c))                                                                                              \
			CTIL_N(trap)("a check failed", "fstest.c line " STR(__LINE__));                                \
	} while (0)

/* guest offsets */
enum { NAME = 0x1000, NAME2 = 0x2000, DATA = 0x3000, BACK = 0x4000 };

static uint32_t put(uint32_t ea, const char *s)
{
	CTIL_N(host_mem_put)((const uint8_t *)s, ea, (uint32_t)strlen(s));
	return (uint32_t)strlen(s);
}

static int back_is(uint32_t ea, const char *s)
{
	char buf[64];
	size_t n = strlen(s);
	CTIL_N(host_mem_get)((uint8_t *)buf, ea, (uint32_t)n);
	return !memcmp(buf, s, n);
}

/* the file NAME made anew with TEXT */
static void save(const char *name, const char *text)
{
	int32_t h = CTIL_N(host_fs_open)(NAME, put(NAME, name), CON_O_WRONLY | CON_O_CREATE | CON_O_EMPTY);
	CHECK(h >= 0);
	CHECK(CTIL_N(host_fs_write)((uint32_t)h, DATA, put(DATA, text)) == (int64_t)strlen(text));
	CHECK(CTIL_N(host_fs_close)((uint32_t)h) == 0);
}

static void reads(const char *name, const char *text)
{
	int32_t h = CTIL_N(host_fs_open)(NAME, put(NAME, name), 0);
	CHECK(h >= 0);
	CHECK(CTIL_N(host_fs_size)((uint32_t)h) == (int64_t)strlen(text));
	CHECK(CTIL_N(host_fs_read)((uint32_t)h, BACK, 64) == (int64_t)strlen(text));
	CHECK(back_is(BACK, text));
	CHECK(CTIL_N(host_fs_close)((uint32_t)h) == 0);
}

static int64_t stat_of(const char *name) { return CTIL_N(host_fs_stat)(NAME, put(NAME, name)); }

static int32_t entry(const char *dir, uint32_t i) { return CTIL_N(host_fs_dirent)(NAME, put(NAME, dir), i, BACK, 32); }

#define NOP 0xD503201Fu
#define RET 0xD65F03C0u
#define MOVZ_W0(n) (0x52800000u | ((uint32_t)(n) << 5))

/* a block that answers N */
static uint32_t block(uint32_t n)
{
	const uint32_t code[2] = { MOVZ_W0(n), RET };
	return CTIL_N(host_code_commit)((const uint8_t *)code, sizeof code);
}

/* code memory (codehz.c): blocks and stubs written while earlier ones stay, one across the chunks of the mapping,
 * and the region used again */
static void code(void)
{
	static uint32_t big[32768];
	const uint32_t stub[2] = { MOVZ_W0(3), RET };
	uint32_t a, b, c, i;
	uint32_t (*s)(void);

	a = block(41);
	s = (uint32_t (*)(void))(uintptr_t)CTIL_N(host_code_stub)((const uint8_t *)stub, sizeof stub);
	CHECK(CTIL_N(host_code_run)(a, NULL) == 41);
	b = block(7);
	CHECK(CTIL_N(host_code_run)(a, NULL) == 41 && CTIL_N(host_code_run)(b, NULL) == 7 && s() == 3);
	for (i = 0; i < 32766; i++)
		big[i] = NOP;
	big[32766] = MOVZ_W0(9);
	big[32767] = RET;
	CHECK(CTIL_N(host_code_commit)((const uint8_t *)big, sizeof big) != 0xFFFFFFFFu);
	c = CTIL_N(host_code_commit)((const uint8_t *)big, sizeof big);
	CHECK(CTIL_N(host_code_run)(c, NULL) == 9 && CTIL_N(host_code_run)(b, NULL) == 7);
	CTIL_N(host_code_reset)();
	a = block(15);
	CHECK(a == 0 && CTIL_N(host_code_run)(a, NULL) == 15 && s() == 3);
}

/* a loader's config: an entry with a key that nobody knows is passed over, but when it is marked mandatory the program
 * ends with module 346 and 100 + the key; a key that the program knows may be marked so */
static void config(void)
{
	struct entry {
		uint32_t key, flags;
		uint64_t value[2];
	} e[3] = { { 5, 1, { 0, 0 } }, { 77, 0, { 0, 0 } }, { 0, 0, { 0, 0 } } };
	CHECK(hz_config_refused(NULL) == 0);
	CHECK(hz_config_refused(e) == 0);
	e[1].flags = 1;
	CHECK(hz_config_refused(e) == (346u | (100u + 77u) << 9));
}

/* host threads: each counts under the machine lock, keeps a variable of its own, and waits until all have */
#define WORKERS 4u
#define ROUNDS 20000u
static uint32_t total, arrived, gone, go, worker_block;
static __thread uint32_t mine;
static __thread uint8_t wide[0x6000]; /* a thread's block is as large as its variables */

void CTIL_N(sched_thread)(uint32_t who)
{
	uint32_t i;
	if (worker_block != 0xFFFFFFFFu) {
		CTIL_N(host_code_run)(worker_block, NULL); /* a second thread's: the run ends here */
		return;
	}
	CHECK(CTIL_N(host_sched_self)() == who);
	CHECK(!CTIL_N(host_sched_held)());
	mine = who;
	CHECK(wide[sizeof wide - 1] == 0);
	wide[sizeof wide - 1] = (uint8_t)(who + 1);
	for (i = 0; i < ROUNDS; i++) {
		CTIL_N(host_sched_lock)();
		total = total + 1;
		CTIL_N(host_sched_unlock)();
		CTIL_N(host_rec_count_add)(3, 1);
	}
	CTIL_N(host_sched_lock)();
	CHECK(CTIL_N(host_sched_held)() && mine == who && wide[sizeof wide - 1] == (uint8_t)(who + 1));
	arrived++;
	CTIL_N(host_sched_signal)(256); /* the run loop's */
	while (!go)
		CTIL_N(host_sched_wait)(who, 1000000);
	gone++;
	CTIL_N(host_sched_signal)(256);
	CTIL_N(host_sched_unlock)();
}

static void threads(void)
{
	uint32_t i, k;
	uint64_t a;
	mine = 99;
	for (i = 0; i < WORKERS; i++)
		CHECK(CTIL_N(host_sched_start)(i) == 0);
	CTIL_N(host_sched_lock)();
	while (arrived < WORKERS)
		CTIL_N(host_sched_wait)(256, 1000000);
	CHECK(total == WORKERS * ROUNDS && mine == 99 && gone == 0);
	/* a wait that nobody signals ends by its time, with the lock again */
	a = CTIL_N(host_sched_usec)();
	CTIL_N(host_sched_wait)(256, 3000);
	CHECK(CTIL_N(host_sched_usec)() >= a + 3000 && CTIL_N(host_sched_held)());
	go = 1;
	CTIL_N(host_sched_broadcast)();
	while (gone < WORKERS)
		CTIL_N(host_sched_wait)(256, 1000000);
	CTIL_N(host_sched_unlock)();
	/* more threads, one after another, than the table holds at once: an ended one's place is used again */
	for (k = 0; k < 40; k++) {
		CTIL_N(host_sched_lock)();
		arrived = 0;
		CTIL_N(host_sched_unlock)();
		CHECK(CTIL_N(host_sched_start)(5) == 0);
		CTIL_N(host_sched_lock)();
		while (!arrived)
			CTIL_N(host_sched_wait)(256, 1000000);
		CTIL_N(host_sched_unlock)();
	}
	/* each thread's counters are its own, and an ended one's stay in the sum */
	CHECK(CTIL_N(host_rec_count)(3) == (WORKERS + 40u) * (uint64_t)ROUNDS);
}

/* three frames on two buffers, each a picture of its own: the kit that runs this hashes what it shows */
#define FRAME_W 64u
#define FRAME_H 48u
static _Alignas(4096) uint8_t frame_mem[2 * 0x4000];
static void frames(struct hz_layer *l)
{
	struct hz_frames f;
	uint32_t *px, n, x, y;
	CHECK(hz_frames_bytes(FRAME_W, FRAME_H) <= sizeof frame_mem);
	CHECK(hz_frames_open(&f, l, FRAME_W, FRAME_H, frame_mem) == 0);
	for (n = 0; n < 3; n++) {
		CHECK(hz_frame_begin(&f, l, &px) == 0);
		for (y = 0; y < FRAME_H; y++)
			for (x = 0; x < FRAME_W; x++)
				px[y * f.stride + x] = 0xFF000000u | x * 4u | y * 5u << 8 | n * 100u << 16;
		CHECK(hz_frame_end(&f, l) == 0);
	}
	hz_frames_close(&f, l);
}

/* the display's layer: its buffer queue's id, again after a close */
static void display(void)
{
	struct hz_layer l;
	uint32_t i;
	for (i = 0; i < 2; i++) {
		CHECK(hz_layer_open(&l) == 0);
		CHECK(l.relay != 0 && l.binder == 1);
		if (i == 1)
			frames(&l);
		hz_layer_close(&l);
		CHECK(l.binder == 0 && l.relay == 0);
	}
}

/* addresses kept in data: the program moved itself there (start.c) */
static uint32_t (*volatile stored)(uint32_t) = block;
static const char *volatile words[2] = { "one", "two" };

void CTIL_N(main)(void)
{
	int32_t h;
	uint32_t n, m;

	/* the ways out of a program that something stops: with files open, one of them for writing */
	if (CTIL_N(host_arg)(0, BACK, 32) > 5 && back_is(BACK, "stop-")) {
		int trap = back_is(BACK, "stop-trap");
		CHECK(CTIL_N(setting_put)("FS_ROOT", "--fs-root", "/new/saves") == 0);
		h = CTIL_N(host_fs_open)(NAME, put(NAME, "/left"), CON_O_WRONLY | CON_O_CREATE | CON_O_EMPTY);
		CHECK(h >= 0 && CTIL_N(host_file_open)(NAME, put(NAME, "fstest.txt")) >= 0);
		if (trap)
			CTIL_N(trap)("stopped as asked", "fstest.c");
		__asm__ __volatile__("udf #0");
	}

	worker_block = 0xFFFFFFFFu;
	if (CTIL_N(host_arg)(0, BACK, 32) > 0 && back_is(BACK, "--code-on-a-thread")) {
		worker_block = block(1);
		CHECK(CTIL_N(host_code_run)(worker_block, NULL) == 1);
		CHECK(CTIL_N(host_sched_start)(0) == 0);
		for (;;)
			CTIL_N(host_sleep_usec)(1000);
	}

	/* the pads, with a script's input that the kit's hid gives: hzhost/pads.txt presses the bottom and the right
	 * face button and Start, and holds the left stick right and up */
	if (CTIL_N(host_arg)(0, BACK, 32) > 0 && back_is(BACK, "--pads")) {
		uint64_t s = 0;
		int i;
		for (i = 0; i < 1000 && !(uint32_t)s; i++) {
			s = CTIL_N(host_hid_sample)(0);
			CTIL_N(host_sleep_usec)(2000);
		}
		CHECK(s == (1ull << 32 | 1u << 3 | 1u << 13 | 1u << 14));
		/* (the stick's travel is a byte in the script) */
		CHECK(CTIL_N(host_hid_axis)(0, 0) > 15000 && CTIL_N(host_hid_axis)(0, 0) < 17500);
		CHECK(CTIL_N(host_hid_axis)(0, 1) < -32000);
		CHECK(CTIL_N(host_hid_axis)(0, 2) == 0 && CTIL_N(host_hid_axis)(0, 3) == 0);
		CHECK((uint32_t)CTIL_N(host_hid_sample)(1) == 0 && CTIL_N(host_hid_sample)(1) >> 32 == 0);
		CTIL_N(host_write_bytes)(DATA, put(DATA, "fstest: the pads answered\n"));
		CTIL_N(host_exit_status)(7);
		return;
	}

	/* the sound: 6 periods of a ramp, more than the output holds at once, so the last waits for room. Frame i is
	 * left 8i + 1, right its negative */
	if (CTIL_N(host_arg)(0, BACK, 32) > 0 && back_is(BACK, "--sound")) {
		uint32_t period, i, p, frame = 0;
		CHECK(CTIL_N(host_audio_open)(0, 48000) == 1);
		period = CTIL_N(host_audio_info)(2);
		for (p = 0; p < 6; p++) {
			CTIL_N(host_audio_begin)(frame, period);
			for (i = 0; i < period; i++, frame++)
				CTIL_N(host_audio_store)(i, (int32_t)(frame * 8 % 30000) + 1, -(int32_t)(frame * 8 % 30000) - 1);
			CTIL_N(host_audio_commit)(0, period, frame);
		}
		CHECK(CTIL_N(host_audio_wait)(frame) == frame);
		CTIL_N(host_write_bytes)(DATA, put(DATA, "fstest: the sound played\n"));
		CTIL_N(host_exit_status)(7);
		return;
	}

	/* a kernel's question to the CPU (step.h): nothing is known of it here, so its text runs */
	CHECK(CTIL_N(host_step_has)(1, 7, 0, 1, 29) == 0 && CTIL_N(host_step_has)(2, 0, 0, 0, 20) == 0);
	CHECK(CTIL_N(host_step_lane32)(CTIL_N(host_step_lanes32)(1, 2, 3, 4), 2) == 3);

	/* the options' file: --first with its value, and second */
	CHECK(CTIL_N(host_arg)(0, BACK, 32) == 7 && back_is(BACK, "--first"));
	CHECK(CTIL_N(host_arg)(1, BACK, 32) == 7 && back_is(BACK, "one two"));
	CHECK(CTIL_N(host_arg)(2, BACK, 32) == 6 && back_is(BACK, "second"));

	/* the guest's files lie in a folder from the SD card's root, of which no name is there yet */
	CHECK(CTIL_N(setting_put)("FS_ROOT", "--fs-root", "/new/saves") == 0);
	CHECK(CTIL_N(host_fs_mkdir)(NAME, put(NAME, "/d")) == 0);
	CHECK(CTIL_N(host_fs_mkdir)(NAME, put(NAME, "/d")) == CON_FS_EEXIST);
	CHECK(stat_of("/d") == CON_FS_EISDIR);
	CHECK(stat_of("/d/save") == CON_FS_ENOENT);
	/* a name that climbs is refused, with a backslash too; two dots within a name are a name */
	CHECK(stat_of("/d/../d") == CON_FS_EINVAL && stat_of("..") == CON_FS_EINVAL);
	CHECK(stat_of("/d\\..\\d") == CON_FS_EINVAL && stat_of("/d/..\\d") == CON_FS_EINVAL);
	CHECK(stat_of("/d/..x") == CON_FS_ENOENT && stat_of("/d/x..") == CON_FS_ENOENT);

	/* a save made anew, then made anew again: the second takes the first's place, though Horizon renames onto no
	 * file that is there */
	save("/d/save", "the first contents");
	reads("/d/save", "the first contents");
	save("/d/save", "second");
	reads("/d/save", "second");
	CHECK(stat_of("/d/save.new") == CON_FS_ENOENT && stat_of("/d/save.part") == CON_FS_ENOENT);
	CHECK(stat_of("/d/save") == 6);

	/* written in place at an offset, and past its end */
	h = CTIL_N(host_fs_open)(NAME, put(NAME, "/d/save"), CON_O_WRONLY);
	CHECK(h >= 0);
	CHECK(CTIL_N(host_fs_seek)((uint32_t)h, -2, 2) == 4);
	CHECK(CTIL_N(host_fs_write)((uint32_t)h, DATA, put(DATA, "XYZW")) == 4);
	CHECK(CTIL_N(host_fs_close)((uint32_t)h) == 0);
	reads("/d/save", "secoXYZW");

	/* a rename onto a file that is there */
	save("/d/b", "bee");
	n = put(NAME, "/d/save");
	m = put(NAME2, "/d/b");
	CHECK(CTIL_N(host_fs_rename)(NAME, n, NAME2, m) == 0);
	reads("/d/b", "secoXYZW");
	CHECK(stat_of("/d/save") == CON_FS_ENOENT);

	/* a listing, in order */
	save("/d/c", "");
	save("/d/a", "a");
	CHECK(CTIL_N(host_fs_mkdir)(NAME, put(NAME, "/d/e")) == 0);
	CHECK(entry("/d", 0) == 1 && back_is(BACK, "a"));
	CHECK(entry("/d", 1) == 1 && back_is(BACK, "b"));
	CHECK(entry("/d", 2) == 1 && back_is(BACK, "c"));
	CHECK(entry("/d", 3) == (1 | 0x10000) && back_is(BACK, "e"));
	CHECK(entry("/d", 4) == CON_FS_ENOENT);
	CHECK(CTIL_N(host_fs_unlink)(NAME, put(NAME, "/d/a")) == 0);
	CHECK(entry("/d", 0) == 1 && back_is(BACK, "b"));
	CHECK(CTIL_N(host_fs_unlink)(NAME, put(NAME, "/d")) == CON_FS_ENOTEMPTY);

	/* a host file, by its name in the program's folder */
	h = CTIL_N(host_file_open)(NAME, put(NAME, "fstest.txt"));
	CHECK(h >= 0);
	CHECK(CTIL_N(host_file_size)((uint32_t)h) > 20);
	CHECK(CTIL_N(host_file_read)((uint32_t)h, 2, BACK, 3) == 3 && back_is(BACK, "the"));
	CHECK(CTIL_N(host_file_close)((uint32_t)h) == 0);

	/* the clock goes on across a sleep */
	{
		uint64_t a = CTIL_N(host_real_usec)();
		CTIL_N(host_sleep_usec)(2000);
		CHECK(CTIL_N(host_real_usec)() >= a + 2000);
	}

	CHECK(stored == block && !strcmp(words[1], "two"));
	config();
	code();
	threads();
	display();

	n = put(DATA, "fstest: all checks passed\n");
	CTIL_N(host_write_bytes)(DATA, n);
	CTIL_N(host_exit_status)(7);
}
