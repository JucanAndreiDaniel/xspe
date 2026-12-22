/* guestput.h - a draw's index and vertex arrays from guest memory into a presenter's upload buffer, a call an array.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Each host's upload buffer is its own: UP(OFFSET, BYTES) is its host address, NULL when they do not fit
 * (vulkan/present.c, metal/guest.c). Included after unix.h, whose guest memory it reads. */
#ifndef CTIL_GUESTPUT_H
#define CTIL_GUESTPUT_H

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "swapcopy.h"

typedef uint8_t *(*guest_put_up)(uint32_t offset, uint32_t bytes);

/* COUNT indices of guest memory at EA, big-endian, 4 bytes each when WIDE else 2, at OFFSET as u32, RESTART_INDEX as
   all ones when RESTART -> the largest other index but all ones (0 for none), 0xFFFFFFFF when they do not fit */
static inline uint32_t guest_put_indices(guest_put_up up, uint32_t offset, uint32_t ea, uint32_t count, uint32_t wide,
	uint32_t restart, uint32_t restart_index)
{
	uint32_t size = wide ? 4 : 2, largest = 0, k;
	const uint8_t *s;
	uint8_t *q;
	if ((uint64_t)count * 4 > 0xFFFFFFFFull || (uint64_t)ea + (uint64_t)count * size > 0x100000000ull)
		return 0xFFFFFFFFu;
	q = up(offset, count * 4);
	if (!q)
		return 0xFFFFFFFFu;
	s = CTIL_N(mem_span)(ea, count * size);
	for (k = 0; k < count; k++) {
		uint32_t i;
		if (__builtin_expect(s != NULL, 1)) {
			i = wide ? (uint32_t)s[0] << 24 | (uint32_t)s[1] << 16 | (uint32_t)s[2] << 8 | s[3]
				 : (uint32_t)s[0] << 8 | s[1];
			s += size;
		} else {
			uint32_t at = ea + k * size;
			i = wide ? CTIL_N(host_mem_read32)(at) : CTIL_N(host_mem_read16)(at);
		}
		if (restart && i == restart_index)
			i = 0xFFFFFFFFu;
		else if (i != 0xFFFFFFFFu && i > largest)
			largest = i;
		memcpy(q + 4 * (size_t)k, &i, 4);
	}
	return largest;
}

/* QUAD_COUNT sequential quad-list quads from vertex FIRST expanded into 6 * QUAD_COUNT u32 triangle-list indices
   (0, 1, 2, 0, 2, 3 per quad) at OFFSET -> 0, or -1 when they do not fit */
static inline int32_t guest_put_quad_indices(guest_put_up up, uint32_t offset, uint32_t quad_count, uint32_t first)
{
	uint8_t *q;
	uint32_t *out;
	uint32_t i;
	if ((uint64_t)quad_count * 24ull > 0xFFFFFFFFull)
		return -1;
	q = up(offset, quad_count * 24u);
	if (!q)
		return -1;
	out = (uint32_t *)q;
	for (i = 0; i < quad_count; i++) {
		uint32_t b = first + i * 4u;
		out[0] = b;
		out[1] = b + 1u;
		out[2] = b + 2u;
		out[3] = b;
		out[4] = b + 2u;
		out[5] = b + 3u;
		out += 6;
	}
	return 0;
}

/* COUNT elements of BYTES of guest memory, STRIDE apart from EA, STEP apart from OFFSET, every SWAP bytes reversed */
static inline void guest_put_strided(guest_put_up up, uint32_t offset, uint32_t ea, uint32_t count, uint32_t stride,
	uint32_t bytes, uint32_t step, uint32_t swap)
{
	uint64_t span = count ? (uint64_t)(count - 1) * step + bytes : 0, from = count ? (uint64_t)(count - 1) * stride + bytes : 0;
	uint8_t *q, *src;
	if (count == 0 || span > 0xFFFFFFFFull || (uint64_t)ea + from > 0x100000000ull)
		return;
	q = up(offset, (uint32_t)span);
	if (!q)
		return;
	src = from <= 0xFFFFFFFFull ? CTIL_N(mem_span)(ea, (uint32_t)from) : NULL;
	if (__builtin_expect(src != NULL, 1)) {
		swap_copy_strided(q, src, count, bytes, stride, step, swap);
		return;
	}
	{
		uint8_t stack[256];
		uint8_t *tmp = bytes <= sizeof stack ? stack : malloc(bytes);
		uint32_t k;
		if (!tmp)
			return;
		for (k = 0; k < count; k++) {
			uint32_t src_ea = (uint32_t)(ea + (uint64_t)k * stride);
			uint8_t *dst = q + (size_t)k * step;
			if (swap <= 1) {
				CTIL_N(mem_copy_from)(dst, src_ea, bytes);
			} else {
				const uint8_t *sp = CTIL_N(mem_span)(src_ea, bytes);
				if (sp) {
					swap_copy(dst, sp, bytes, swap);
				} else {
					CTIL_N(mem_copy_from)(tmp, src_ea, bytes);
					swap_copy(dst, tmp, bytes, swap);
				}
			}
		}
		if (tmp != stack)
			free(tmp);
	}
}

#endif
