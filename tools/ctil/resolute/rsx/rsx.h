/* rsx.h - the rsx resolute's functions (rsx.c): src/present/rsxraster.lisp's defhosts.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * On LV2 (XSPE_PLATFORM=lv2), bridges into the shared RSX context owned by window/lv2rsx.c
 * (winlv2.h). On all other platforms, host_rsx_open answers -1 and the presenter runs the
 * exact same FIFO command stream on the in-process reference RSX (src/isa/rsx).
 */
#ifndef CTIL_RSX_H
#define CTIL_RSX_H

#include <stdint.h>

#include "ctilrt.h"

int32_t CTIL_N(host_rsx_open)(void);
uint32_t CTIL_N(host_rsx_vram_offset)(void);
uint32_t CTIL_N(host_rsx_vram_bytes)(void);
uint32_t CTIL_N(host_rsx_io_offset)(void);
uint32_t CTIL_N(host_rsx_io_bytes)(void);
void CTIL_N(host_rsx_vram_write32)(uint32_t off, uint32_t val);
uint32_t CTIL_N(host_rsx_vram_read32)(uint32_t off);
void CTIL_N(host_rsx_io_write32)(uint32_t off, uint32_t val);
uint32_t CTIL_N(host_rsx_io_read32)(uint32_t off);
int32_t CTIL_N(host_rsx_submit)(uint32_t io_off, uint32_t count);
int32_t CTIL_N(host_rsx_present)(uint32_t vram_off, uint32_t pitch, uint32_t src_x, uint32_t src_y,
				 uint32_t w, uint32_t h);
uint32_t CTIL_N(host_rsx_flip_gen)(void);
void CTIL_N(host_rsx_close)(void);

#endif
