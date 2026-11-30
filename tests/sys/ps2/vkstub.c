/* SPDX-License-Identifier: GPL-3.0-or-later
 * The presenter's device layer as nothing, for the PS2 machine's lowered
 * tests: they are built against the unix resolute alone, and never open
 * the presenter (src/sys/ps2/present.lisp only shows a picture once
 * host_vkp_open succeeded). */
#include <stdint.h>
#include "ctilrt.h"
#include "vkstub.h"

int32_t CTIL_N(host_vkp_open)(uint32_t w, uint32_t h, uint32_t mode) { (void)w; (void)h; (void)mode; return -1; }
void CTIL_N(host_vkp_close)(void) {}
uint64_t CTIL_N(host_vkp_frame_begin)(void) { return 0; }
int32_t CTIL_N(host_vkp_frame_end)(uint32_t image) { (void)image; return 0; }
uint32_t CTIL_N(host_vkp_texture)(uint32_t w, uint32_t h, uint32_t d, uint32_t layers, uint32_t levels, uint32_t format,
	uint32_t flags) { (void)w; (void)h; (void)d; (void)layers; (void)levels; (void)format; (void)flags; return 0; }
void CTIL_N(host_vkp_image_free)(uint32_t image) { (void)image; }
void CTIL_N(host_vkp_put_guest)(uint32_t offset, uint32_t ea, uint32_t bytes, uint32_t swap)
	{ (void)offset; (void)ea; (void)bytes; (void)swap; }
void CTIL_N(host_vkp_texture_copy)(uint32_t image, uint32_t level, uint32_t layer, uint32_t w, uint32_t h, uint32_t d,
	uint32_t offset) { (void)image; (void)level; (void)layer; (void)w; (void)h; (void)d; (void)offset; }
void CTIL_N(host_vkp_image_use)(uint32_t image, uint32_t use) { (void)image; (void)use; }
