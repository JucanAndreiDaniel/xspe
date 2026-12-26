#!/usr/bin/env python3
"""Unit test for tools/ctil/resolute/common/blobcache.h:
- Compiles standalone C99 test harness with -std=c99 -O2 -Wall -Wextra -Werror
- Verifies put -> get hit, overwrite, cap check, payload/header corruption rejection,
  truncation rejection, and disabled modes (host_blobcache_set_dir + setting.h SHADER_CACHE)
- Verifies setting.h resolution order: host_blobcache_set_dir > SHADER_CACHE > FS_ROOT/shader-cache > default
- Verifies concurrent multi-thread and multi-process puts/gets on the same key with unique
  .<pid>.<tid>.bin.tmp temp files and zero leftover .tmp files
- Verifies CTIL_NO_BLOBCACHE freestanding stub path compiles cleanly
- Syntax-checks win32.c on Windows with clang -std=c99 -Wall -Wextra -Werror
"""
# SPDX-License-Identifier: GPL-3.0-or-later

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
COMMON_DIR = os.path.join(ROOT, "tools", "ctil", "resolute", "common")
WIN32_C = os.path.join(ROOT, "tools", "ctil", "resolute", "win32", "win32.c")

HARNESS_C = r"""
#define _DEFAULT_SOURCE 1 /* lstat, as unix.c */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef TEST_WITH_SETTING
#include "setting.h"

static const char *mock_shader_cache = NULL;
static const char *mock_fs_root = NULL;

const char *CTIL_N(setting)(const char *name)
{
	if (strcmp(name, "SHADER_CACHE") == 0)
		return mock_shader_cache && mock_shader_cache[0] ? mock_shader_cache : NULL;
	if (strcmp(name, "FS_ROOT") == 0)
		return mock_fs_root && mock_fs_root[0] ? mock_fs_root : NULL;
	return NULL;
}
#endif

#include "blobcache.h"

#define bc_put CTIL_N(host_blobcache_put)
#define bc_get CTIL_N(host_blobcache_get)

#ifndef CTIL_ONE_THREAD
#ifdef _WIN32
typedef HANDLE thread_t;
#else
#include <pthread.h>
typedef pthread_t thread_t;
#endif
#endif

static int file_exists(const char *path)
{
	FILE *f = fopen(path, "rb");
	if (!f)
		return 0;
	fclose(f);
	return 1;
}

static void flip_byte_in_file(const char *path, long offset)
{
	FILE *f = fopen(path, "r+b");
	int c;
	assert(f != NULL);
	assert(fseek(f, offset, SEEK_SET) == 0);
	c = fgetc(f);
	assert(c != EOF);
	assert(fseek(f, offset, SEEK_SET) == 0);
	assert(fputc((c ^ 0x5A) & 0xFF, f) != EOF);
	assert(fclose(f) == 0);
}

static void truncate_file(const char *path, size_t new_len)
{
	uint8_t buf[512];
	FILE *f = fopen(path, "rb");
	size_t got;
	assert(f != NULL);
	assert(new_len <= sizeof buf);
	got = fread(buf, 1, new_len, f);
	assert(got == new_len);
	assert(fclose(f) == 0);
	f = fopen(path, "wb");
	assert(f != NULL);
	assert(fwrite(buf, 1, new_len, f) == new_len);
	assert(fclose(f) == 0);
}

static void fill_patterned(uint8_t *buf, size_t n, uint8_t tag)
{
	size_t i;
	for (i = 0; i < n; i++)
		buf[i] = (uint8_t)((tag * 41u + i * 13u + 7u) & 0xFFu);
}

static int verify_patterned(const uint8_t *buf, size_t n)
{
	uint8_t expect[128];
	uint8_t tag;
	if (n == 0 || n > sizeof expect)
		return 0;
	/* Recover tag from byte 0: (tag * 41 + 7) & 0xFF == buf[0] -> 41^-1 mod 256 == 25 */
	tag = (uint8_t)(((unsigned)(buf[0] - 7u) * 25u) & 0xFFu);
	fill_patterned(expect, n, tag);
	return memcmp(buf, expect, n) == 0;
}

struct worker_arg {
	uint64_t klo;
	uint64_t khi;
	uint8_t tag;
	int iters;
};

#ifdef _WIN32
static DWORD WINAPI thread_worker(LPVOID arg)
#else
static void *thread_worker(void *arg)
#endif
{
	struct worker_arg *wa = (struct worker_arg *)arg;
	uint8_t buf[64];
	uint8_t out[128];
	int i;
	fill_patterned(buf, sizeof buf, wa->tag);
	for (i = 0; i < wa->iters; i++) {
		int32_t rc = bc_put(wa->klo, wa->khi, buf, (uint32_t)sizeof buf);
		assert(rc == 1);
		rc = bc_get(wa->klo, wa->khi, out, (uint32_t)sizeof out);
		if (rc > 0) {
			assert(rc == (int32_t)sizeof buf);
			assert(verify_patterned(out, (size_t)rc));
		}
	}
#ifdef _WIN32
	return 0;
#else
	return NULL;
#endif
}

#ifndef CTIL_ONE_THREAD
struct kit_worker_arg {
	uint64_t kit;
	uint64_t khi;
	uint8_t tag;
	int iters;
};

#ifdef _WIN32
static DWORD WINAPI kit_stress_worker(LPVOID arg)
#else
static void *kit_stress_worker(void *arg)
#endif
{
	struct kit_worker_arg *wa = (struct kit_worker_arg *)arg;
	uint8_t buf[64];
	uint8_t out[128];
	int i;
	fill_patterned(buf, sizeof buf, wa->tag);
	for (i = 0; i < wa->iters; i++) {
		uint64_t klo = ((uint64_t)wa->tag << 16) | (uint64_t)(i + 1);
		int32_t rc = CTIL_N(host_blobcache_kit_put)(wa->kit, klo, wa->khi, buf, (uint32_t)sizeof buf);
		assert(rc == 1);
		rc = CTIL_N(host_blobcache_kit_get)(wa->kit, klo, wa->khi, out, (uint32_t)sizeof out);
		if (rc > 0) {
			assert(rc == (int32_t)sizeof buf);
			assert(verify_patterned(out, (size_t)rc));
		}
	}
#ifdef _WIN32
	return 0;
#else
	return NULL;
#endif
}

static void run_thread_stress(const char *dir)
{
	enum { NTHREADS = 8, NITERS = 40 };
	thread_t threads[NTHREADS];
	struct worker_arg args[NTHREADS];
	uint8_t out[128];
	uint64_t klo = 0x1122334455667788ULL;
	uint64_t khi = 0x99AABBCCDDEEFF00ULL;
	int t;
	int32_t rc;

	host_blobcache_set_dir(dir);
	for (t = 0; t < NTHREADS; t++) {
		args[t].klo = klo;
		args[t].khi = khi;
		args[t].tag = (uint8_t)(t + 1);
		args[t].iters = NITERS;
#ifdef _WIN32
		threads[t] = CreateThread(NULL, 0, thread_worker, &args[t], 0, NULL);
		assert(threads[t] != NULL);
#else
		assert(pthread_create(&threads[t], NULL, thread_worker, &args[t]) == 0);
#endif
	}
	for (t = 0; t < NTHREADS; t++) {
#ifdef _WIN32
		assert(WaitForSingleObject(threads[t], INFINITE) == WAIT_OBJECT_0);
		CloseHandle(threads[t]);
#else
		assert(pthread_join(threads[t], NULL) == 0);
#endif
	}
	rc = bc_get(klo, khi, out, (uint32_t)sizeof out);
	assert(rc == 64);
	assert(verify_patterned(out, (size_t)rc));
}
#endif

int main(int argc, char **argv)
{
	const char *mode;
	const char *dir;
	uint8_t payload[64];
	uint8_t payload2[48];
	uint8_t out[128];
	char bin_path[2048];
	uint64_t klo = 0x0123456789ABCDEFULL;
	uint64_t khi = 0xFEDCBA9876543210ULL;
	int32_t rc;
	size_t i;

	assert(argc >= 3);
	mode = argv[1];
	dir = argv[2];

	for (i = 0; i < sizeof payload; i++)
		payload[i] = (uint8_t)((i * 37u + 11u) & 0xFFu);
	for (i = 0; i < sizeof payload2; i++)
		payload2[i] = (uint8_t)((i * 19u + 73u) & 0xFFu);

	if (strcmp(mode, "disabled_override") == 0) {
		host_blobcache_set_dir(dir);
		assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 0);
		assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
		printf("ok disabled_override %s\n", dir);
		return 0;
	}

	if (strcmp(mode, "proc_worker") == 0) {
		struct worker_arg wa;
		assert(argc >= 4);
		host_blobcache_set_dir(dir);
		wa.klo = 0xCAFEBABE12345678ULL;
		wa.khi = 0xDEADBEEF87654321ULL;
		wa.tag = (uint8_t)(atoi(argv[3]) + 1);
		wa.iters = 50;
		thread_worker(&wa);
		printf("ok proc_worker %d\n", (int)wa.tag);
		return 0;
	}

	if (strcmp(mode, "proc_verify") == 0) {
		host_blobcache_set_dir(dir);
		rc = bc_get(0xCAFEBABE12345678ULL, 0xDEADBEEF87654321ULL, out, (uint32_t)sizeof out);
		assert(rc == 64);
		assert(verify_patterned(out, (size_t)rc));
		printf("ok proc_verify\n");
		return 0;
	}

	/* kit_open DIR KIT [KEY_LO]: open KIT with a read (optionally touching KEY_LO) without putting a new blob */
	if (strcmp(mode, "kit_open") == 0) {
		uint64_t kit = strtoull(argv[3], NULL, 16);
		uint64_t k = argc > 4 ? strtoull(argv[4], NULL, 16) : 0ULL;
		int32_t got;
		host_blobcache_set_dir(argv[2]);
		got = CTIL_N(host_blobcache_kit_get)(kit, k, khi, out, (uint32_t)sizeof out);
		printf("opened %d\n", (int)got);
		return 0;
	}

	/* kit_fill DIR KIT COUNT: write COUNT distinct blobs (keys 0..COUNT-1) into KIT */
	if (strcmp(mode, "kit_fill") == 0) {
		uint64_t kit = strtoull(argv[3], NULL, 16);
		uint32_t count = (uint32_t)atoi(argv[4]);
		uint32_t k;
		host_blobcache_set_dir(argv[2]);
		for (k = 0; k < count; k++) {
			assert(CTIL_N(host_blobcache_kit_put)(kit, (uint64_t)k + 1u, khi, payload, (uint32_t)sizeof payload) == 1);
		}
		printf("filled %u\n", (unsigned)count);
		return 0;
	}

#ifndef CTIL_ONE_THREAD
	/* kit_stress DIR KIT: concurrent kit != 0 puts/gets exercising trim + pending_trim drain */
	if (strcmp(mode, "kit_stress") == 0) {
		enum { NTHREADS = 8, NITERS = 16 };
		uint64_t kit = strtoull(argv[3], NULL, 16);
		thread_t threads[NTHREADS];
		struct kit_worker_arg args[NTHREADS];
		int t;
		host_blobcache_set_dir(dir);
		for (t = 0; t < NTHREADS; t++) {
			args[t].kit = kit;
			args[t].khi = khi;
			args[t].tag = (uint8_t)(t + 1);
			args[t].iters = NITERS;
#ifdef _WIN32
			threads[t] = CreateThread(NULL, 0, kit_stress_worker, &args[t], 0, NULL);
			assert(threads[t] != NULL);
#else
			assert(pthread_create(&threads[t], NULL, kit_stress_worker, &args[t]) == 0);
#endif
		}
		for (t = 0; t < NTHREADS; t++) {
#ifdef _WIN32
			assert(WaitForSingleObject(threads[t], INFINITE) == WAIT_OBJECT_0);
			CloseHandle(threads[t]);
#else
			assert(pthread_join(threads[t], NULL) == 0);
#endif
		}
		printf("ok kit_stress\n");
		return 0;
	}
#endif

	/* kit DIR KIT: what a kit does with one shader, found or made */
	if (strcmp(mode, "kit") == 0) {
		uint64_t kit = strtoull(argv[3], NULL, 16);
		int32_t got;
		host_blobcache_set_dir(argv[2]);
		got = CTIL_N(host_blobcache_kit_get)(kit, klo, khi, out, (uint32_t)sizeof out);
		if (got == 0)
			assert(CTIL_N(host_blobcache_kit_put)(kit, klo, khi, payload, (uint32_t)sizeof payload) == 1);
		assert(CTIL_N(host_blobcache_kit_get)(kit, klo, khi, out, (uint32_t)sizeof out) == (int32_t)sizeof payload);
		assert(CTIL_N(host_blobcache_kit_get)(kit ^ 1, klo, khi, out, (uint32_t)sizeof out) == 0);
		printf("%s\n", got ? "found" : "made");
		/* ... stay: and then runs on until a line comes, and does the same with its shader again */
		if (argc > 4) {
			char line[8];
			fflush(stdout);
			assert(fgets(line, sizeof line, stdin) != NULL);
			got = CTIL_N(host_blobcache_kit_get)(kit, klo, khi, out, (uint32_t)sizeof out);
			assert(CTIL_N(host_blobcache_kit_put)(kit, klo, khi, payload, (uint32_t)sizeof payload) == 1);
			assert(CTIL_N(host_blobcache_kit_get)(kit, klo, khi, out, (uint32_t)sizeof out) == (int32_t)sizeof payload);
			printf("%s, kept again\n", got ? "still there" : "gone");
		}
		return 0;
	}

#ifdef TEST_WITH_SETTING
	if (strcmp(mode, "settings") == 0) {
		char fs_dir[1024];
		char sc_dir[1024];
		char resolved[1024];
		const char *disabled_vals[] = {"0", "off", "OFF", "Off", "false", "FALSE", "False", "none", "NONE", "None"};
		size_t d;

		assert(argc >= 4);
		snprintf(fs_dir, sizeof fs_dir, "%s", argv[2]);
		snprintf(sc_dir, sizeof sc_dir, "%s", argv[3]);

		/* Default resolution without override or settings -> kit-fs/shader-cache */
		host_blobcache_clear_override();
		mock_shader_cache = NULL;
		mock_fs_root = NULL;
		assert(blobcache_resolve_dir(resolved, sizeof resolved) == 1);
		assert(strcmp(resolved, "kit-fs/shader-cache") == 0);

		/* FS_ROOT fallback -> <FS_ROOT>/shader-cache */
		mock_fs_root = fs_dir;
		assert(blobcache_resolve_dir(resolved, sizeof resolved) == 1);
		snprintf(bin_path, sizeof bin_path, "%s/shader-cache", fs_dir);
		assert(strcmp(resolved, bin_path) == 0);
		assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 1);
		snprintf(bin_path, sizeof bin_path, "%s/shader-cache/%016llx_%016llx.bin",
		         fs_dir, (unsigned long long)khi, (unsigned long long)klo);
		assert(file_exists(bin_path));
		memset(out, 0, sizeof out);
		assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == (int32_t)sizeof payload);
		assert(memcmp(out, payload, sizeof payload) == 0);

		/* SHADER_CACHE overrides FS_ROOT */
		mock_shader_cache = sc_dir;
		assert(blobcache_resolve_dir(resolved, sizeof resolved) == 1);
		assert(strcmp(resolved, sc_dir) == 0);
		assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
		assert(bc_put(klo, khi, payload2, (uint32_t)sizeof payload2) == 1);
		snprintf(bin_path, sizeof bin_path, "%s/%016llx_%016llx.bin",
		         sc_dir, (unsigned long long)khi, (unsigned long long)klo);
		assert(file_exists(bin_path));
		memset(out, 0, sizeof out);
		assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == (int32_t)sizeof payload2);
		assert(memcmp(out, payload2, sizeof payload2) == 0);

		/* SHADER_CACHE disabled values disable put/get even when FS_ROOT is set */
		for (d = 0; d < sizeof disabled_vals / sizeof disabled_vals[0]; d++) {
			mock_shader_cache = disabled_vals[d];
			assert(blobcache_resolve_dir(resolved, sizeof resolved) == 0);
			assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 0);
			assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
		}

		/* host_blobcache_set_dir overrides SHADER_CACHE, and clear_override restores it */
		host_blobcache_set_dir(sc_dir);
		assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == (int32_t)sizeof payload2);
		host_blobcache_clear_override();
		assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);

		printf("ok settings_all\n");
		return 0;
	}
#endif

	host_blobcache_set_dir(dir);

	/* 1. Miss on empty directory */
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);

	/* 2. Put -> file created */
	rc = bc_put(klo, khi, payload, (uint32_t)sizeof payload);
	assert(rc == 1);
	snprintf(bin_path, sizeof bin_path, "%s/%016llx_%016llx.bin",
	         dir, (unsigned long long)khi, (unsigned long long)klo);
	assert(file_exists(bin_path));

	/* 3. Get hit -> exact length and bytes */
	memset(out, 0, sizeof out);
	rc = bc_get(klo, khi, out, (uint32_t)sizeof out);
	assert(rc == (int32_t)sizeof payload);
	assert(memcmp(out, payload, sizeof payload) == 0);

	/* 4. Buffer too small -> miss (0) */
	assert(bc_get(klo, khi, out, (uint32_t)(sizeof payload - 1)) == 0);

	/* 5. Atomic overwrite -> new payload returned */
	assert(bc_put(klo, khi, payload2, (uint32_t)sizeof payload2) == 1);
	memset(out, 0, sizeof out);
	rc = bc_get(klo, khi, out, (uint32_t)sizeof out);
	assert(rc == (int32_t)sizeof payload2);
	assert(memcmp(out, payload2, sizeof payload2) == 0);

	/* 6. Payload byte corruption -> rejected (0) */
	flip_byte_in_file(bin_path, 24 + 7);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);

	/* 7. Header magic corruption -> rejected (0) */
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 1);
	flip_byte_in_file(bin_path, 0);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);

	/* 8. Header version corruption -> rejected (0) */
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 1);
	flip_byte_in_file(bin_path, 4);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);

	/* 9. Truncation -> rejected (0) */
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 1);
	truncate_file(bin_path, 24 + 10);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
	truncate_file(bin_path, 12);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);

#ifndef CTIL_ONE_THREAD
	/* 10. Multi-threaded concurrent puts/gets on the same key */
	run_thread_stress(dir);
#endif

	/* 11. Disabled modes via host_blobcache_set_dir */
	host_blobcache_set_dir("0");
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 0);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
	host_blobcache_set_dir("off");
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 0);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
	host_blobcache_set_dir("false");
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 0);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
	host_blobcache_set_dir("none");
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 0);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
	host_blobcache_set_dir("");
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 0);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);
	host_blobcache_set_dir(NULL);
	assert(bc_put(klo, khi, payload, (uint32_t)sizeof payload) == 0);
	assert(bc_get(klo, khi, out, (uint32_t)sizeof out) == 0);

	printf("ok blobcache_all\n");
	return 0;
}
"""

