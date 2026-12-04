/* ctil's bounds and its value word: build options, one place.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Every container of objects has a fixed upper bound, a macro here that CMake may set (-DCTIL_MAX_CONS=...):
 * reaching it is an error naming the kind, the macro, its value and the count asked for. The value word's
 * tags and immediate ranges are here too, so that a change of range is this file alone (value.h's encode
 * and decode follow the macros; their round trip is proved by ucas, see value.h).
 */
#ifndef CTIL_CONFIG_H
#define CTIL_CONFIG_H

/* ---- the value word: uint32_t, its top two bits a tag ---- */
#define CTIL_TAG_SHIFT 30
#define CTIL_PAYLOAD_MASK 0x3FFFFFFFu
#define CTIL_TAG_HANDLE 0u /* 00: a handle, the index of an object; the word 0 is NIL and the invalid handle */
#define CTIL_TAG_POS 1u    /* 01: an integer immediate, CTIL_IMM_POS_MIN .. CTIL_IMM_POS_MAX */
#define CTIL_TAG_NEG 2u    /* 10: an integer immediate, CTIL_IMM_NEG_MIN .. -1 */
#define CTIL_TAG_HIGH 3u   /* 11: a u32 immediate, CTIL_IMM_HIGH_MIN .. CTIL_IMM_HIGH_MAX */
/* Liz's ranges: 01 covers 0 .. 2^30-1, 10 covers -2^30 .. -1, 11 the rest up to 2^31-1; every other integer
 * (below -2^30, from 2^31) is a bignum */
#define CTIL_IMM_POS_MIN 0LL
#define CTIL_IMM_POS_MAX 0x3FFFFFFFLL   /* 2^30 - 1 */
#define CTIL_IMM_NEG_MIN (-0x40000000LL) /* -2^30 */
#define CTIL_IMM_HIGH_MIN 0x40000000LL   /* 2^30: the 01 range's end */
#define CTIL_IMM_HIGH_MAX 0x7FFFFFFFLL   /* 2^31 - 1 */

/* ---- the containers' bounds (objects of each kind alive at once) ---- */
#ifndef CTIL_MAX_CONS
#define CTIL_MAX_CONS (1u << 25)
#endif
#ifndef CTIL_MAX_SYMBOLS
#define CTIL_MAX_SYMBOLS (1u << 20)
#endif
#ifndef CTIL_MAX_BIGNUMS
#define CTIL_MAX_BIGNUMS (1u << 18)
#endif
#ifndef CTIL_MAX_FLOATS
#define CTIL_MAX_FLOATS (1u << 16)
#endif
#ifndef CTIL_MAX_STRINGS
#define CTIL_MAX_STRINGS (1u << 20)
#endif
#ifndef CTIL_MAX_STRING_BYTES
#define CTIL_MAX_STRING_BYTES (1u << 26)
#endif
#ifndef CTIL_MAX_CLOSURES
#define CTIL_MAX_CLOSURES (1u << 18)
#endif
#ifndef CTIL_MAX_VECTORS
#define CTIL_MAX_VECTORS (1u << 14)
#endif
#ifndef CTIL_MAX_STRUCTS
#define CTIL_MAX_STRUCTS (1u << 18)
#endif
#ifndef CTIL_MAX_VALUE_SLOTS
#define CTIL_MAX_VALUE_SLOTS (1u << 22)
#endif
#ifndef CTIL_MAX_HASHES
#define CTIL_MAX_HASHES (1u << 12)
#endif
#ifndef CTIL_MAX_HASH_SLOTS
#define CTIL_MAX_HASH_SLOTS (1u << 22)
#endif
#ifndef CTIL_MAX_FRAME_SLOTS
#define CTIL_MAX_FRAME_SLOTS (1u << 21)
#endif

#endif
