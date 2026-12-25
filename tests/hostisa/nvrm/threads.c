/* threads.c - concurrent threads on the nvrm resolute's arg block, errno and map table (#4235, #4245).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Six threads hammer host_nvrm_arg_*, host_nvrm_errno and host_nvrm_map/unmap at once:
 *   1. Each thread fills its 16 KiB argument block and sets a distinct last_errno; no other
 *      thread's writes or ioctl/open errors may overwrite them.
 *   2. Each thread repeatedly maps, writes, reads and unmaps its own private file in the shared
 *      maps[NVRM_MAPS] table; two threads must never take the same slot.
 *   3. All six threads race for 8 maps each (48 > 32 slots) per round so the table fills,
 *      verifying exact 32/16 split, unique slots, ENOMEM on refusal, and zero leaked VMAs in
 *      /proc/self/maps (proving refused maps are munmap'd).
 */
#if !defined(__FreeBSD__)
#define _POSIX_C_SOURCE 200809L
#endif
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "nvrm.h"
#include "unix.h"

uint8_t *CTIL_N(mem); /* guest memory, for nvrm.c's copies: none is made here */

static int traps;

void CTIL_N(trap)(const char *msg, const char *where)
{
    __atomic_fetch_add(&traps, 1, __ATOMIC_RELAXED);
    fprintf(stderr, "nvrm_threads: trap (%s): %s\n", where ? where : "?", msg ? msg : "?");
    abort();
}

void CTIL_N(host_write_host_string)(const char *s) { (void)s; }

#define NTHREADS 6u
#define ARG_ROUNDS 4000u
#define MAP_ROUNDS 2000u
#define FULL_ROUNDS 200u
#define FULL_PER_THREAD 8u
#define NVRM_TABLE_SLOTS 32u
#define MAP_BYTES 4096u
#define BACKING_PREFIX "/tmp/xspe-nvrm-thr-"

static int failed;
static pthread_barrier_t gate;
static uint32_t round_ok;
static uint32_t round_refused;
static uint32_t round_mask;

static void fail(const char *what, uint32_t tid, uint32_t round)
{
    if (!__atomic_exchange_n(&failed, 1, __ATOMIC_ACQ_REL))
        fprintf(stderr, "nvrm_threads: FAIL %s (thread %u round %u)\n", what, tid, round);
}

