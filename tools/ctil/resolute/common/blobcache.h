/* blobcache.h - shared cross-platform C99 atomic on-disk blob cache.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Pure C99 Win32/POSIX persistent key-value blob store (128-bit key -> raw bytes),
 * 100% graphics-API-agnostic and guest-system-agnostic.
 *
 * File format (little-endian):
 *   [0..3]   magic       = "XSBC" (0x43425358)
 *   [4..7]   version     = 1
 *   [8..11]  payload_len = N (1..0x7FFFFFFF)
 *   [12..15] reserved    = 0
 *   [16..23] checksum    = FNV-1a 64-bit over [0..15] followed by payload[0..N-1]
 *   [24..24+N-1] payload
 *
 * Cache directory resolution (zero getenv() calls; CLAUDE.md, "No getenv"):
 *   1. Programmatic override via host_blobcache_set_dir(dir) (for tests/embedding;
 *      NULL, "", "0", "off", "false", or "none" disables).
 *   2. When setting.h (CTIL_SETTING_H) is active:
 *      - SHADER_CACHE setting (--shader-cache DIR; "0"/"off"/"false"/"none" disables).
 *      - Otherwise <FS_ROOT>/shader-cache when FS_ROOT (--fs-root DIR, or
 *        --deterministic's temporary root) is set.
 *   3. Default: <CTIL_NAME>-fs/shader-cache ("kit-fs/shader-cache").
 *
 * Each kit folder, <dir>/<kit_hex>/, is capped at BLOBCACHE_MAX_BYTES (256 MiB) and BLOBCACHE_MAX_FILES (8192) .bin
 * blobs. On kit claim, oversized older kits and LRU kits beyond BLOBCACHE_KITS are removed, and an active kit over
 * either cap trims its oldest .bin blobs by mtime down to 75% of the cap (re-checked every BLOBCACHE_TRIM_STEP puts).
 * Cache hits refresh a regular blob's mtime once per BLOBCACHE_TOUCH_AGE (3600 s) without following symlinks.
 * Directory drop/trim scans run on a background maintenance thread joined at exit (or synchronously under CTIL_ONE_THREAD).
 *
 * Atomic writes write to <dir>/<key_hi_hex>_<key_lo_hex>.<pid>.<tid>.bin.tmp
 * and atomically replace <dir>/<key_hi_hex>_<key_lo_hex>.bin.
 */
#ifndef CTIL_COMMON_BLOBCACHE_H
#define CTIL_COMMON_BLOBCACHE_H

#include <stdint.h>

#ifndef CTIL_N
#define CTIL_N(x) x
#endif

#if defined(CTIL_DOS_H) || defined(CTIL_NO_BLOBCACHE)

static inline void host_blobcache_set_dir(const char *dir)
{
	(void)dir;
}

static inline void host_blobcache_clear_override(void)
{
}

int32_t CTIL_N(host_blobcache_get)(uint64_t key_lo, uint64_t key_hi, uint8_t *dst, uint32_t cap)
{
	(void)key_lo;
	(void)key_hi;
	(void)dst;
	(void)cap;
	return 0;
}

int32_t CTIL_N(host_blobcache_put)(uint64_t key_lo, uint64_t key_hi, const uint8_t *src, uint32_t len)
{
	(void)key_lo;
	(void)key_hi;
	(void)src;
	(void)len;
	return 0;
}

int32_t CTIL_N(host_blobcache_kit_get)(uint64_t kit, uint64_t key_lo, uint64_t key_hi, uint8_t *dst, uint32_t cap)
{
	(void)kit;
	return CTIL_N(host_blobcache_get)(key_lo, key_hi, dst, cap);
}

int32_t CTIL_N(host_blobcache_kit_put)(uint64_t kit, uint64_t key_lo, uint64_t key_hi, const uint8_t *src, uint32_t len)
{
	(void)kit;
	return CTIL_N(host_blobcache_put)(key_lo, key_hi, src, len);
}

#else /* Win32 + POSIX */

#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#else
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

#define BLOBCACHE_MAGIC      0x43425358u /* "XSBC" little-endian */
#define BLOBCACHE_VERSION    1u
#define BLOBCACHE_HDR_BYTES  24u
#define BLOBCACHE_MAX_LEN    0x7FFFFFFFu
#define BLOBCACHE_PATH_CAP   1024u
#define BLOBCACHE_KITS       3u /* two kits side by side and an update of one */
#ifndef BLOBCACHE_MAX_BYTES
#define BLOBCACHE_MAX_BYTES  (256ULL * 1024ULL * 1024ULL) /* per-kit disk cap */
#endif
#ifndef BLOBCACHE_MAX_FILES
#define BLOBCACHE_MAX_FILES  8192u /* per-kit blob count cap */
#endif
#ifndef BLOBCACHE_TRIM_STEP
#define BLOBCACHE_TRIM_STEP  128u /* check active kit cap every N puts */
#endif
#ifndef BLOBCACHE_TRIM_BATCH
#define BLOBCACHE_TRIM_BATCH 128u
#endif
#ifndef BLOBCACHE_TOUCH_AGE
#define BLOBCACHE_TOUCH_AGE  3600ULL /* seconds before a cache hit refreshes mtime for LRU */
#endif
#define BLOBCACHE_FNV_BASIS  0xcbf29ce484222325ULL
#define BLOBCACHE_FNV_PRIME  0x100000001b3ULL

