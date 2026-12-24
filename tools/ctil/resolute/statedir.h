/* SPDX-License-Identifier: GPL-3.0-or-later */
/* statedir.h - the platform's folder for each kind of state: one table, read from the environment (docs/design.md,
 * "Where state goes")
 *
 * A header of the resolutes, which stand alone (a test copies their folder), so that unix.c, which many tests
 * compile alone, takes the table with no other file to link. What the GUI does with the folders is
 * tools/state/state.c's. An Android app's folders are the system's, given at run time, not the environment's:
 * tools/ctil/resolute/android/state.c (#1802).
 *
 * A variable that is empty or not absolute counts as unset, one that names a file is refused, and so is a path cut
 * short. HOME must name a folder.
 */
#ifndef XSPE_STATEDIR_H
#define XSPE_STATEDIR_H

#include <errno.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

/* 1: the platform's folders with no exception, and nothing beside the executable. 0, the default: portable */
#ifndef XSPE_FILE_SPEC_COMPLIANT
#define XSPE_FILE_SPEC_COMPLIANT 0
#endif

#if XSPE_FILE_SPEC_COMPLIANT && !defined(__APPLE__)
#error "XSPE_FILE_SPEC_COMPLIANT has its row on macOS only (#1800): Linux and the BSDs are #1799, Windows #1801"
#endif

enum state_kind {
	ST_DATA,    /* the source clone */
	ST_CONFIG,  /* <prog>.cfg */
	ST_CACHE,   /* the build trees, with the kits and the caches in them */
	ST_LOG,     /* log.txt */
	ST_RUNTIME, /* temporary files */
};

/* A, a '/' unless A ends with one, and B -> 0, or -1 when OUT is too small */
static inline int state_join(char *out, size_t size, const char *a, const char *b)
{
	size_t k = strlen(a);
	int n = snprintf(out, size, "%s%s%s", a, k && a[k - 1] == '/' ? "" : "/", b);
	return n >= 0 && (size_t)n < size ? 0 : -1;
}

static inline int state_copy(char *out, size_t size, const char *s)
{
	int n = snprintf(out, size, "%s", s);
	return n >= 0 && (size_t)n < size ? 0 : -1;
}

/* a path from a root: "/", and on Windows and MS-DOS "\" and "X:/" or "X:\" too */
static inline int state_absolute(const char *p)
{
#if defined(_WIN32) || defined(__DJGPP__)
	if (((p[0] >= 'A' && p[0] <= 'Z') || (p[0] >= 'a' && p[0] <= 'z')) && p[1] == ':')
		p += 2;
	return p[0] == '/' || p[0] == '\\';
#else
	return p[0] == '/';
#endif
}

static inline int state_is_dir(const char *path)
{
	struct stat st;
	return stat(path, &st) == 0 && S_ISDIR(st.st_mode);
}

/* HOME/TAIL -> 0, or -1, with errno 0 when there is no home folder */
static inline int state_home(const char *tail, char *out, size_t size)
{
	const char *h = getenv("HOME");
	if (!h || !state_absolute(h) || !state_is_dir(h)) {
		errno = 0;
		return -1;
	}
	return state_join(out, size, h, tail);
}

/* the folder V names: 1 with it in OUT, 0 when V is no absolute path, -1 when it names a file (errno: ENOTDIR) or is
   too long */
static inline int state_named(const char *v, char *out, size_t size)
{
	struct stat st;
	if (!v || !state_absolute(v))
		return 0;
	if (stat(v, &st) == 0) {
		if (!S_ISDIR(st.st_mode)) {
			errno = ENOTDIR;
			return -1;
		}
	} else if (errno != ENOENT)
		return -1;
	return state_copy(out, size, v) == 0 ? 1 : -1;
}

/* the XDG variable's value V, else HOME/TAIL */
static inline int state_xdg(const char *v, const char *tail, char *out, size_t size)
{
	int r = state_named(v, out, size);
	return r ? (r > 0 ? 0 : -1) : state_home(tail, out, size);
}

/* the portable config's: $XDG_CONFIG_HOME, else ~/.config, on every system */
static inline int state_portable_config(char *out, size_t size)
{
	return state_xdg(getenv("XDG_CONFIG_HOME"), ".config", out, size);
}

/* KIND's folder on this platform into OUT, not made here -> 0, or -1 */
static inline int state_base(enum state_kind kind, char *out, size_t size)
{
	switch (kind) {
	case ST_RUNTIME:
		/* macOS: launchd's folder for the user, not the /tmp of every user [APPLEFS] */
		if (state_named(getenv("TMPDIR"), out, size) > 0)
			return 0;
#if XSPE_FILE_SPEC_COMPLIANT
		return -1;
#else
		return state_copy(out, size, "/tmp");
#endif
	case ST_CONFIG:
#if XSPE_FILE_SPEC_COMPLIANT
		return state_home("Library/Application Support", out, size);
#else
		return state_portable_config(out, size);
#endif
#if defined(__APPLE__)
	/* the Library table of the File System Programming Guide [APPLEFS] */
	case ST_DATA:
		return state_home("Library/Application Support", out, size);
	case ST_CACHE:
		return state_home("Library/Caches", out, size);
	case ST_LOG:
		return state_home("Library/Logs", out, size);
#else
	case ST_DATA:
		return state_xdg(getenv("XDG_DATA_HOME"), ".local/share", out, size);
	case ST_CACHE:
		return state_xdg(getenv("XDG_CACHE_HOME"), ".cache", out, size);
	case ST_LOG:
		return state_xdg(getenv("XDG_STATE_HOME"), ".local/state", out, size);
#endif
	}
	return -1;
}

#endif
