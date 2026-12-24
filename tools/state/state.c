/* SPDX-License-Identifier: GPL-3.0-or-later */
/* state.c - where the GUI keeps its state (state.h; docs/design.md, "Where state goes")
 *
 * Portable, the default: the source clone, the build trees and the kits stay in the folder the user extracted, and
 * the platform's data folder takes the clone only where that folder cannot hold it: it is read-only, or an app
 * bundle, whose seal a single write breaks.
 *
 * XSPE_FILE_SPEC_COMPLIANT=1: the platform's folders with no exception. macOS has its row, Apple's File System
 * Programming Guide [APPLEFS]: the folder is the bundle identifier, dev.xspe.gui.
 *
 * Nothing here deletes or moves what an older build left.
 */
#if defined(_WIN32)
#include "winport.h" /* mkdir's two arguments and realpath, tools/gui/win */
#elif defined(__linux__) && !defined(_GNU_SOURCE)
#define _GNU_SOURCE
#endif

#include "state.h"

#include <inttypes.h>
#include <limits.h>
#include <sys/types.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

int state_app(enum state_kind kind, char *out, size_t size)
{
	char base[PATH_MAX];
	const char *name = "xspe";
	if (state_base(kind, base, sizeof base) != 0)
		return -1;
#if defined(__APPLE__)
	if (kind != ST_RUNTIME && (kind != ST_CONFIG || XSPE_FILE_SPEC_COMPLIANT))
		name = "dev.xspe.gui";
#else
	if (kind == ST_LOG)
		name = "xspe/log";
#endif
	return state_join(out, size, base, name);
}

/* ---- the bundle guard ---- */

#if defined(__APPLE__)
static int ends_with(const char *s, size_t n, const char *tail)
{
	size_t k = strlen(tail);
	return n >= k && !memcmp(s + n - k, tail, k);
}

/* PATH with its links resolved; of a path that does not exist, those of the longest part that does */
static int real_path(const char *path, char *out, size_t size)
{
	char head[PATH_MAX], real[PATH_MAX];
	if (state_copy(head, sizeof head, path) != 0)
		return -1;
	size_t n = strlen(head);
	while (!realpath(n ? head : ".", real)) {
		if (n == 0)
			return -1;
		/* one name less: "a/b" to "a", "a" to "", "/a" to "/" */
		while (n && head[n - 1] == '/')
			n--;
		while (n && head[n - 1] != '/')
			n--;
		while (n > 1 && head[n - 1] == '/')
			n--;
		head[n] = 0;
	}
	const char *rest = path + n;
	while (*rest == '/')
		rest++;
	return *rest ? state_join(out, size, real, rest) : state_copy(out, size, real);
}

/* Contents/ is a macOS bundle's; an iOS bundle is flat: Info.plist beside the executable */
static int bundle_path(const char *p)
{
	size_t n = strlen(p);
	if (strstr(p, "/Contents/") || ends_with(p, n, "/Contents"))
		return 1;
	char dir[PATH_MAX], plist[PATH_MAX];
	if (state_copy(dir, sizeof dir, p) != 0)
		return 0;
	int parent = 1;
	for (char *s; (s = strrchr(dir, '/')) != NULL && s > dir; parent = 0) {
		*s = 0;
		if ((parent || ends_with(dir, (size_t)(s - dir), ".app"))
		    && state_join(plist, sizeof plist, dir, "Info.plist") == 0 && access(plist, F_OK) == 0)
			return 1;
	}
	return 0;
}
#endif

int state_in_bundle(const char *path)
{
#if defined(__APPLE__)
	char real[PATH_MAX];
	if (!path || !path[0])
		return 0;
	return bundle_path(path) || (real_path(path, real, sizeof real) == 0 && bundle_path(real));
#else
	(void)path;
	return 0;
#endif
}

int state_holds(const char *dir)
{
	char in[PATH_MAX];
	return state_is_dir(dir) && access(dir, W_OK) == 0 && state_join(in, sizeof in, dir, "src") == 0
	       && !state_in_bundle(in);
}

/* ---- folders ---- */

static int mkdir_mode(const char *path, mode_t mode)
{
	char p[PATH_MAX];
	(void)mode;
	if (!path || !path[0] || state_copy(p, sizeof p, path) != 0)
		return -1;
	if (state_in_bundle(path)) {
		fprintf(stderr, "state: %s is inside an app bundle, which is never written to\n", path);
		return -1;
	}
	/* a parent that cannot be made is told by the last mkdir: some systems do not answer EEXIST for one that is
	   there ("C:", a read-only volume) */
	for (char *s = p + 1; *s; s++)
		if (*s == '/') {
			*s = 0;
			mkdir(p, mode);
			*s = '/';
		}
	int e = mkdir(p, mode) == 0 ? 0 : errno;
	if (state_is_dir(p))
		return 0;
	errno = e && e != EEXIST ? e : ENOTDIR; /* (a file is there, or a link to nothing) */
	return -1;
}

int state_mkapp(enum state_kind kind)
{
	char base[PATH_MAX], app[PATH_MAX];
	if (state_base(kind, base, sizeof base) != 0 || state_app(kind, app, sizeof app) != 0)
		return -1;
	return mkdir_mode(base, 0755) == 0 && mkdir_mode(app, 0700) == 0 ? 0 : -1;
}

int state_mkdir(const char *path)
{
	return mkdir_mode(path, 0700);
}

/* ---- the source tree ---- */

