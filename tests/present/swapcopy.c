/* swapcopy.c - the presenter's swap_copy against a byte-by-byte reference: every SWAP from 0 to 9, every size
 * from 0 to 67 and a large one, every source alignment from 0 to 3; bytes past the last whole group untouched.
 * SPDX-License-Identifier: GPL-3.0-or-later */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "swapcopy.h"

enum { BIG = 4099, CANVAS = BIG + 16 };

static void reference(uint8_t *to, const uint8_t *from, uint32_t bytes, uint32_t swap)
{
	uint32_t i, k;
	if (swap < 2) {
		memcpy(to, from, bytes);
		return;
	}
	for (i = 0; i + swap <= bytes; i += swap)
		for (k = 0; k < swap; k++)
			to[i + k] = from[i + swap - 1 - k];
}

int main(void)
{
	static uint8_t src[CANVAS + 4], want[CANVAS], got[CANVAS];
	uint32_t i, swap, off, n;
	for (i = 0; i < sizeof src; i++)
		src[i] = (uint8_t)(i * 131u + 7u);
	for (swap = 0; swap < 10; swap++)
		for (off = 0; off < 4; off++)
			for (n = 0; n <= 68; n++) {
				uint32_t bytes = n == 68 ? BIG : n;
				memset(want, 0xAA, sizeof want);
				memset(got, 0xAA, sizeof got);
				reference(want, src + off, bytes, swap);
				swap_copy(got, src + off, bytes, swap);
				for (i = 0; i < CANVAS; i++)
					if (want[i] != got[i]) {
						printf("swap %u, %u bytes from offset %u: byte %u is %02X, the reference %02X\n", swap,
							bytes, off, i, got[i], want[i]);
						return 1;
					}
			}
	printf("swap_copy ok\n");
	return 0;
}
