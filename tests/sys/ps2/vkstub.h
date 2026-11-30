/* SPDX-License-Identifier: GPL-3.0-or-later
 * The presenter's device layer the PS2 machine calls (src/present/hosts.lisp),
 * declared for its lowered tests, which are built without the vulkan
 * resolute; vkstub.c defines them as nothing. */
#ifndef PS2_VKSTUB_H
#define PS2_VKSTUB_H
#include <stdint.h>
#include "ctilrt.h"
int32_t CTIL_N(host_vkp_open)(uint32_t w, uint32_t h, uint32_t mode);
void CTIL_N(host_vkp_close)(void);
uint64_t CTIL_N(host_vkp_frame_begin)(void);
int32_t CTIL_N(host_vkp_frame_end)(uint32_t image);
uint32_t CTIL_N(host_vkp_texture)(uint32_t w, uint32_t h, uint32_t d, uint32_t layers, uint32_t levels,
	uint32_t format, uint32_t flags);
void CTIL_N(host_vkp_image_free)(uint32_t image);
void CTIL_N(host_vkp_put_guest)(uint32_t offset, uint32_t ea, uint32_t bytes, uint32_t swap);
void CTIL_N(host_vkp_texture_copy)(uint32_t image, uint32_t level, uint32_t layer, uint32_t w, uint32_t h,
	uint32_t d, uint32_t offset);
void CTIL_N(host_vkp_image_use)(uint32_t image, uint32_t use);
#endif
