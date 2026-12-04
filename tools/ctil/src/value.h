/* ctil's value word: a uint32_t whose top two bits are a tag (config.h): a handle, or an integer immediate.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The integers from CTIL_IMM_NEG_MIN to CTIL_IMM_HIGH_MAX are immediates; the others go to the bignum
 * container. ctil_imm_encode and ctil_imm_decode are each other's inverse: for every value V in the range,
 * decode(encode(V)) = V, and for every word W whose tag is not a handle's, encode(decode(W)) = W, proved by
 * ucas (SAT, every input of the 32-bit types), as are the edges: -2^30-1 and 2^31 do not fit; -2^30, -1, 0,
 * 2^30-1, 2^30 and 2^31-1 are the words 80000000, BFFFFFFF, 40000000, 7FFFFFFF, C0000000 and FFFFFFFF.
 */
#ifndef CTIL_VALUE_H
#define CTIL_VALUE_H

#include <stdint.h>

#include "config.h"

static inline unsigned ctil_tag(uint32_t w) { return w >> CTIL_TAG_SHIFT; }

/* V is an integer immediate */
static inline int ctil_imm_fits(int64_t v) { return v >= CTIL_IMM_NEG_MIN && v <= CTIL_IMM_HIGH_MAX; }

/* the word of V, which fits */
static inline uint32_t ctil_imm_encode(int64_t v)
{
	if (v >= CTIL_IMM_POS_MIN && v <= CTIL_IMM_POS_MAX)
		return (CTIL_TAG_POS << CTIL_TAG_SHIFT) | (uint32_t)v;
	if (v < 0)
		return (CTIL_TAG_NEG << CTIL_TAG_SHIFT) | (uint32_t)(v - CTIL_IMM_NEG_MIN);
	return (CTIL_TAG_HIGH << CTIL_TAG_SHIFT) | (uint32_t)(v - CTIL_IMM_HIGH_MIN);
}

/* the integer of W, an immediate (its tag not a handle's) */
static inline int64_t ctil_imm_decode(uint32_t w)
{
	uint32_t p = w & CTIL_PAYLOAD_MASK;
	switch (ctil_tag(w)) {
	case CTIL_TAG_POS:
		return (int64_t)p + CTIL_IMM_POS_MIN;
	case CTIL_TAG_NEG:
		return (int64_t)p + CTIL_IMM_NEG_MIN;
	default:
		return (int64_t)p + CTIL_IMM_HIGH_MIN;
	}
}

#endif