static int make_backing_fd(void)
{
    char tmpl[] = BACKING_PREFIX "XXXXXX";
    int fd = mkstemp(tmpl);
    if (fd < 0)
        return -1;
    unlink(tmpl);
    if (ftruncate(fd, MAP_BYTES) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static uint32_t count_leaked_maps(void)
{
    FILE *fp = fopen("/proc/self/maps", "r");
    char line[512];
    uint32_t n = 0;
    if (!fp)
        return 0;
    while (fgets(line, sizeof line, fp)) {
        if (strstr(line, BACKING_PREFIX))
            n++;
    }
    fclose(fp);
    return n;
}

static void *worker(void *arg_p)
{
    uint32_t tid = (uint32_t)(uintptr_t)arg_p;
    int fd = make_backing_fd();
    char label[32];
    if (fd < 0)
        fail("mkstemp", tid, 0);
    snprintf(label, sizeof label, "thread-%u-tag", tid);
    /* Every thread passes the setup barrier even on mkstemp failure so none hang (#4245). */
    pthread_barrier_wait(&gate);
    if (__atomic_load_n(&failed, __ATOMIC_ACQUIRE)) {
        if (fd >= 0)
            close(fd);
        return NULL;
    }

    /* Phase 1: argument block and last_errno isolation across threads. */
    for (uint32_t r = 0; r < ARG_ROUNDS && !__atomic_load_n(&failed, __ATOMIC_ACQUIRE); r++) {
        uint64_t tag = ((uint64_t)(tid + 1u) << 48) | ((uint64_t)r << 16) | 0x5A3Cu;
        int32_t want_err;
        CTIL_N(host_nvrm_arg_clear)();
        CTIL_N(host_nvrm_arg_set8)(0, (uint8_t)(tid + 0x20u));
        CTIL_N(host_nvrm_arg_set16)(8, (uint16_t)((tid << 12) | (r & 0x0FFFu)));
        CTIL_N(host_nvrm_arg_set32)(16, (uint32_t)((tid << 24) ^ r ^ 0x13579BDFu));
        CTIL_N(host_nvrm_arg_set64)(64, tag);
        CTIL_N(host_nvrm_arg_set64)(16376, ~tag);
        for (uint32_t i = 0; label[i]; i++)
            CTIL_N(host_nvrm_arg_set8)(128 + i, (uint8_t)label[i]);
        /* Even threads trigger ENOENT via open; odd threads trigger EBADF via ioctl(-1). */
        if ((tid & 1u) == 0) {
            CTIL_N(host_nvrm_open)("/dev/xspe-nonexistent-nvrm-", (int32_t)tid);
            want_err = ENOENT;
        } else {
            CTIL_N(host_nvrm_ioctl)(-1, 0);
            want_err = EBADF;
        }
        if (CTIL_N(host_nvrm_errno)() != want_err) {
            fail("last_errno", tid, r);
            break;
        }
        if (CTIL_N(host_nvrm_arg_get8)(0) != (uint8_t)(tid + 0x20u) ||
            CTIL_N(host_nvrm_arg_get16)(8) != (uint16_t)((tid << 12) | (r & 0x0FFFu)) ||
            CTIL_N(host_nvrm_arg_get32)(16) != (uint32_t)((tid << 24) ^ r ^ 0x13579BDFu) ||
            CTIL_N(host_nvrm_arg_get64)(64) != tag || CTIL_N(host_nvrm_arg_get64)(16376) != ~tag ||
            !CTIL_N(host_nvrm_arg_is)(128, label)) {
            fail("arg_block", tid, r);
            break;
        }
    }

    pthread_barrier_wait(&gate);

    /* Phase 2: concurrent map/unmap slot allocation in the shared maps[] table. */
    for (uint32_t r = 0; r < MAP_ROUNDS && !__atomic_load_n(&failed, __ATOMIC_ACQUIRE); r++) {
        uint32_t m1 = CTIL_N(host_nvrm_map)(fd, 0, MAP_BYTES);
        uint32_t m2 = CTIL_N(host_nvrm_map)(fd, 0, MAP_BYTES);
        uint64_t tag = ((uint64_t)(tid + 1u) << 40) | (uint64_t)r | 1u;
        if (m1 == 0 || m2 == 0 || m1 == m2) {
            fail("map_alloc", tid, r);
            if (m1)
                CTIL_N(host_nvrm_unmap)(m1);
            if (m2 && m2 != m1)
                CTIL_N(host_nvrm_unmap)(m2);
            break;
        }
        CTIL_N(host_nvrm_map_write64)(m1, 0, tag);
        CTIL_N(host_nvrm_arg_set64)(256, ~tag);
        CTIL_N(host_nvrm_map_write_arg)(m2, 64, 256, 8);
        if (CTIL_N(host_nvrm_map_read64)(m2, 0) != tag) {
            fail("map_read64", tid, r);
            CTIL_N(host_nvrm_unmap)(m1);
            CTIL_N(host_nvrm_unmap)(m2);
            break;
        }
        CTIL_N(host_nvrm_arg_set64)(264, 0);
        CTIL_N(host_nvrm_map_read_arg)(m1, 64, 264, 8);
        if (CTIL_N(host_nvrm_arg_get64)(264) != ~tag) {
            fail("map_read_arg", tid, r);
            CTIL_N(host_nvrm_unmap)(m1);
            CTIL_N(host_nvrm_unmap)(m2);
            break;
        }
        CTIL_N(host_nvrm_unmap)(m1);
        CTIL_N(host_nvrm_unmap)(m2);
    }

    pthread_barrier_wait(&gate);

    /* Phase 3: fill all 32 map slots (6 threads x 8 maps = 48 attempts) and exercise the
     * full-table refusal + munmap path under contention (#4245). */
    for (uint32_t r = 0; r < FULL_ROUNDS; r++) {
        uint32_t got[FULL_PER_THREAD];
        uint32_t ok = 0, ref = 0;
        if (__atomic_load_n(&failed, __ATOMIC_ACQUIRE))
            break;
        for (uint32_t k = 0; k < FULL_PER_THREAD; k++) {
            uint32_t m = CTIL_N(host_nvrm_map)(fd, 0, MAP_BYTES);
            got[k] = m;
            if (m != 0) {
                if (m > NVRM_TABLE_SLOTS) {
                    fail("full_slot_range", tid, r);
                } else {
                    uint32_t bit = 1u << (m - 1u);
                    if (__atomic_fetch_or(&round_mask, bit, __ATOMIC_ACQ_REL) & bit)
                        fail("full_dup_slot", tid, r);
                }
                ok++;
            } else {
                if (CTIL_N(host_nvrm_errno)() != ENOMEM)
                    fail("full_enomem", tid, r);
                ref++;
            }
        }
        __atomic_fetch_add(&round_ok, ok, __ATOMIC_ACQ_REL);
        __atomic_fetch_add(&round_refused, ref, __ATOMIC_ACQ_REL);
        pthread_barrier_wait(&gate);
        if (tid == 0) {
            uint32_t tot_ok = __atomic_exchange_n(&round_ok, 0, __ATOMIC_ACQ_REL);
            uint32_t tot_ref = __atomic_exchange_n(&round_refused, 0, __ATOMIC_ACQ_REL);
            uint32_t mask = __atomic_exchange_n(&round_mask, 0, __ATOMIC_ACQ_REL);
            if (tot_ok != NVRM_TABLE_SLOTS ||
                tot_ref != NTHREADS * FULL_PER_THREAD - NVRM_TABLE_SLOTS ||
                mask != 0xFFFFFFFFu) {
                fail("full_counts", tid, r);
            }
        }
        pthread_barrier_wait(&gate);
        for (uint32_t k = 0; k < FULL_PER_THREAD; k++) {
            if (got[k] != 0)
                CTIL_N(host_nvrm_unmap)(got[k]);
        }
        pthread_barrier_wait(&gate);
    }

    close(fd);
    return NULL;
}

int main(void)
{
    pthread_t th[NTHREADS];
    uint32_t leaked;
    pthread_barrier_init(&gate, NULL, NTHREADS);
    for (uint32_t i = 0; i < NTHREADS; i++) {
        if (pthread_create(&th[i], NULL, worker, (void *)(uintptr_t)i) != 0) {
            fprintf(stderr, "nvrm_threads: pthread_create failed\n");
            return 1;
        }
    }
    for (uint32_t i = 0; i < NTHREADS; i++)
        pthread_join(th[i], NULL);
    pthread_barrier_destroy(&gate);
    leaked = count_leaked_maps();
    if (leaked != 0) {
        fprintf(stderr, "nvrm_threads: FAIL leaked %u backing mapping(s) in /proc/self/maps\n", leaked);
        return 1;
    }
    if (failed || traps) {
        fprintf(stderr, "nvrm_threads: failed=%d traps=%d\n", failed, traps);
        return 1;
    }
    return 0;
}
