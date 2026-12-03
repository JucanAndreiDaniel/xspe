/* statefs.c - tests/lower/statefs.lisp: a save state's open files under another fs root, an older KITSTAT1 state,
 * and a file that cannot be reopened; every path relative to the test's directory, so the output is the same
 * wherever the build is */
#define _POSIX_C_SOURCE 200809L /* setenv */
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#include "unix.h"

#define STATEFS_PATH_EA 0x10000u
#define STATEFS_READ_EA 0x20000u

/* ROOT/dev_hdd0/f.txt holding TEXT */
static void statefs_put(const char *root, const char *text)
{
	char p[256];
	FILE *f;
	mkdir("statefs", 0777);
	mkdir(root, 0777);
	snprintf(p, sizeof p, "%s/dev_hdd0", root);
	mkdir(p, 0777);
	snprintf(p, sizeof p, "%s/dev_hdd0/f.txt", root);
	f = fopen(p, "wb");
	if (!f || fputs(text, f) < 0 || fclose(f)) {
		printf("cannot write %s\n", p);
		exit(1);
	}
}

/* 4 bytes from handle H, as the guest reads them */
static void statefs_read(int32_t h, const char *what)
{
	char b[5] = {0};
	int64_t n = CTIL_N(host_fs_read)((uint32_t)h, STATEFS_READ_EA, 4);
	if (n == 4)
		memcpy(b, CTIL_N(mem) + STATEFS_READ_EA, 4);
	printf("%s: read %lld, \"%s\"\n", what, (long long)n, b);
}

static int32_t statefs_load(const char *state, const char *root)
{
	setenv(CTIL_ENV("LOAD_STATE"), state, 1);
	setenv(CTIL_ENV("FS_ROOT"), root, 1);
	return CTIL_N(host_state_load)();
}

/* FROM (KITSTAT2) rewritten as TO in the KITSTAT1 layout, its one file named by the host path HOST */
static void statefs_v1(const char *from, const char *to, const char *host)
{
	FILE *f = fopen(from, "rb"), *t = fopen(to, "wb");
	char head[20], name[1024];
	uint32_t n, i, h, flags, kind, len, hl = (uint32_t)strlen(host);
	int64_t pos;
	int c;
	if (!f || !t || fread(head, 1, 20, f) != 20)
		exit(1);
	memcpy(&n, head + 16, 4);
	memcpy(head, "KITSTAT1", 8);
	fwrite(head, 1, 20, t);
	for (i = 0; i < n; i++) {
		if (fread(&h, 4, 1, f) != 1 || fread(&flags, 4, 1, f) != 1 || fread(&pos, 8, 1, f) != 1 ||
		    fread(&kind, 4, 1, f) != 1 || fread(&len, 4, 1, f) != 1 || len >= sizeof name ||
		    fread(name, 1, len, f) != len)
			exit(1);
		fwrite(&h, 4, 1, t);
		fwrite(&flags, 4, 1, t);
		fwrite(&pos, 8, 1, t);
		fwrite(&hl, 4, 1, t);
		fwrite(host, 1, hl, t);
	}
	while ((c = getc(f)) != EOF)
		putc(c, t);
	fclose(f);
	fclose(t);
}

void CTIL_N(host_test_statefs)(void)
{
	static const char guest[] = "/dev_hdd0/f.txt";
	int32_t h;
	statefs_put("statefs/a", "AAAA0123");
	statefs_put("statefs/b", "BBBB4567");
	setenv(CTIL_ENV("FS_ROOT"), "statefs/a", 1);
	memcpy(CTIL_N(mem) + STATEFS_PATH_EA, guest, sizeof guest - 1);
	h = CTIL_N(host_fs_open)(STATEFS_PATH_EA, (uint32_t)(sizeof guest - 1), 0);
	printf("opened %s under statefs/a: handle %d, at %lld\n", guest, h, (long long)CTIL_N(host_fs_seek)((uint32_t)h, 4, 0));
	setenv(CTIL_ENV("LOAD_STATE"), "statefs/s2.st", 1);
	printf("saved: %d\n", CTIL_N(host_state_save)());
	statefs_read(h, "under statefs/a, after the save");
	printf("loaded under statefs/b: %d\n", statefs_load("statefs/s2.st", "statefs/b"));
	statefs_read(h, "the handle, reopened under statefs/b");
	statefs_v1("statefs/s2.st", "statefs/s1.st", "statefs/a/dev_hdd0/f.txt");
	printf("KITSTAT1 loaded under statefs/b: %d\n", statefs_load("statefs/s1.st", "statefs/b"));
	statefs_read(h, "the handle, reopened at its host path");
	printf("KITSTAT1 loaded again: %d\n", statefs_load("statefs/s1.st", "statefs/b"));
	if (remove("statefs/b/dev_hdd0/f.txt"))
		printf("cannot remove statefs/b/dev_hdd0/f.txt: %s\n", strerror(errno));
	fflush(stdout);
	printf("loaded under statefs/b with its file gone: %d\n", statefs_load("statefs/s2.st", "statefs/b"));
	statefs_read(h, "the handle");
}