STUB_C = r"""
#define CTIL_NO_BLOBCACHE 1
#include "blobcache.h"

#define bc_put CTIL_N(host_blobcache_put)
#define bc_get CTIL_N(host_blobcache_get)
int main(void)
{
	uint8_t buf[16] = {0};
	host_blobcache_set_dir("/tmp/ignored");
	host_blobcache_clear_override();
	if (host_blobcache_put(1, 2, buf, 16) != 0)
		return 1;
	if (host_blobcache_get(1, 2, buf, 16) != 0)
		return 2;
	return 0;
}
"""


def run_cmd(cmd, env=None, label="cmd", cwd=ROOT):
    res = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, env=env)
    if res.returncode != 0:
        print(f"FAIL ({label}, exit {res.returncode}): {' '.join(cmd)}", file=sys.stderr)
        if res.stdout:
            print(res.stdout, file=sys.stderr)
        if res.stderr:
            print(res.stderr, file=sys.stderr)
        sys.exit(res.returncode)
    return res.stdout


def assert_no_tmp_files(directory, label):
    leftovers = [f for f in os.listdir(directory) if ".tmp" in f]
    if leftovers:
        print(f"FAIL ({label}): leftover temp files in {directory}: {leftovers}", file=sys.stderr)
        sys.exit(1)