static int blobcache_override_set = 0;
static char blobcache_override_dir[BLOBCACHE_PATH_CAP];

static inline uint64_t blobcache_fnv1a(uint64_t h, const uint8_t *data, size_t n)
{
	size_t i;
	for (i = 0; i < n; i++)
		h = (h ^ (uint64_t)data[i]) * BLOBCACHE_FNV_PRIME;
	return h;
}

static inline void blobcache_put_u32(uint8_t *p, uint32_t v)
{
	p[0] = (uint8_t)(v & 0xFFu);
	p[1] = (uint8_t)((v >> 8) & 0xFFu);
	p[2] = (uint8_t)((v >> 16) & 0xFFu);
	p[3] = (uint8_t)((v >> 24) & 0xFFu);
}

static inline uint32_t blobcache_get_u32(const uint8_t *p)
{
	return (uint32_t)p[0]
	     | ((uint32_t)p[1] << 8)
	     | ((uint32_t)p[2] << 16)
	     | ((uint32_t)p[3] << 24);
}

static inline void blobcache_put_u64(uint8_t *p, uint64_t v)
{
	blobcache_put_u32(p, (uint32_t)(v & 0xFFFFFFFFULL));
	blobcache_put_u32(p + 4, (uint32_t)(v >> 32));
}

static inline uint64_t blobcache_get_u64(const uint8_t *p)
{
	return (uint64_t)blobcache_get_u32(p)
	     | ((uint64_t)blobcache_get_u32(p + 4) << 32);
}

static inline int blobcache_is_disabled_str(const char *s)
{
	if (!s || !s[0])
		return 1;
	if (strcmp(s, "0") == 0)
		return 1;
	if (strcmp(s, "off") == 0 || strcmp(s, "OFF") == 0 || strcmp(s, "Off") == 0)
		return 1;
	if (strcmp(s, "false") == 0 || strcmp(s, "FALSE") == 0 || strcmp(s, "False") == 0)
		return 1;
	if (strcmp(s, "none") == 0 || strcmp(s, "NONE") == 0 || strcmp(s, "None") == 0)
		return 1;
	return 0;
}

static inline void host_blobcache_set_dir(const char *dir)
{
	if (!dir) {
		blobcache_override_set = 1;
		blobcache_override_dir[0] = '\0';
		return;
	}
	blobcache_override_set = 1;
	snprintf(blobcache_override_dir, sizeof blobcache_override_dir, "%s", dir);
}

static inline void host_blobcache_clear_override(void)
{
	blobcache_override_set = 0;
	blobcache_override_dir[0] = '\0';
}

static inline int blobcache_resolve_dir(char *out, size_t cap)
{
	int n;
#ifdef CTIL_SETTING_H
	const char *cfg;
	const char *root;
#endif

	if (blobcache_override_set) {
		if (blobcache_is_disabled_str(blobcache_override_dir))
			return 0;
		n = snprintf(out, cap, "%s", blobcache_override_dir);
		return n > 0 && (size_t)n < cap;
	}

#ifdef CTIL_SETTING_H
	cfg = CTIL_N(setting)("SHADER_CACHE");
	if (cfg) {
		if (blobcache_is_disabled_str(cfg))
			return 0;
		n = snprintf(out, cap, "%s", cfg);
		return n > 0 && (size_t)n < cap;
	}
	root = CTIL_N(setting)("FS_ROOT");
	if (root && root[0]) {
		size_t rlen = strlen(root);
		int need_sep = root[rlen - 1] != '/' && root[rlen - 1] != '\\';
		n = snprintf(out, cap, "%s%sshader-cache", root, need_sep ? "/" : "");
		return n > 0 && (size_t)n < cap;
	}
#endif

#ifdef CTIL_NAME
	n = snprintf(out, cap, "%s-fs/shader-cache", CTIL_NAME);
#else
	n = snprintf(out, cap, "kit-fs/shader-cache");
#endif
	return n > 0 && (size_t)n < cap;
}

static inline uint64_t blobcache_pid_u64(void)
{
#ifdef _WIN32
	return (uint64_t)GetCurrentProcessId();
#else
	return (uint64_t)(unsigned long)getpid();
#endif
}

static inline uint64_t blobcache_tid_u64(void)
{
#ifdef _WIN32
	return (uint64_t)GetCurrentThreadId();
#else
	pthread_t self = pthread_self();
	return blobcache_fnv1a(BLOBCACHE_FNV_BASIS, (const uint8_t *)&self, sizeof self);
#endif
}

static inline int blobcache_is_dir(const char *path)
{
#ifdef _WIN32
	DWORD a = GetFileAttributesA(path);
	return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY) != 0;
#else
	struct stat st;
	return stat(path, &st) == 0 && S_ISDIR(st.st_mode);
#endif
}

static inline int blobcache_mkdir_one(const char *path)
{
#ifdef _WIN32
	if (CreateDirectoryA(path, NULL))
		return 0;
	return GetLastError() == ERROR_ALREADY_EXISTS && blobcache_is_dir(path) ? 0 : -1;
#else
	if (mkdir(path, 0755) == 0)
		return 0;
	return errno == EEXIST && blobcache_is_dir(path) ? 0 : -1;
#endif
}

