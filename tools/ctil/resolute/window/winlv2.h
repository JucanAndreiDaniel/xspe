/* winlv2.h - what winlv2.c, the window back end of a PS3, asks of the RSX; lv2rsx.c answers.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Each says which call was refused, and the answer (lv2core.h, lv2_answer).
 */
#ifndef CTIL_WINLV2_H
#define CTIL_WINLV2_H

#include <stdint.h>

/* the RSX brought up, before the video output's mode is set -> the address of its memory, *BYTES of it, or 0 said */
uint32_t lv2win_open(uint32_t *bytes);
/* flips wait for the vertical blank -> 0, or -1 said */
int lv2win_vsync(void);
/* display buffer K: W x H pixels of 32 bits, its rows PITCH bytes apart, at OFFSET in the RSX's memory -> 0, or -1 said */
int lv2win_buffer(uint32_t k, uint32_t offset, uint32_t pitch, uint32_t w, uint32_t h);
/* the flip to display buffer K asked for -> 0, or -1 said */
int lv2win_flip(uint32_t k);
/* BYTES of main memory for a picture that the RSX can read -> its address, or 0 said: the
 * processor then scales into the display buffer */
uint32_t lv2win_picture(uint32_t bytes);
/* with the next flip, before it: W x H pixels of 32 bits, their rows without a gap, at PICTURE (in lv2win_picture's
 * memory) into the rectangle X Y WIDTH HEIGHT of the buffer flipped to, each pixel the nearest one. The RSX has read
 * them when the flip is done */
void lv2win_scale(uint32_t picture, uint32_t w, uint32_t h, const uint32_t rect[4]);
/* the same, reading A8R8G8B8 pixels directly from 64-byte-aligned local RSX VRAM at VRAM_OFF (stride PITCH bytes,
 * 64-byte aligned) starting at (SRC_X, SRC_Y) -> 0, or -1 if unaligned or out of range */
int lv2win_scale_local(uint32_t vram_off, uint32_t pitch, uint32_t src_x, uint32_t src_y,
		       uint32_t w, uint32_t h, const uint32_t rect[4]);
/* present W x H A8R8G8B8 pixels directly from 64-byte-aligned local RSX VRAM into the next display buffer and flip
 * (zero PPU readback) -> 0, or -1 if closed, unaligned, or out of range */
int32_t lv2win_present_local(uint32_t vram_off, uint32_t pitch, uint32_t src_x, uint32_t src_y,
			     uint32_t width, uint32_t height);
/* 1 once the flip asked last is done */
int lv2win_flipped(void);
/* bounded wait (~1 s) for RSX FIFO PUT == GET and any queued flip -> 0 idle, -1 timed out */
int lv2win_idle(void);
/* non-blocking atomic RSX context release via sys_rsx_context_free, for emergency/watchdog teardown */
void lv2rsx_emergency_close(void);
/* shared RSX host presenter hooks (XSPE_GPU=rsx on LV2): VRAM above the display buffers, a mapped IO region,
 * and FIFO submission on the same RSX context with a back-end semaphore wait */
uint32_t lv2rsx_host_vram(uint32_t *offset_out, uint32_t *bytes_out);
uint32_t lv2rsx_host_io(uint32_t *offset_out, uint32_t *bytes_out);
uint32_t lv2rsx_host_flip_gen(void);
int32_t lv2rsx_host_submit(const uint32_t *words, uint32_t count);

#endif