def main() -> int:
    parser = argparse.ArgumentParser(description="Unit test for blobcache.h")
    parser.add_argument("--cc", default="", help="C compiler to use (default: clang, cc, or gcc on PATH)")
    args = parser.parse_args()

    cc = args.cc or shutil.which("clang") or shutil.which("cc") or shutil.which("gcc")
    if not cc:
        print("FAIL: no C compiler found on PATH", file=sys.stderr)
        return 1

    exe_ext = ".exe" if sys.platform == "win32" else ""
    pthread_flags = [] if sys.platform == "win32" else ["-pthread"]

    with tempfile.TemporaryDirectory(prefix="xspe_blobcache_test_") as td:
        harness_c = os.path.join(td, "harness.c")
        harness_exe = os.path.join(td, "harness" + exe_ext)
        setting_exe = os.path.join(td, "harness_setting" + exe_ext)
        stub_c = os.path.join(td, "stub.c")
        stub_exe = os.path.join(td, "stub" + exe_ext)
        cache_dir = os.path.join(td, "nested", "cache")
        proc_dir = os.path.join(td, "proc_cache")
        fs_root = os.path.join(td, "fs_root")
        sc_dir = os.path.join(td, "shader_cache")

        with open(harness_c, "w", encoding="utf-8", newline="\n") as f:
            f.write(HARNESS_C)
        with open(stub_c, "w", encoding="utf-8", newline="\n") as f:
            f.write(STUB_C)

        base_flags = [
            cc,
            "-std=c99",
            "-O2",
            "-Wall",
            "-Wextra",
            "-Werror",
            f"-I{COMMON_DIR}",
        ]

        # 1. Standalone harness (core ops + corruption + 8-thread stress)
        run_cmd(base_flags + pthread_flags + [harness_c, "-o", harness_exe], label="compile harness")
        out = run_cmd([harness_exe, "full", cache_dir], label="run harness full")
        assert "ok blobcache_all" in out
        assert_no_tmp_files(cache_dir, "after full + thread stress")

        # 2. Explicit disabled override modes
        for disabled_val in ("0", "off", "OFF", "false", "FALSE", "none", "NONE"):
            out_dis = run_cmd([harness_exe, "disabled_override", disabled_val], label=f"disabled={disabled_val}")
            assert f"ok disabled_override {disabled_val}" in out_dis

        # 3. Concurrent multi-process stress on the exact same key
        os.makedirs(proc_dir, exist_ok=True)
        procs = [
            subprocess.Popen(
                [harness_exe, "proc_worker", proc_dir, str(i)],
                cwd=td,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
            for i in range(6)
        ]
        for idx, p in enumerate(procs):
            stdout, stderr = p.communicate(timeout=30)
            if p.returncode != 0:
                print(f"FAIL (proc_worker {idx}, exit {p.returncode}): {stdout}{stderr}", file=sys.stderr)
                return p.returncode
            assert "ok proc_worker" in stdout
        out_verify = run_cmd([harness_exe, "proc_verify", proc_dir], label="proc_verify")
        assert "ok proc_verify" in out_verify
        assert_no_tmp_files(proc_dir, "after multi-process stress")
        entries = os.listdir(proc_dir)
        assert len(entries) == 1 and entries[0].endswith(".bin"), f"unexpected files: {entries}"

        # 4. setting.h integration (default, FS_ROOT, SHADER_CACHE, disabled values, override)
        run_cmd(
            base_flags + pthread_flags + ["-DTEST_WITH_SETTING=1", harness_c, "-o", setting_exe],
            label="compile setting harness",
        )
        out_set = run_cmd([setting_exe, "settings", fs_root, sc_dir], label="run setting harness", cwd=td)
        assert "ok settings_all" in out_set
        assert_no_tmp_files(os.path.join(fs_root, "shader-cache"), "after FS_ROOT test")
        assert_no_tmp_files(sc_dir, "after SHADER_CACHE test")

        # 5. a folder for each kit, the least recently used ones removed, and nothing else
        kits_dir = os.path.join(td, "kits")
        name = "fedcba9876543210_0123456789abcdef.bin"

        def kit(n, age=None):
            """run kit N, whose folder counts as used AGE seconds ago afterwards"""
            r = subprocess.run([harness_exe, "kit", kits_dir, f"{n:016x}"], capture_output=True, text=True)
            assert r.returncode == 0, r.stdout + r.stderr
            if age is not None:
                used = os.path.join(kits_dir, f"{n:016x}", "used")
                os.utime(used, (os.stat(used).st_mtime - age,) * 2)
            return r.stdout.strip(), r.stderr.strip()

        def left():
            return sorted(int(d, 16) for d in os.listdir(kits_dir) if len(d) == 16 and d[0] == "0")

        assert kit(0x10, 500) == ("made", "")
        assert kit(0x20, 400) == ("made", "")
        assert kit(0x30, 300) == ("made", "")
        assert kit(0x10, 100) == ("found", ""), "a kit finds its own shader again"
        # what is not a kit's folder: a file and a folder of other names, a folder of a kit's name without "used", an
        # older cache's blob in the root, and a link of a kit's name to a folder with a "used" and a blob
        os.makedirs(os.path.join(kits_dir, "saves"))
        os.makedirs(os.path.join(kits_dir, "0000000000000001"))
        outside = os.path.join(td, "outside")
        os.makedirs(outside)
        others = [os.path.join(kits_dir, "saves", name), os.path.join(kits_dir, "0000000000000001", name),
                  os.path.join(kits_dir, name), os.path.join(kits_dir, "0000000000000040.txt"),
                  os.path.join(outside, name), os.path.join(outside, "used")]
        for p in others:
            with open(p, "w", encoding="utf-8") as f:
                f.write("keep")
            os.utime(p, (1000, 1000))
        if sys.platform != "win32":
            os.symlink(outside, os.path.join(kits_dir, "0000000000000002"))
        # the fourth kit: 0x20 goes, used before the others; 0x10 was made first and used since
        made, said = kit(0x40, 50)
        assert made == "made" and said == f"kit: shader cache: 1 files of 1 older kits removed from {kits_dir}", said
        assert [k for k in left() if k > 2] == [0x10, 0x30, 0x40], left()
        # a file of the user's in a kit's folder: its blob goes, the file and the folder stay
        note = os.path.join(kits_dir, f"{0x30:016x}", "note.txt")
        with open(note, "w", encoding="utf-8") as f:
            f.write("mine")
        made, said = kit(0x50, 10)
        assert made == "made" and "1 files of 0 older kits" in said, said
        assert os.listdir(os.path.dirname(note)) == ["note.txt"]
        # and it is no kit's folder any more: the next one to go is 0x10
        made, said = kit(0x60)
        assert made == "made" and "1 files of 1 older kits" in said, said
        assert [k for k in left() if k > 2] == [0x30, 0x40, 0x50, 0x60], left()
        assert kit(0x40) == ("found", "") and kit(0x50) == ("found", "") and kit(0x60) == ("found", "")
        for p in others:
            with open(p, encoding="utf-8") as f:
                assert f.read() == "keep", p
        # a kit that runs for hours while newer ones start: its folder goes under it, its next read finds nothing, and
        # its next save makes the folder again, with a "used" of now
        kits_dir = os.path.join(td, "running")
        folder = os.path.join(kits_dir, f"{0x10:016x}")
        p = subprocess.Popen([harness_exe, "kit", kits_dir, f"{0x10:016x}", "stay"], stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        assert p.stdout.readline().strip() == "made"
        used = os.path.join(folder, "used")
        os.utime(used, (os.stat(used).st_mtime - 9000,) * 2)
        assert kit(0x20, 300)[0] == kit(0x30, 200)[0] == "made" and left() == [0x10, 0x20, 0x30]
        made, said = kit(0x40, 100)
        assert "1 files of 1 older kits" in said and left() == [0x20, 0x30, 0x40], (said, left())
        rest, said = p.communicate("go on\n", timeout=30)
        assert p.returncode == 0 and rest.strip() == "gone, kept again", rest + said
        assert "1 files of 1 older kits" in said and left() == [0x10, 0x30, 0x40], (said, left())
        assert sorted(os.listdir(folder)) == [name, "used"]

        # 5b. per-kit disk cap & honest LRU enforcement:
        #     - oversized older kit (> per-kit cap) dropped even when kits <= BLOBCACHE_KITS
        #     - healthy sibling kits whose COMBINED total exceeds per-kit cap are BOTH preserved
        #     - active kit exceeding BLOBCACHE_MAX_FILES (> TRIM_BATCH, heap growth) trims in one pass
        #       to exact 75% watermark, and a hot old blob touched by kit_get survives while cold ones go
        #     - byte-size cap trims down to exact 75% byte watermark (oldest mtime first)
        cap_exe = os.path.join(td, f"blobcache_cap{exe_ext}")
        run_cmd(
            base_flags
            + pthread_flags
            + ["-DBLOBCACHE_MAX_FILES=12", "-DBLOBCACHE_MAX_BYTES=65536", "-DBLOBCACHE_TRIM_STEP=4",
               "-DBLOBCACHE_TRIM_BATCH=4", "-DBLOBCACHE_TOUCH_AGE=60", harness_c, "-o", cap_exe],
            label="compile cap harness",
        )
        cap_dir = os.path.join(td, "capped")
        old_kit = os.path.join(cap_dir, f"{0x10:016x}")
        # Create an oversized pre-existing older kit folder (15 blobs > BLOBCACHE_MAX_FILES=12)
        os.makedirs(old_kit)
        with open(os.path.join(old_kit, "used"), "w", encoding="utf-8") as f:
            f.write("\n")
        for idx in range(15):
            p_blob = os.path.join(old_kit, f"fedcba9876543210_{idx + 1:016x}.bin")
            with open(p_blob, "wb") as f:
                f.write(b"X" * 128)
        # Starting a 2nd kit (2 <= BLOBCACHE_KITS=3) immediately drops the oversized older kit folder
        r = subprocess.run([cap_exe, "kit", cap_dir, f"{0x20:016x}"], capture_output=True, text=True)
        assert r.returncode == 0 and r.stdout.strip() == "made", r.stdout + r.stderr
        assert "15 files of 1 older kits removed" in r.stderr, r.stderr
        assert not os.path.exists(old_kit), "oversized old kit folder must be removed"
        # Two healthy sibling kits (8 blobs each: 8+8=16 > 12, each <= 12) must BOTH stay intact
        sib_dir = os.path.join(td, "siblings")
        r = subprocess.run([cap_exe, "kit_fill", sib_dir, f"{0x11:016x}", "8"], capture_output=True, text=True)
        assert r.returncode == 0 and "filled 8" in r.stdout, r.stdout + r.stderr
        r = subprocess.run([cap_exe, "kit_fill", sib_dir, f"{0x22:016x}", "8"], capture_output=True, text=True)
        assert r.returncode == 0 and "filled 8" in r.stdout, r.stdout + r.stderr
        assert len([f for f in os.listdir(os.path.join(sib_dir, f"{0x11:016x}")) if f.endswith(".bin")]) == 8
        assert len([f for f in os.listdir(os.path.join(sib_dir, f"{0x22:016x}")) if f.endswith(".bin")]) == 8
        # Active kit folder exceeding BLOBCACHE_MAX_FILES=12 (> TRIM_BATCH=4, forcing heap growth):
        # seed 16 valid blobs via kit_fill, stagger mtimes (key 1 oldest .. key 16 newest),
        # read key 1 via kit_open (refreshes its mtime for honest LRU!) -> trims 16 -> 9:
        # key 1 (hot boot shader) + keys 9..16 survive; cold keys 2..8 evicted!
        lru_dir = os.path.join(td, "lru_capped")
        lru_kit = os.path.join(lru_dir, f"{0x20:016x}")
        # Create 16 valid checksummed blobs using uncapped harness_exe first, then test cap_exe startup trim
        r = subprocess.run([harness_exe, "kit_fill", lru_dir, f"{0x20:016x}", "16"], capture_output=True, text=True)
        assert r.returncode == 0 and "filled 16" in r.stdout, r.stdout + r.stderr
        user_note = os.path.join(lru_kit, "keep.txt")
        with open(user_note, "w", encoding="utf-8") as f:
            f.write("user")
        base_t = 1700000000
        for idx in range(16):
            p_blob = os.path.join(lru_kit, f"fedcba9876543210_{idx + 1:016x}.bin")
            os.utime(p_blob, (base_t + idx * 100, base_t + idx * 100))
        # First touch key 1 using uncapped harness_exe? No, read key 1 on cap_exe directly!
        # Wait: kit_open triggers startup drop/trim off-thread AND touches key 1 on get; to test LRU
        # deterministically without racing startup trim, touch key 1 via harness_exe first (simulating prior hit),
        # then reopen with cap_exe to trim!
        r = subprocess.run([harness_exe, "kit_open", lru_dir, f"{0x20:016x}", "1"], capture_output=True, text=True)
        assert r.returncode == 0 and "opened 64" in r.stdout, r.stdout + r.stderr
        r = subprocess.run([cap_exe, "kit_open", lru_dir, f"{0x20:016x}", "0"], capture_output=True, text=True)
        assert r.returncode == 0, r.stdout + r.stderr
        bins = sorted(f for f in os.listdir(lru_kit) if f.endswith(".bin"))
        want_surviving = sorted(
            ["fedcba9876543210_0000000000000001.bin"]
            + [f"fedcba9876543210_{idx + 1:016x}.bin" for idx in range(8, 16)]
        )
        assert bins == want_surviving, f"expected exact 75% LRU survivors {want_surviving}, got {bins}"
        assert "7 old files trimmed" in r.stderr, r.stderr
        assert os.path.exists(user_note) and os.path.exists(os.path.join(lru_kit, "used"))
        # Periodic trim via kit_fill (16 puts with MAX_FILES=12, TRIM_STEP=4) stays bounded <= 12
        r = subprocess.run([cap_exe, "kit_fill", cap_dir, f"{0x20:016x}", "16"], capture_output=True, text=True)
        assert r.returncode == 0 and "filled 16" in r.stdout, r.stdout + r.stderr
        bins = [f for f in os.listdir(os.path.join(cap_dir, f"{0x20:016x}")) if f.endswith(".bin")]
        assert len(bins) <= 12, f"expected <= 12 after kit_fill, got {len(bins)}"
        # Byte-size cap (MAX_FILES=100, MAX_BYTES=600 -> 75% watermark = 450 bytes; 10x88B=880B -> 5 newest=440B)
        bcap_exe = os.path.join(td, f"blobcache_bcap{exe_ext}")
        run_cmd(
            base_flags
            + pthread_flags
            + ["-DBLOBCACHE_MAX_FILES=100", "-DBLOBCACHE_MAX_BYTES=600", "-DBLOBCACHE_TRIM_STEP=100",
               harness_c, "-o", bcap_exe],
            label="compile byte-cap harness",
        )
        bcap_dir = os.path.join(td, "bcapped")
        bkit = os.path.join(bcap_dir, f"{0x30:016x}")
        os.makedirs(bkit)
        with open(os.path.join(bkit, "used"), "w", encoding="utf-8") as f:
            f.write("\n")
        for idx in range(10):
            p_blob = os.path.join(bkit, f"fedcba9876543210_{idx + 1:016x}.bin")
            with open(p_blob, "wb") as f:
                f.write(b"Z" * 88)
            os.utime(p_blob, (base_t + idx * 100, base_t + idx * 100))
        r = subprocess.run([bcap_exe, "kit_open", bcap_dir, f"{0x30:016x}", "0"], capture_output=True, text=True)
        assert r.returncode == 0, r.stdout + r.stderr
        bins = sorted(f for f in os.listdir(bkit) if f.endswith(".bin"))
        want_b = sorted(f"fedcba9876543210_{idx + 1:016x}.bin" for idx in range(5, 10))
        assert bins == want_b, f"expected exact byte-cap newest survivors {want_b}, got {bins}"
        assert "5 old files trimmed" in r.stderr, r.stderr

        # 5c. Fresh-mtime non-touch, stale-mtime touch, and POSIX symlink non-follow on hit
        p_fresh = os.path.join(lru_kit, "fedcba9876543210_0000000000000009.bin")
        t_fresh = int(time.time()) - 10
        os.utime(p_fresh, (t_fresh, t_fresh))
        fresh_before = os.stat(p_fresh).st_mtime
        r = subprocess.run([cap_exe, "kit_open", lru_dir, f"{0x20:016x}", "9"], capture_output=True, text=True)
        assert r.returncode == 0 and "opened 64" in r.stdout, r.stdout + r.stderr
        assert os.stat(p_fresh).st_mtime == fresh_before, "fresh mtime (< TOUCH_AGE) must not be touched on hit"
        t_stale = int(time.time()) - 120
        os.utime(p_fresh, (t_stale, t_stale))
        stale_before = os.stat(p_fresh).st_mtime
        r = subprocess.run([cap_exe, "kit_open", lru_dir, f"{0x20:016x}", "9"], capture_output=True, text=True)
        assert r.returncode == 0 and "opened 64" in r.stdout, r.stdout + r.stderr
        assert os.stat(p_fresh).st_mtime > stale_before, "stale mtime (>= TOUCH_AGE) must be refreshed on hit"
        if sys.platform != "win32":
            sym_target = os.path.join(td, "sym_blob_target.bin")
            shutil.copyfile(p_fresh, sym_target)
            os.utime(sym_target, (1000, 1000))
            sym_link = os.path.join(lru_kit, "fedcba9876543210_0000000000000099.bin")
            os.symlink(sym_target, sym_link)
            r = subprocess.run([cap_exe, "kit_open", lru_dir, f"{0x20:016x}", "99"], capture_output=True, text=True)
            assert r.returncode == 0 and "opened 64" in r.stdout, r.stdout + r.stderr
            assert os.stat(sym_target).st_mtime == 1000, "symlink target mtime must not be touched"

        # 5d. Concurrent kit != 0 trim stress (8 threads x 16 puts = 128 puts, MAX_FILES=12, TRIM_STEP=4)
        stress_dir = os.path.join(td, "kit_stress")
        stress_old = os.path.join(stress_dir, f"{0x10:016x}")
        os.makedirs(stress_old)
        with open(os.path.join(stress_old, "used"), "w", encoding="utf-8") as f:
            f.write("\n")
        for idx in range(14):
            with open(os.path.join(stress_old, f"fedcba9876543210_{idx + 1:016x}.bin"), "wb") as f:
                f.write(b"Y" * 128)
        r = subprocess.run([cap_exe, "kit_stress", stress_dir, f"{0x20:016x}"], capture_output=True, text=True)
        assert r.returncode == 0 and "ok kit_stress" in r.stdout, r.stdout + r.stderr
        assert not os.path.exists(stress_old), "oversized old kit must be dropped during kit_stress"
        stress_kit = os.path.join(stress_dir, f"{0x20:016x}")
        assert_no_tmp_files(stress_kit, "after kit_stress")
        stress_bins = [f for f in os.listdir(stress_kit) if f.endswith(".bin")]
        assert 1 <= len(stress_bins) <= 12, f"expected <= 12 after kit_stress trim drain, got {len(stress_bins)}"

        # 5e. CTIL_ONE_THREAD compile + synchronous maintenance path
        one_thread_exe = os.path.join(td, f"blobcache_1t{exe_ext}")
        run_cmd(
            base_flags
            + pthread_flags
            + ["-DCTIL_ONE_THREAD", "-DBLOBCACHE_MAX_FILES=12", "-DBLOBCACHE_MAX_BYTES=65536",
               "-DBLOBCACHE_TRIM_STEP=4", "-DBLOBCACHE_TRIM_BATCH=4", "-DBLOBCACHE_TOUCH_AGE=60",
               harness_c, "-o", one_thread_exe],
            label="compile CTIL_ONE_THREAD harness",
        )
        ot_dir = os.path.join(td, "one_thread_cache")
        out_ot = run_cmd([one_thread_exe, "full", ot_dir], label="run CTIL_ONE_THREAD full")
        assert "ok blobcache_all" in out_ot
        assert_no_tmp_files(ot_dir, "after CTIL_ONE_THREAD full")
        ot_kits = os.path.join(td, "one_thread_kits")
        r = subprocess.run([one_thread_exe, "kit_fill", ot_kits, f"{0x77:016x}", "16"], capture_output=True, text=True)
        assert r.returncode == 0 and "filled 16" in r.stdout, r.stdout + r.stderr
        assert "7 old files trimmed" in r.stderr, r.stderr
        ot_bins = [f for f in os.listdir(os.path.join(ot_kits, f"{0x77:016x}")) if f.endswith(".bin")]
        assert len(ot_bins) == 9, f"expected exact 75% trim (9) under CTIL_ONE_THREAD, got {len(ot_bins)}"

        # 6. CTIL_NO_BLOBCACHE freestanding stub path
        run_cmd(base_flags + [stub_c, "-o", stub_exe], label="compile stub")
        run_cmd([stub_exe], label="run stub")

    if sys.platform == "win32":
        inc_dirs = [
            os.path.join(ROOT, "tools", "ctil", "resolute", "unix"),
            os.path.join(ROOT, "tools", "ctil", "resolute", "win32"),
            os.path.join(ROOT, "tools", "ctil", "resolute", "common"),
            os.path.join(ROOT, "tools", "ctil", "resolute", "window"),
        ]
        run_cmd(
            [
                cc,
                "-std=c99",
                "-O2",
                "-ffp-contract=off",
                "-Wall",
                "-Wextra",
                "-Werror",
                "-fsyntax-only",
                "-DCTIL_PREFIX=kit",
                *[f"-I{d}" for d in inc_dirs],
                WIN32_C,
            ],
            label="win32.c syntax check",
        )

    print("OK: blobcache.h unit tests (standalone, settings, threads, multiprocess, stub) passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