static inline int blobcache_mkdirs(const char *path)
{
	char copy[BLOBCACHE_PATH_CAP];
	char *p;
	int n = snprintf(copy, sizeof copy, "%s", path);
	if (n <= 0 || (size_t)n >= sizeof copy)
		return -1;
	for (p = copy; *p; p++) {
		if (*p != '/' && *p != '\\')
			continue;
		if (p == copy)
			continue;
#ifdef _WIN32
		if (p == copy + 2 && copy[1] == ':')
			continue;
#endif
		*p = '\0';
		if (blobcache_mkdir_one(copy) != 0)
			return -1;
		*p = '/';
	}
	if (copy[0] && blobcache_mkdir_one(copy) != 0)
		return -1;
	return 0;
}

static inline int blobcache_format_path(char *out, size_t cap, const char *dir,
                                        uint64_t key_lo, uint64_t key_hi, const char *suffix)
{
	size_t dlen = strlen(dir);
	int need_sep = dlen > 0 && dir[dlen - 1] != '/' && dir[dlen - 1] != '\\';
	int n = snprintf(out, cap, "%s%s%016llx_%016llx%s",
	                 dir, need_sep ? "/" : "",
	                 (unsigned long long)key_hi, (unsigned long long)key_lo,
	                 suffix);
	return n > 0 && (size_t)n < cap;
}

/* 1 when S starts with N lower case hex digits */
static inline int blobcache_hex(const char *s, int n)
{
	int i;
	for (i = 0; i < n; i++)
		if (!((s[i] >= '0' && s[i] <= '9') || (s[i] >= 'a' && s[i] <= 'f')))
			return 0;
	return 1;
}

/* 1 when NAME is one this cache gives a file in a kit's folder: a blob, a blob being written, "used" */
static inline int blobcache_own_file(const char *name)
{
	size_t n = strlen(name);
	if (strcmp(name, "used") == 0)
		return 1;
	if (n < 37 || !blobcache_hex(name, 16) || name[16] != '_' || !blobcache_hex(name + 17, 16) || name[33] != '.')
		return 0;
	return strcmp(name + 33, ".bin") == 0 || strcmp(name + n - 8, ".bin.tmp") == 0;
}

static inline int blobcache_own_bin(const char *name)
{
	return strlen(name) == 37 && blobcache_hex(name, 16) && name[16] == '_' &&
	       blobcache_hex(name + 17, 16) && strcmp(name + 33, ".bin") == 0;
}

