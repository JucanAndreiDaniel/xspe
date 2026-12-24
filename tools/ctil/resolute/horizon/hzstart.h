/* hzstart.h - between start.c and horizon.c. SPDX-License-Identifier: GPL-3.0-or-later */
#ifndef CTIL_HZSTART_H
#define CTIL_HZSTART_H

#include <stdint.h>

/* the program: the loader's config or NULL, the main thread's handle, and whether the thread's storage did not fit
 * -> the exit status */
int hz_main(const void *config, uint64_t handle, int no_tls);

/* back to the loader with STATUS (only when it gave a return address) */
__attribute__((noreturn)) void hz_return(int status);

/* the registers kept at the entry: hz_back[11] is the loader's return address, 0 for none */
extern uint64_t hz_back[13];

#endif
