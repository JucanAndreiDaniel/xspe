/* ctil's value word: a uint32_t whose top bit is a tag (config.h): 0 a handle, 1 an integer immediate.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The integers from CTIL_IMM_MIN to CTIL_IMM_MAX (0 .. 2^31-1) are immediates, the word their value with the
 * top bit set; the others (negative, or from 2^31) go to the bignum container. ctil_imm_encode and
 * ctil_imm_decode are each other's inverse: decode(encode(V)) = V for every V in the range, and
 * encode(decode(W)) = W for every word W with the top bit set, proved by ucas (SAT, every 32-bit input), as are
 * the edges: 0 and 2^31-1 are the words 80000000 and FFFFFFFF, and -1 and 2^31 do not fit.
 */
#ifndef CTIL_VALUE_H
#define CTIL_VALUE_H

#include <stdint.h>

#include "config.h"

/* W is an integer immediate (else a handle) */
static inline int ctil_is_imm(uint32_t w) { return (w & CTIL_IMM_BIT) != 0; }

/* V is an integer immediate */
static inline int ctil_imm_fits(int64_t v) { return v >= CTIL_IMM_MIN && v <= CTIL_IMM_MAX; }

/* the word of V, which fits */
static inline uint32_t ctil_imm_encode(int64_t v) { return CTIL_IMM_BIT | (uint32_t)(v - CTIL_IMM_MIN); }

/* the integer of W, an immediate */
static inline int64_t ctil_imm_decode(uint32_t w) { return (int64_t)(w & CTIL_HANDLE_MASK) + CTIL_IMM_MIN; }

#endif
