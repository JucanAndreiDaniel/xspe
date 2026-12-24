/* hzstart.h - between start.c and horizon.c. SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef CTIL_HZSTART_H
#define CTIL_HZSTART_H

#include <stdint.h>

/* the program: the loader's config or NULL, the main thread's handle, and what the start found wrong or NULL -> the
 * exit status */
int hz_main(const void *config, uint64_t handle, const char *wrong);

/* the processor stopped the program: said in the log, then left to the system, which ends the process and reports the
 * registers. TYPE is the kernel's kind of exception, FRAME what it kept, BASE where the program lies */
__attribute__((noreturn)) void hz_exception(uint32_t type, const uint8_t *frame, const uint8_t *base);

/* back to the loader with STATUS (only when it gave a return address) */
__attribute__((noreturn)) void hz_return(int status);

#ifdef CTIL_HZ_CODE_MIB
/* the heap that codehz.c writes code into: the region and its stubs' 4 KiB, in whole chunks */
#define HZ_CODE_CHUNK (1u << 18)
#define HZ_CODE_HEAP ((((uint64_t)CTIL_HZ_CODE_MIB << 20) + 4096 + HZ_CODE_CHUNK - 1) / HZ_CODE_CHUNK * HZ_CODE_CHUNK)
#endif
extern uint8_t *hz_code_source;     /* HZ_CODE_HEAP bytes of the heap, behind guest memory's window */
extern uint32_t hz_process_handle;  /* the loader's handle to this process, 0: none */
void hz_say_result(const char *what, uint32_t rc);
/* codehz.c's, in a build that recompiles: its views unmapped -> 0, or the last result of one that stays */
uint32_t hz_code_end(void);

/* the registers kept at the entry: hz_back[11] is the loader's return address, 0 for none */
extern uint64_t hz_back[13];

#endif