/* FN of each folder (DIRS 1) or each file (DIRS 0) in DIR, no link among them, with mtime and byte size */
static inline void blobcache_each(const char *dir, int dirs,
                                  void (*fn)(void *, const char *, const char *, uint64_t, uint64_t),
                                  void *arg)
{
	char path[BLOBCACHE_PATH_CAP + 260];
#ifdef _WIN32
	WIN32_FIND_DATAA e;
	HANDLE h;
	if (snprintf(path, sizeof path, "%s/*", dir) >= (int)sizeof path)
		return;
	h = FindFirstFileA(path, &e);
	if (h == INVALID_HANDLE_VALUE)
		return;
	do {
		int is_dir = (e.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
		uint64_t sz;
		if (is_dir != dirs || (e.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) || e.cFileName[0] == '.')
			continue;
		sz = dirs ? 0ULL : (((uint64_t)e.nFileSizeHigh << 32) | (uint64_t)e.nFileSizeLow);
		if (snprintf(path, sizeof path, "%s/%s", dir, e.cFileName) < (int)sizeof path)
			fn(arg, path, e.cFileName,
			   ((uint64_t)e.ftLastWriteTime.dwHighDateTime << 32) | e.ftLastWriteTime.dwLowDateTime, sz);
	} while (FindNextFileA(h, &e));
	FindClose(h);
#else
	struct dirent *e;
	struct stat st;
	DIR *d = opendir(dir);
	if (!d)
		return;
	while ((e = readdir(d)) != NULL) {
		if (e->d_name[0] == '.' || snprintf(path, sizeof path, "%s/%s", dir, e->d_name) >= (int)sizeof path)
			continue;
		if (lstat(path, &st) == 0 && (dirs ? S_ISDIR(st.st_mode) : S_ISREG(st.st_mode)))
			fn(arg, path, e->d_name, (uint64_t)st.st_mtime,
			   dirs ? 0ULL : (st.st_size > 0 ? (uint64_t)st.st_size : 0ULL));
	}
	closedir(d);
#endif
}

typedef struct {
	uint64_t when;
	uint64_t bytes;
	uint32_t files;
} blobcache_kit_info;

static inline void blobcache_scan_kit(void *arg, const char *path, const char *name, uint64_t when, uint64_t size)
{
	blobcache_kit_info *info = (blobcache_kit_info *)arg;
	(void)path;
	if (strcmp(name, "used") == 0) {
		info->when = when;
	} else if (blobcache_own_file(name)) {
		info->files++;
		info->bytes += size;
	}
}

static inline void blobcache_remove_own(void *arg, const char *path, const char *name, uint64_t when, uint64_t size)
{
	(void)when;
	(void)size;
	if (blobcache_own_file(name) && remove(path) == 0 && strcmp(name, "used") != 0)
		++*(uint32_t *)arg;
}

/* the kits' folders seen, those with a "used": count, KEEP's size, oldest other kit, and oldest oversized other kit */
typedef struct {
	const char *keep;
	uint32_t n;
	uint32_t keep_files;
	uint64_t keep_bytes;
	uint64_t when;
	uint64_t over_when;
	char oldest[BLOBCACHE_PATH_CAP + 260];
	char oversized[BLOBCACHE_PATH_CAP + 260];
} blobcache_kits;

static inline void blobcache_see_kit(void *arg, const char *path, const char *name, uint64_t when, uint64_t size)
{
	blobcache_kits *k = (blobcache_kits *)arg;
	blobcache_kit_info info = {0};
	(void)when;
	(void)size;
	if (strlen(name) != 16 || !blobcache_hex(name, 16))
		return;
	blobcache_each(path, 0, blobcache_scan_kit, &info);
	if (info.when == 0)
		return;
	k->n++;
	if (strcmp(name, k->keep) == 0) {
		k->keep_files = info.files;
		k->keep_bytes = info.bytes;
		return;
	}
	if ((info.files > BLOBCACHE_MAX_FILES || info.bytes > BLOBCACHE_MAX_BYTES) &&
	    (!k->oversized[0] || info.when < k->over_when)) {
		k->over_when = info.when;
		snprintf(k->oversized, sizeof k->oversized, "%s", path);
	}
	if (!k->oldest[0] || info.when < k->when) {
		k->when = info.when;
		snprintf(k->oldest, sizeof k->oldest, "%s", path);
	}
}

/* Remove other kits that individually exceed per-kit caps (legacy bloat) and least-recently-used kits beyond
 * BLOBCACHE_KITS, never dropping a healthy sibling kit because of another kit's size.
 * Returns 1 when KEEP itself exceeds BLOBCACHE_MAX_FILES or BLOBCACHE_MAX_BYTES. */
static inline int blobcache_drop_kits(const char *dir, const char *keep)
{
	uint32_t blobs = 0, folders = 0, turn;
	int keep_over = 0;
	for (turn = 0; turn < 64u; turn++) {
		blobcache_kits k = {0};
		const char *victim = NULL;
		k.keep = keep;
		blobcache_each(dir, 1, blobcache_see_kit, &k);
		keep_over = (k.keep_files > BLOBCACHE_MAX_FILES || k.keep_bytes > BLOBCACHE_MAX_BYTES);
		if (k.oversized[0])
			victim = k.oversized;
		else if (k.n > BLOBCACHE_KITS && k.oldest[0])
			victim = k.oldest;
		if (!victim)
			break;
		blobcache_each(victim, 0, blobcache_remove_own, &blobs);
		/* a folder with a file that is not this cache's stays, and without its "used" it is no kit's any more */
#ifdef _WIN32
		folders += RemoveDirectoryA(victim) != 0;
#else
		folders += rmdir(victim) == 0;
#endif
	}
	if (folders || blobs)
		fprintf(stderr, "%s: shader cache: %u files of %u older kits removed from %s\n",
#ifdef CTIL_NAME
			CTIL_NAME,
#else
			"kit",
#endif
			(unsigned)blobs, (unsigned)folders, dir);
	return keep_over;
}

typedef struct {
	uint64_t when;
	uint64_t size;
	char name[40];
} blobcache_victim;

typedef struct {
	uint32_t total_files;
	uint64_t total_bytes;
	blobcache_victim *items;
	size_t count;
	size_t cap;
	int heap_failed;
	blobcache_victim fallback[BLOBCACHE_TRIM_BATCH];
} blobcache_trim_state;

static int blobcache_victim_cmp(const void *pa, const void *pb)
{
	const blobcache_victim *a = (const blobcache_victim *)pa;
	const blobcache_victim *b = (const blobcache_victim *)pb;
	if (a->when < b->when)
		return -1;
	if (a->when > b->when)
		return 1;
	return strcmp(a->name, b->name);
}

static inline void blobcache_collect_victims(void *arg, const char *path, const char *name, uint64_t when, uint64_t size)
{
	blobcache_trim_state *st = (blobcache_trim_state *)arg;
	blobcache_victim v;
	blobcache_victim *arr;
	size_t i, worst;
	(void)path;
	if (!blobcache_own_bin(name))
		return;
	st->total_files++;
	st->total_bytes += size;
	v.when = when;
	v.size = size;
	snprintf(v.name, sizeof v.name, "%s", name);

	if (!st->heap_failed) {
		if (!st->items && st->count < BLOBCACHE_TRIM_BATCH) {
			st->fallback[st->count++] = v;
			return;
		}
		if (!st->items) {
			size_t ncap = (size_t)BLOBCACHE_TRIM_BATCH * 2u;
			blobcache_victim *mem = (blobcache_victim *)malloc(ncap * sizeof(blobcache_victim));
			if (mem) {
				memcpy(mem, st->fallback, st->count * sizeof(blobcache_victim));
				st->items = mem;
				st->cap = ncap;
				st->items[st->count++] = v;
				return;
			}
			st->heap_failed = 1;
		} else if (st->count < st->cap) {
			st->items[st->count++] = v;
			return;
		} else {
			size_t max_cap = ((size_t)-1) / sizeof(blobcache_victim);
			if (st->cap <= max_cap / 2u) {
				size_t ncap = st->cap * 2u;
				blobcache_victim *mem = (blobcache_victim *)realloc(st->items, ncap * sizeof(blobcache_victim));
				if (mem) {
					st->items = mem;
					st->cap = ncap;
					st->items[st->count++] = v;
					return;
				}
			}
			st->heap_failed = 1;
		}
	}

	/* OOM fallback: keep oldest st->count entries in current buffer */
	arr = st->items ? st->items : st->fallback;
	worst = 0;
	for (i = 1; i < st->count; i++) {
		if (blobcache_victim_cmp(&arr[worst], &arr[i]) < 0)
			worst = i;
	}
	if (st->count > 0 && blobcache_victim_cmp(&v, &arr[worst]) < 0)
		arr[worst] = v;
}

/* Trim oldest .bin blobs inside DIR down to 75% of BLOBCACHE_MAX_FILES / BLOBCACHE_MAX_BYTES when over cap. */
static inline void blobcache_trim_dir(const char *dir)
{
	uint32_t want_files = (BLOBCACHE_MAX_FILES * 3u) / 4u;
	uint64_t want_bytes = (BLOBCACHE_MAX_BYTES * 3ULL) / 4ULL;
	uint32_t removed = 0, round;
	char path[BLOBCACHE_PATH_CAP + 64];

	for (round = 0; round < 64u; round++) {
		blobcache_trim_state st;
		blobcache_victim *arr;
		size_t i;
		uint32_t round_removed = 0;
		memset(&st, 0, sizeof st);
		blobcache_each(dir, 0, blobcache_collect_victims, &st);
		if (round == 0 && st.total_files <= BLOBCACHE_MAX_FILES && st.total_bytes <= BLOBCACHE_MAX_BYTES) {
			free(st.items);
			break;
		}
		if (st.total_files <= want_files && st.total_bytes <= want_bytes) {
			free(st.items);
			break;
		}
		arr = st.items ? st.items : st.fallback;
		if (st.count == 0) {
			free(st.items);
			break;
		}
		qsort(arr, st.count, sizeof(blobcache_victim), blobcache_victim_cmp);
		for (i = 0; i < st.count; i++) {
			int sn;
			if (st.total_files <= want_files && st.total_bytes <= want_bytes)
				break;
			sn = snprintf(path, sizeof path, "%s/%s", dir, arr[i].name);
			if (sn > 0 && (size_t)sn < sizeof path && remove(path) == 0) {
				st.total_files--;
				st.total_bytes = st.total_bytes >= arr[i].size ? st.total_bytes - arr[i].size : 0;
				removed++;
				round_removed++;
			}
		}
		free(st.items);
		if (!st.heap_failed || round_removed == 0 ||
		    (st.total_files <= want_files && st.total_bytes <= want_bytes))
			break;
	}
	if (removed)
		fprintf(stderr, "%s: shader cache: %u old files trimmed from %s\n",
#ifdef CTIL_NAME
			CTIL_NAME,
#else
			"kit",
#endif
			(unsigned)removed, dir);
}

typedef struct {
	char root[BLOBCACHE_PATH_CAP];
	char dir[BLOBCACHE_PATH_CAP];
	char name[17];
	int do_drop;
	int do_trim;
} blobcache_maint_job;

static inline void blobcache_maint_run(const blobcache_maint_job *job)
{
	int keep_over = 0;
	if (job->do_drop)
		keep_over = blobcache_drop_kits(job->root, job->name);
	if (job->do_trim || (job->do_drop && keep_over))
		blobcache_trim_dir(job->dir);
}

#ifndef CTIL_ONE_THREAD
typedef struct {
#ifdef _WIN32
	SRWLOCK lock;
	HANDLE thr;
#else
	pthread_mutex_t lock;
	pthread_t thr;
#endif
	int running;
	int has_thr;
	int exiting;
	int pending_trim;
	char pending_dir[BLOBCACHE_PATH_CAP];
	blobcache_maint_job job;
} blobcache_maint_ctrl;

static blobcache_maint_ctrl blobcache_maint = {
#ifdef _WIN32
	.lock = SRWLOCK_INIT
#else
	.lock = PTHREAD_MUTEX_INITIALIZER
#endif
};

static inline void blobcache_maint_lock(void)
{
#ifdef _WIN32
	AcquireSRWLockExclusive(&blobcache_maint.lock);
#else
	pthread_mutex_lock(&blobcache_maint.lock);
#endif
}

static inline void blobcache_maint_unlock(void)
{
#ifdef _WIN32
	ReleaseSRWLockExclusive(&blobcache_maint.lock);
#else
	pthread_mutex_unlock(&blobcache_maint.lock);
#endif
}

static inline uint32_t blobcache_inc_puts(void)
{
	static uint32_t puts_count = 0;
	uint32_t v;
	blobcache_maint_lock();
	v = ++puts_count;
	blobcache_maint_unlock();
	return v;
}

static inline int blobcache_claim_kit(uint64_t kit)
{
	static uint64_t begun = 0;
	int claimed = 0;
	blobcache_maint_lock();
	if (begun != kit) {
		begun = kit;
		claimed = 1;
	}
	blobcache_maint_unlock();
	return claimed;
}

static inline void blobcache_maint_worker_body(void)
{
	blobcache_maint_job job;

	blobcache_maint_lock();
	job = blobcache_maint.job;
	blobcache_maint_unlock();

	for (;;) {
		blobcache_maint_run(&job);
		blobcache_maint_lock();
		if (!blobcache_maint.pending_trim) {
			blobcache_maint.running = 0;
			blobcache_maint_unlock();
			break;
		}
		memset(&job, 0, sizeof job);
		snprintf(job.dir, sizeof job.dir, "%s", blobcache_maint.pending_dir);
		job.do_trim = 1;
		blobcache_maint.pending_trim = 0;
		blobcache_maint.pending_dir[0] = '\0';
		blobcache_maint_unlock();
	}
}

#ifdef _WIN32
static DWORD WINAPI blobcache_maint_worker(LPVOID arg)
{
	(void)arg;
	blobcache_maint_worker_body();
	return 0;
}
#else
static void *blobcache_maint_worker(void *arg)
{
	(void)arg;
	blobcache_maint_worker_body();
	return NULL;
}
#endif

static void blobcache_maint_wait(void)
{
#ifdef _WIN32
	HANDLE thr;
#else
	pthread_t thr;
#endif
	int join = 0;
	memset(&thr, 0, sizeof thr);
	blobcache_maint_lock();
	blobcache_maint.exiting = 1;
	if (blobcache_maint.has_thr) {
		thr = blobcache_maint.thr;
		blobcache_maint.has_thr = 0;
		join = 1;
	}
	blobcache_maint_unlock();
	if (join) {
#ifdef _WIN32
		WaitForSingleObject(thr, INFINITE);
		CloseHandle(thr);
#else
		pthread_join(thr, NULL);
#endif
	}
}

#if defined(_WIN32) && (!defined(CTIL_WIN32_9X) || defined(InitOnceExecuteOnce))
static BOOL CALLBACK blobcache_atexit_cb(PINIT_ONCE once, PVOID param, PVOID *ctx)
{
	(void)once;
	(void)param;
	(void)ctx;
	(void)atexit(blobcache_maint_wait);
	return TRUE;
}
#elif !defined(_WIN32)
static void blobcache_atexit_once_fn(void)
{
	(void)atexit(blobcache_maint_wait);
}
#endif

static inline void blobcache_maint_register_atexit(void)
{
#ifdef _WIN32
#if !defined(CTIL_WIN32_9X) || defined(InitOnceExecuteOnce)
	static INIT_ONCE once = INIT_ONCE_STATIC_INIT;
	InitOnceExecuteOnce(&once, blobcache_atexit_cb, NULL, NULL);
#else
	static volatile LONG once = 0;
	if (InterlockedCompareExchange(&once, 1, 0) == 0) {
		(void)atexit(blobcache_maint_wait);
		InterlockedExchange(&once, 2);
	} else {
		while (InterlockedCompareExchange(&once, 2, 2) != 2)
			Sleep(1);
	}
#endif
#else
	static pthread_once_t once = PTHREAD_ONCE_INIT;
	pthread_once(&once, blobcache_atexit_once_fn);
#endif
}

/* Dispatch directory drop/trim off the caller thread (so sched_lock is never held across cold-disk scans);
 * joined cleanly at process exit via atexit(blobcache_maint_wait). */
static inline void blobcache_maint_start(const char *root, const char *dir, const char *name, int do_drop, int do_trim)
{
	blobcache_maint_job fallback;
	int run_sync = 0;

	blobcache_maint_register_atexit();
	blobcache_maint_lock();
	for (;;) {
		if (blobcache_maint.exiting) {
			blobcache_maint_unlock();
			return;
		}
		if (blobcache_maint.running) {
			if (do_trim && dir && dir[0]) {
				blobcache_maint.pending_trim = 1;
				snprintf(blobcache_maint.pending_dir, sizeof blobcache_maint.pending_dir, "%s", dir);
			}
			blobcache_maint_unlock();
			return;
		}
		if (!blobcache_maint.has_thr)
			break;
		{
#ifdef _WIN32
			HANDLE old_thr = blobcache_maint.thr;
#else
			pthread_t old_thr = blobcache_maint.thr;
#endif
			blobcache_maint.has_thr = 0;
			blobcache_maint_unlock();
#ifdef _WIN32
			WaitForSingleObject(old_thr, INFINITE);
			CloseHandle(old_thr);
#else
			pthread_join(old_thr, NULL);
#endif
			blobcache_maint_lock();
		}
	}
	snprintf(blobcache_maint.job.root, sizeof blobcache_maint.job.root, "%s", root ? root : "");
	snprintf(blobcache_maint.job.dir, sizeof blobcache_maint.job.dir, "%s", dir ? dir : "");
	snprintf(blobcache_maint.job.name, sizeof blobcache_maint.job.name, "%s", name ? name : "");
	blobcache_maint.job.do_drop = do_drop;
	blobcache_maint.job.do_trim = do_trim;
	blobcache_maint.running = 1;
	blobcache_maint.has_thr = 1;
#ifdef _WIN32
	blobcache_maint.thr = CreateThread(NULL, 0, blobcache_maint_worker, NULL, 0, NULL);
	if (!blobcache_maint.thr) {
		blobcache_maint.running = 0;
		blobcache_maint.has_thr = 0;
		fallback = blobcache_maint.job;
		run_sync = 1;
	}
#else
	if (pthread_create(&blobcache_maint.thr, NULL, blobcache_maint_worker, NULL) != 0) {
		blobcache_maint.running = 0;
		blobcache_maint.has_thr = 0;
		fallback = blobcache_maint.job;
		run_sync = 1;
	}
#endif
	blobcache_maint_unlock();
	if (run_sync)
		blobcache_maint_run(&fallback);
}
#else
static inline uint32_t blobcache_inc_puts(void)
{
	static uint32_t puts_count = 0;
	return ++puts_count;
}

static inline int blobcache_claim_kit(uint64_t kit)
{
	static uint64_t begun = 0;
	if (begun == kit)
		return 0;
	begun = kit;
	return 1;
}

static inline void blobcache_maint_start(const char *root, const char *dir, const char *name, int do_drop, int do_trim)
{
	blobcache_maint_job job;
	snprintf(job.root, sizeof job.root, "%s", root ? root : "");
	snprintf(job.dir, sizeof job.dir, "%s", dir ? dir : "");
	snprintf(job.name, sizeof job.name, "%s", name ? name : "");
	job.do_drop = do_drop;
	job.do_trim = do_trim;
	blobcache_maint_run(&job);
}
#endif

static inline void blobcache_touch_if_old(const char *path)
{
#ifdef _WIN32
	WIN32_FILE_ATTRIBUTE_DATA fad;
	FILETIME nowft;
	uint64_t now100ns, mt100ns;
	HANDLE hf;
	if (!GetFileAttributesExA(path, GetFileExInfoStandard, &fad))
		return;
	if ((fad.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) != 0)
		return;
	GetSystemTimeAsFileTime(&nowft);
	now100ns = ((uint64_t)nowft.dwHighDateTime << 32) | nowft.dwLowDateTime;
	mt100ns = ((uint64_t)fad.ftLastWriteTime.dwHighDateTime << 32) | fad.ftLastWriteTime.dwLowDateTime;
	if (now100ns < mt100ns || (now100ns - mt100ns) < (uint64_t)BLOBCACHE_TOUCH_AGE * 10000000ULL)
		return;
	hf = CreateFileA(path, FILE_WRITE_ATTRIBUTES, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
	                 NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
	if (hf != INVALID_HANDLE_VALUE) {
		SetFileTime(hf, NULL, NULL, &nowft);
		CloseHandle(hf);
	}
#else
	struct stat st;
	time_t now = time(NULL);
	if (now <= 0 || lstat(path, &st) != 0 || !S_ISREG(st.st_mode))
		return;
	if (st.st_mtime < 0 || (now > st.st_mtime && (uint64_t)(now - st.st_mtime) >= (uint64_t)BLOBCACHE_TOUCH_AGE))
		(void)utimensat(AT_FDCWD, path, NULL, AT_SYMLINK_NOFOLLOW);
#endif
}

/* DIR, the cache's folder, made KIT's in it (0: as it is). The first use of a kit's folder in this process writes
 * its "used" and dispatches kit count / per-kit disk cap maintenance off-thread; MAKE: create folder if absent */
static inline int blobcache_kit_dir(char *dir, size_t cap, uint64_t kit, int make)
{
	char root[BLOBCACHE_PATH_CAP], path[BLOBCACHE_PATH_CAP], name[17];
	size_t n = strlen(dir);
	int made;
	FILE *f;

	if (kit == 0)
		return !make || blobcache_mkdirs(dir) == 0;
	snprintf(root, sizeof root, "%s", dir);
	snprintf(name, sizeof name, "%016llx", (unsigned long long)kit);
	if (snprintf(dir + n, cap - n, "%s%s", n && dir[n - 1] != '/' && dir[n - 1] != '\\' ? "/" : "", name) >= (int)(cap - n))
		return 0;
	made = !blobcache_is_dir(dir);
	if (made && (!make || blobcache_mkdirs(dir) != 0))
		return 0;
	if (!made && !blobcache_claim_kit(kit))
		return 1;
	if (made)
		(void)blobcache_claim_kit(kit);
	if (snprintf(path, sizeof path, "%s/used", dir) < (int)sizeof path && (f = fopen(path, "wb")) != NULL) {
		fputc('\n', f);
		fclose(f);
	}
	blobcache_maint_start(root, dir, name, 1, 0);
	return 1;
}

int32_t CTIL_N(host_blobcache_kit_get)(uint64_t kit, uint64_t key_lo, uint64_t key_hi, uint8_t *dst, uint32_t cap)
{
	char dir[BLOBCACHE_PATH_CAP];
	char path[BLOBCACHE_PATH_CAP];
	uint8_t hdr[BLOBCACHE_HDR_BYTES];
	FILE *f;
	uint32_t magic, version, plen, reserved;
	uint64_t want_crc, got_crc;
	long sz;

	if (!dst || cap == 0)
		return 0;
	if (!blobcache_resolve_dir(dir, sizeof dir) || !blobcache_kit_dir(dir, sizeof dir, kit, 0))
		return 0;
	if (!blobcache_format_path(path, sizeof path, dir, key_lo, key_hi, ".bin"))
		return 0;

	f = fopen(path, "rb");
	if (!f)
		return 0;
	if (fseek(f, 0, SEEK_END) != 0 || (sz = ftell(f)) < (long)BLOBCACHE_HDR_BYTES ||
	    fseek(f, 0, SEEK_SET) != 0) {
		fclose(f);
		return 0;
	}
	if (fread(hdr, 1, BLOBCACHE_HDR_BYTES, f) != BLOBCACHE_HDR_BYTES) {
		fclose(f);
		return 0;
	}

	magic    = blobcache_get_u32(hdr + 0);
	version  = blobcache_get_u32(hdr + 4);
	plen     = blobcache_get_u32(hdr + 8);
	reserved = blobcache_get_u32(hdr + 12);
	want_crc = blobcache_get_u64(hdr + 16);

	if (magic != BLOBCACHE_MAGIC || version != BLOBCACHE_VERSION || reserved != 0 ||
	    plen == 0 || plen > BLOBCACHE_MAX_LEN || plen > cap ||
	    (uint64_t)sz != (uint64_t)BLOBCACHE_HDR_BYTES + (uint64_t)plen) {
		fclose(f);
		return 0;
	}

	if (fread(dst, 1, (size_t)plen, f) != (size_t)plen) {
		fclose(f);
		return 0;
	}
	fclose(f);

	got_crc = blobcache_fnv1a(BLOBCACHE_FNV_BASIS, hdr, 16);
	got_crc = blobcache_fnv1a(got_crc, dst, (size_t)plen);
	if (got_crc != want_crc)
		return 0;

	blobcache_touch_if_old(path);
	return (int32_t)plen;
}

int32_t CTIL_N(host_blobcache_kit_put)(uint64_t kit, uint64_t key_lo, uint64_t key_hi, const uint8_t *src, uint32_t len)
{
	char dir[BLOBCACHE_PATH_CAP];
	char path[BLOBCACHE_PATH_CAP];
	char tmp[BLOBCACHE_PATH_CAP];
	char tmp_suffix[64];
	uint8_t hdr[BLOBCACHE_HDR_BYTES];
	uint64_t crc;
	FILE *f;
	int sn;

	if (!src || len == 0 || len > BLOBCACHE_MAX_LEN)
		return 0;
	if (!blobcache_resolve_dir(dir, sizeof dir) || !blobcache_kit_dir(dir, sizeof dir, kit, 1))
		return 0;
	if (!blobcache_format_path(path, sizeof path, dir, key_lo, key_hi, ".bin"))
		return 0;
	sn = snprintf(tmp_suffix, sizeof tmp_suffix, ".%llu.%016llx.bin.tmp",
	              (unsigned long long)blobcache_pid_u64(),
	              (unsigned long long)blobcache_tid_u64());
	if (sn <= 0 || (size_t)sn >= sizeof tmp_suffix)
		return 0;
	if (!blobcache_format_path(tmp, sizeof tmp, dir, key_lo, key_hi, tmp_suffix))
		return 0;

	blobcache_put_u32(hdr + 0, BLOBCACHE_MAGIC);
	blobcache_put_u32(hdr + 4, BLOBCACHE_VERSION);
	blobcache_put_u32(hdr + 8, len);
	blobcache_put_u32(hdr + 12, 0u);
	crc = blobcache_fnv1a(BLOBCACHE_FNV_BASIS, hdr, 16);
	crc = blobcache_fnv1a(crc, src, (size_t)len);
	blobcache_put_u64(hdr + 16, crc);

	f = fopen(tmp, "wb");
	if (!f)
		return 0;
	{
		int ok = (fwrite(hdr, 1, BLOBCACHE_HDR_BYTES, f) == BLOBCACHE_HDR_BYTES &&
		          fwrite(src, 1, (size_t)len, f) == (size_t)len &&
		          fflush(f) == 0);
		if (fclose(f) != 0)
			ok = 0;
		if (!ok) {
			remove(tmp);
			return 0;
		}
	}

#ifdef _WIN32
	if (!MoveFileExA(tmp, path, MOVEFILE_REPLACE_EXISTING)) {
		DeleteFileA(tmp);
		return 0;
	}
#else
	if (rename(tmp, path) != 0) {
		unlink(tmp);
		return 0;
	}
#endif
	if (kit != 0 && (blobcache_inc_puts() % BLOBCACHE_TRIM_STEP) == 0)
		blobcache_maint_start(NULL, dir, NULL, 0, 1);
	return 1;
}

int32_t CTIL_N(host_blobcache_get)(uint64_t key_lo, uint64_t key_hi, uint8_t *dst, uint32_t cap)
{
	return CTIL_N(host_blobcache_kit_get)(0, key_lo, key_hi, dst, cap);
}

int32_t CTIL_N(host_blobcache_put)(uint64_t key_lo, uint64_t key_hi, const uint8_t *src, uint32_t len)
{
	return CTIL_N(host_blobcache_kit_put)(0, key_lo, key_hi, src, len);
}

#endif /* CTIL_DOS_H || CTIL_NO_BLOBCACHE */

#endif /* CTIL_COMMON_BLOBCACHE_H */
