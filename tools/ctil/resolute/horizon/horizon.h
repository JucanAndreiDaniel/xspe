/* horizon.h - the horizon resolute: the host interfaces on the Switch's Horizon, called with no SDK.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The interface is the one every resolute gives, the declarations of ../unix/unix.h, so a machine needs no change.
 * Guest memory is a window (CTIL_MEM_WINDOW) from the heap. The kernel's calls and the services' messages are
 * <build>/gen/hzsys.h, which tools/horizon/hzgen.lisp makes from src/os/horizon.
 */
#ifndef CTIL_HORIZON_H
#define CTIL_HORIZON_H

#include <stdint.h>

/* the software table of 4 KiB pages (unix.h) is off: a guest's aliased pages are refused by name */
#if defined(CTIL_FORCE_SOFT_ALIAS) && CTIL_FORCE_SOFT_ALIAS
#error "the horizon resolute has no software page table: CTIL_FORCE_SOFT_ALIAS is not for it"
#endif
#undef CTIL_SOFT_ALIAS
#define CTIL_SOFT_ALIAS 0

#include "unix.h"

#include "../window/window.h"

/* 0, or the result a program ends with whose loader's CONFIG has a mandatory entry that it does not know */
uint32_t hz_config_refused(const void *config);

/* the kit's machine, which hz_main (horizon.c) runs */
void CTIL_N(main)(void);

#endif
