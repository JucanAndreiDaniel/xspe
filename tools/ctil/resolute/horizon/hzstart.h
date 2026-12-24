/* hzstart.h - between start.c and horizon.c. SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef CTIL_HZSTART_H
#define CTIL_HZSTART_H

#include <stddef.h>
#include <stdint.h>

/* the bytes of a thread's thread-local block, and this thread's set up in BLOCK, aligned to 16 */
size_t hz_tls_bytes(void);
void hz_tls_set(uint8_t *block);

/* the program: the loader's config or NULL, the main thread's handle, and what the start found wrong or NULL -> the
 * exit status */
int hz_main(const void *config, uint64_t handle, const char *wrong);

/* the processor stopped the program: said in the log, then left to the system, which ends the process and reports the
 * registers. TYPE is the kernel's kind of exception, FRAME what it kept, BASE where the program lies */
__attribute__((noreturn)) void hz_exception(uint32_t type, const uint8_t *frame, const uint8_t *base);

/* back to the loader with STATUS (only when it gave a return address) */
__attribute__((noreturn)) void hz_return(int status);

uint64_t hz_usec(void);
#ifndef CTIL_ONE_THREAD
/* threadhz.c: host threads */
#define HZ_THREADS 32u
#define HZ_THREAD_STACK 0x100000u /* 1 MiB, above the thread's block */
/* one thread's part of the heap: its thread-local block, then its stack */
static inline size_t hz_thread_area(void) { return ((hz_tls_bytes() + 0xFFF) & ~(size_t)0xFFF) + HZ_THREAD_STACK; }
void hz_lock(uint32_t *m);
void hz_unlock(uint32_t *m);
int hz_locked(const uint32_t *m);
void hz_threads_init(uint32_t main, uint8_t *stacks);
int hz_threads_end(void);
void hz_code_owner(void);
#ifdef CTIL_HZ_CODE_MIB
/* codehz.c's (../console/concode.h): the ending thread's counters */
void con_counts_leave(void);
#endif
#endif

#ifdef CTIL_HZ_CODE_MIB
/* the heap that codehz.c makes its code memory of: the region and its stubs' 4 KiB */
#define HZ_CODE_HEAP (((uint64_t)CTIL_HZ_CODE_MIB << 20) + 4096)
#endif
extern uint8_t *hz_code_source;     /* HZ_CODE_HEAP bytes of the heap, behind guest memory's window */
extern uint64_t hz_svc_hint[2];     /* the loader's: a bit for each SVC 0 to 127 that the program may call */
void hz_say_result(const char *what, uint32_t rc);
/* codehz.c's, in a build that recompiles: its two mappings and its code memory gone -> 0, or the last result of a
 * call that fails */
uint32_t hz_code_end(void);

/* the registers kept at the entry: hz_back[11] is the loader's return address, 0 for none */
extern uint64_t hz_back[13];

#endif
