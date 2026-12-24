/* fstest.c - the horizon resolute's calls under a main of the test's own: the options, the guest's files with a save
 * made anew over the old one, renames, listings and host files. SPDX-License-Identifier: GPL-3.0-or-later
 *
 * A check that fails traps with its line.
 */
#include <string.h>

#include "horizon.h"
#include "concodes.h"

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

/* addresses kept in data: the program moved itself there (start.c) */
static void (*volatile stored)(void) = CTIL_N(main);
static const char *volatile words[2] = { "one", "two" };

void CTIL_N(main)(void)
{
	int32_t h;
	uint32_t n, m;

	/* the options' file: --first with its value, and second */
	CHECK(CTIL_N(host_arg)(0, BACK, 32) == 7 && back_is(BACK, "--first"));
	CHECK(CTIL_N(host_arg)(1, BACK, 32) == 7 && back_is(BACK, "one two"));
	CHECK(CTIL_N(host_arg)(2, BACK, 32) == 6 && back_is(BACK, "second"));

	CHECK(CTIL_N(host_fs_mkdir)(NAME, put(NAME, "/d")) == 0);
	CHECK(CTIL_N(host_fs_mkdir)(NAME, put(NAME, "/d")) == CON_FS_EEXIST);
	CHECK(stat_of("/d") == CON_FS_EISDIR);
	CHECK(stat_of("/d/save") == CON_FS_ENOENT);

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

	CHECK(stored == CTIL_N(main) && !strcmp(words[1], "two"));

	n = put(DATA, "fstest: all checks passed\n");
	CTIL_N(host_write_bytes)(DATA, n);
	CTIL_N(host_exit_status)(7);
}
