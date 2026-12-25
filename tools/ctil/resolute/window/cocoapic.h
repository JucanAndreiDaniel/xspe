/* SPDX-License-Identifier: GPL-3.0-or-later
 * Packed BGRA rows at the window ABI, aligned rows in an IOSurface. */
#ifndef CTIL_COCOAPIC_H
#define CTIL_COCOAPIC_H

#include <stdint.h>
#include <string.h>

/* width is at most 16384. A zero alignment means no restriction. */
static inline size_t cocoa_stride(uint32_t width, size_t alignment)
{
	size_t row = (size_t)width * 4;
	return row && alignment ? ((row - 1) / alignment + 1) * alignment : row;
}

static inline void cocoa_copy_rows(void *dst, size_t stride, const void *src, size_t row, uint32_t height)
{
	for (uint32_t y = 0; y < height; y++)
		memcpy((uint8_t *)dst + y * stride, (const uint8_t *)src + y * row, row);
}
#endif