int state_is_tree(const char *dir)
{
	char p[PATH_MAX];
	return state_join(p, sizeof p, dir, "src/sys") == 0 && state_is_dir(p)
	       && state_join(p, sizeof p, dir, "CMakeLists.txt") == 0 && access(p, R_OK) == 0;
}

int state_src(char *out, size_t size)
{
	char app[PATH_MAX], src[PATH_MAX];
	if (state_app(ST_DATA, app, sizeof app) != 0 || state_join(src, sizeof src, app, "src") != 0)
		return -1;
#if defined(__APPLE__)
	/* the folder of the builds before the bundle identifier (#1800, "Migration") */
	char old[PATH_MAX];
	if (!state_is_tree(src) && state_home("Library/Application Support/xspe/src", old, sizeof old) == 0
	    && state_is_tree(old)) {
		static int said;
		if (!said++)
			fprintf(stderr, "using the source tree at %s. Move it to %s to follow the platform layout\n",
				old, src);
		return state_copy(out, size, old);
	}
#endif
	return state_copy(out, size, src);
}

/* ---- the config file ---- */

#if XSPE_FILE_SPEC_COMPLIANT
/* FROM's bytes as TO, which is there whole or not at all */
static int copy_atomic(const char *from, const char *to)
{
	char tmp[PATH_MAX], buf[8192];
	struct stat st;
	int have_st = stat(from, &st) == 0;
	int t = snprintf(tmp, sizeof tmp, "%s.tmp.%ld", to, (long)getpid());
	if (t < 0 || (size_t)t >= sizeof tmp)
		return -1;
	FILE *in = fopen(from, "rb"), *out = in ? fopen(tmp, "wb") : NULL;
	if (!out) {
		if (in)
			fclose(in);
		return -1;
	}
	size_t n;
	int ok = 1;
	while (ok && (n = fread(buf, 1, sizeof buf, in)) > 0)
		ok = fwrite(buf, 1, n, out) == n;
	ok = !ferror(in) && ok;
	fclose(in);
	ok = fclose(out) == 0 && ok;
	if (ok && have_st && chmod(tmp, st.st_mode & 0777) != 0)
		ok = 0;
	if (ok && rename(tmp, to) == 0)
		return 0;
	remove(tmp);
	return -1;
}
#endif

int state_conf(const char *prog, int create, char *out, size_t size)
{
	char dir[PATH_MAX], file[PATH_MAX], name[256];
	int n = snprintf(name, sizeof name, "%s.cfg", prog);
	if (n < 0 || (size_t)n >= sizeof name || state_app(ST_CONFIG, dir, sizeof dir) != 0
	    || state_join(file, sizeof file, dir, name) != 0)
		return -1;
	if (create && state_mkapp(ST_CONFIG) != 0)
		return -1;
#if XSPE_FILE_SPEC_COMPLIANT
	/* a copy that fails answers no file: a new one would hide the old choices for good */
	char base[PATH_MAX], old[PATH_MAX];
	struct stat st;
	if (access(file, F_OK) != 0 && state_portable_config(base, sizeof base) == 0
	    && state_join(old, sizeof old, base, "xspe/") == 0 && strlen(old) + strlen(name) < sizeof old
	    && stat(strcat(old, name), &st) == 0 && S_ISREG(st.st_mode)
	    && (state_mkapp(ST_CONFIG) != 0 || copy_atomic(old, file) != 0)) {
		fprintf(stderr, "state: %s cannot be copied to %s: %s\n", old, file, strerror(errno));
		return -1;
	}
#endif
	return state_copy(out, size, file);
}

/* ---- the build trees ---- */

/* the offset basis and the prime are the algorithm's: with others it would not be FNV-1a */
uint64_t state_hash_path(const char *s)
{
	uint64_t h = UINT64_C(0xcbf29ce484222325);
	for (; *s; s++) {
		h ^= (unsigned char)*s;
		h *= UINT64_C(0x100000001b3);
	}
	return h;
}

int state_build_root(const char *src, char *out, size_t size)
{
	char s[PATH_MAX];
	if (!src || !src[0] || state_copy(s, sizeof s, src) != 0)
		return -1;
	/* "a/" and "a" are one tree */
	for (size_t n = strlen(s); n > 1 && s[n - 1] == '/';)
		s[--n] = 0;
#if XSPE_FILE_SPEC_COMPLIANT
	char app[PATH_MAX], name[32];
	snprintf(name, sizeof name, "build/%016" PRIx64, state_hash_path(s));
	return state_app(ST_CACHE, app, sizeof app) == 0 ? state_join(out, size, app, name) : -1;
#else
	return state_join(out, size, s, "build-kit");
#endif
}

int state_out(const char *src, const char *machine, const char *mode, char *out, size_t size)
{
	char root[PATH_MAX], name[128];
	int n = snprintf(name, sizeof name, "%s.%s", machine, mode);
	if (n < 0 || (size_t)n >= sizeof name || state_build_root(src, root, sizeof root) != 0)
		return -1;
	return state_join(out, size, root, name);
}

int state_log(const char *build, char *out, size_t size)
{
	char dir[PATH_MAX];
#if XSPE_FILE_SPEC_COMPLIANT
	(void)build;
	if (state_app(ST_LOG, dir, sizeof dir) != 0 || state_mkapp(ST_LOG) != 0)
		return -1;
	return state_join(out, size, dir, "log.txt");
#else
	if (state_join(dir, sizeof dir, build, "gui") != 0)
		return -1;
	return state_mkdir(dir) == 0 ? state_join(out, size, dir, "log.txt") : -1;
#endif
}
