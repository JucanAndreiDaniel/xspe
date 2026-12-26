/* SPDX-License-Identifier: GPL-3.0-or-later */
/* 8-bit and 16-bit atomics (exchange, add, or, compare-exchange) inside loops
 * with 8 to 16 live integer values (Issue #5305): verifies sub-word atomic
 * emitters draw scratch registers from the register map (rec-temp) without
 * clobbering borrowed extra aliases (such as a7/x17 on RV64) or adjacent
 * sub-word lanes in memory. */
#include <stdint.h>

static uint8_t g_b[8];
static uint16_t g_h[4];

#define DO_ATOM_8(op, p, i) \
	((op) == 0 ? (uint64_t)__atomic_exchange_n((p), (uint8_t)((i) * 13u + 5u), __ATOMIC_ACQ_REL) : \
	 (op) == 1 ? (uint64_t)__atomic_fetch_add((p), (uint8_t)((i) * 3u + 1u), __ATOMIC_ACQ_REL) : \
	 (op) == 2 ? (uint64_t)__atomic_fetch_or((p), (uint8_t)(1u << ((i) & 7u)), __ATOMIC_ACQ_REL) : \
	 ({ uint8_t _e = *(p); \
	    uint8_t _w = (uint8_t)(_e + (uint8_t)((i) * 5u + 3u)); \
	    (void)__atomic_compare_exchange_n((p), &_e, _w, 0, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED); \
	    (uint64_t)_e; }))

#define DO_ATOM_16(op, p, i) \
	((op) == 0 ? (uint64_t)__atomic_exchange_n((p), (uint16_t)((i) * 257u + 19u), __ATOMIC_ACQ_REL) : \
	 (op) == 1 ? (uint64_t)__atomic_fetch_add((p), (uint16_t)((i) * 17u + 3u), __ATOMIC_ACQ_REL) : \
	 (op) == 2 ? (uint64_t)__atomic_fetch_or((p), (uint16_t)(1u << ((i) & 15u)), __ATOMIC_ACQ_REL) : \
	 ({ uint16_t _e = *(p); \
	    uint16_t _w = (uint16_t)(_e + (uint16_t)((i) * 29u + 7u)); \
	    (void)__atomic_compare_exchange_n((p), &_e, _w, 0, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED); \
	    (uint64_t)_e; }))

/* 8 live values */
__attribute__((noinline))
static uint64_t
loop8_b(uint8_t *p, int op, uint64_t n)
{
	uint64_t v0 = 11, v1 = 23, v2 = 37, v3 = 53, v4 = 71, v5 = 89, v6 = 101, v7 = 131;
	uint64_t i;
	for (i = 0; i < n; i++) {
		v0 += DO_ATOM_8(op, p, i);
		v1 += v2; v2 += v3; v3 += v4; v4 += v5; v5 += v6; v6 += v7; v7 += v0;
	}
	return v0 + v1 * 3 + v2 * 5 + v3 * 7 + v4 * 11 + v5 * 13 + v6 * 17 + v7 * 19;
}

__attribute__((noinline))
static uint64_t
loop8_h(uint16_t *p, int op, uint64_t n)
{
	uint64_t v0 = 11, v1 = 23, v2 = 37, v3 = 53, v4 = 71, v5 = 89, v6 = 101, v7 = 131;
	uint64_t i;
	for (i = 0; i < n; i++) {
		v0 += DO_ATOM_16(op, p, i);
		v1 += v2; v2 += v3; v3 += v4; v4 += v5; v5 += v6; v6 += v7; v7 += v0;
	}
	return v0 + v1 * 3 + v2 * 5 + v3 * 7 + v4 * 11 + v5 * 13 + v6 * 17 + v7 * 19;
}

/* 10 live values (triggers a7/x17 segfault on unpatched RV64) */
__attribute__((noinline))
static uint64_t
loop10_b(uint8_t *p, int op, uint64_t n)
{
	uint64_t v0 = 11, v1 = 23, v2 = 37, v3 = 53, v4 = 71;
	uint64_t v5 = 89, v6 = 101, v7 = 131, v8 = 149, v9 = 173;
	uint64_t i;
	for (i = 0; i < n; i++) {
		v0 += DO_ATOM_8(op, p, i);
		v1 += v2; v2 += v3; v3 += v4; v4 += v5;
		v5 += v6; v6 += v7; v7 += v8; v8 += v9; v9 += v0;
	}
	return v0 + v1 * 3 + v2 * 5 + v3 * 7 + v4 * 11 +
	       v5 * 13 + v6 * 17 + v7 * 19 + v8 * 23 + v9 * 29;
}

__attribute__((noinline))
static uint64_t
loop10_h(uint16_t *p, int op, uint64_t n)
{
	uint64_t v0 = 11, v1 = 23, v2 = 37, v3 = 53, v4 = 71;
	uint64_t v5 = 89, v6 = 101, v7 = 131, v8 = 149, v9 = 173;
	uint64_t i;
	for (i = 0; i < n; i++) {
		v0 += DO_ATOM_16(op, p, i);
		v1 += v2; v2 += v3; v3 += v4; v4 += v5;
		v5 += v6; v6 += v7; v7 += v8; v8 += v9; v9 += v0;
	}
	return v0 + v1 * 3 + v2 * 5 + v3 * 7 + v4 * 11 +
	       v5 * 13 + v6 * 17 + v7 * 19 + v8 * 23 + v9 * 29;
}

/* 12 live values (triggers wrong values on unpatched RV64) */
__attribute__((noinline))
static uint64_t
loop12_b(uint8_t *p, int op, uint64_t n)
{
	uint64_t v0 = 11, v1 = 23, v2 = 37, v3 = 53, v4 = 71, v5 = 89;
	uint64_t v6 = 101, v7 = 131, v8 = 149, v9 = 173, v10 = 197, v11 = 223;
	uint64_t i;
	for (i = 0; i < n; i++) {
		v0 += DO_ATOM_8(op, p, i);
		v1 += v2; v2 += v3; v3 += v4; v4 += v5; v5 += v6;
		v6 += v7; v7 += v8; v8 += v9; v9 += v10; v10 += v11; v11 += v0;
	}
	return v0 + v1 * 3 + v2 * 5 + v3 * 7 + v4 * 11 + v5 * 13 +
	       v6 * 17 + v7 * 19 + v8 * 23 + v9 * 29 + v10 * 31 + v11 * 37;
}

__attribute__((noinline))
static uint64_t
loop12_h(uint16_t *p, int op, uint64_t n)
{
	uint64_t v0 = 11, v1 = 23, v2 = 37, v3 = 53, v4 = 71, v5 = 89;
	uint64_t v6 = 101, v7 = 131, v8 = 149, v9 = 173, v10 = 197, v11 = 223;
	uint64_t i;
	for (i = 0; i < n; i++) {
		v0 += DO_ATOM_16(op, p, i);
		v1 += v2; v2 += v3; v3 += v4; v4 += v5; v5 += v6;
		v6 += v7; v7 += v8; v8 += v9; v9 += v10; v10 += v11; v11 += v0;
	}
	return v0 + v1 * 3 + v2 * 5 + v3 * 7 + v4 * 11 + v5 * 13 +
	       v6 * 17 + v7 * 19 + v8 * 23 + v9 * 29 + v10 * 31 + v11 * 37;
}

/* 16 live values */
__attribute__((noinline))
static uint64_t
loop16_b(uint8_t *p, int op, uint64_t n)
{
	uint64_t v0 = 11, v1 = 23, v2 = 37, v3 = 53, v4 = 71, v5 = 89, v6 = 101, v7 = 131;
	uint64_t v8 = 149, v9 = 173, v10 = 197, v11 = 223, v12 = 251, v13 = 277, v14 = 307, v15 = 331;
	uint64_t i;
	for (i = 0; i < n; i++) {
		v0 += DO_ATOM_8(op, p, i);
		v1 += v2; v2 += v3; v3 += v4; v4 += v5; v5 += v6; v6 += v7; v7 += v8;
		v8 += v9; v9 += v10; v10 += v11; v11 += v12; v12 += v13; v13 += v14; v14 += v15; v15 += v0;
	}
	return v0 + v1 * 3 + v2 * 5 + v3 * 7 + v4 * 11 + v5 * 13 + v6 * 17 + v7 * 19 +
	       v8 * 23 + v9 * 29 + v10 * 31 + v11 * 37 + v12 * 41 + v13 * 43 + v14 * 47 + v15 * 53;
}

__attribute__((noinline))
static uint64_t
loop16_h(uint16_t *p, int op, uint64_t n)
{
	uint64_t v0 = 11, v1 = 23, v2 = 37, v3 = 53, v4 = 71, v5 = 89, v6 = 101, v7 = 131;
	uint64_t v8 = 149, v9 = 173, v10 = 197, v11 = 223, v12 = 251, v13 = 277, v14 = 307, v15 = 331;
	uint64_t i;
	for (i = 0; i < n; i++) {
		v0 += DO_ATOM_16(op, p, i);
		v1 += v2; v2 += v3; v3 += v4; v4 += v5; v5 += v6; v6 += v7; v7 += v8;
		v8 += v9; v9 += v10; v10 += v11; v11 += v12; v12 += v13; v13 += v14; v14 += v15; v15 += v0;
	}
	return v0 + v1 * 3 + v2 * 5 + v3 * 7 + v4 * 11 + v5 * 13 + v6 * 17 + v7 * 19 +
	       v8 * 23 + v9 * 29 + v10 * 31 + v11 * 37 + v12 * 41 + v13 * 43 + v14 * 47 + v15 * 53;
}

static uint64_t
mix_b(int live_kind)
{
	uint64_t acc = 0;
	int op, lane;
	for (op = 0; op < 4; op++) {
		for (lane = 0; lane < 4; lane++) {
			int j;
			for (j = 0; j < 8; j++)
				g_b[j] = (uint8_t)(0xA0u + (unsigned)j);
			g_b[lane] = (uint8_t)(0x11u + (unsigned)(op * 7 + lane));
			uint64_t r = live_kind == 0 ? loop8_b(&g_b[lane], op, 16) :
				     live_kind == 1 ? loop10_b(&g_b[lane], op, 16) :
				     live_kind == 2 ? loop12_b(&g_b[lane], op, 16) :
						      loop16_b(&g_b[lane], op, 16);
			acc = acc * 131u + r + g_b[0] + ((uint64_t)g_b[1] << 8) +
			      ((uint64_t)g_b[2] << 16) + ((uint64_t)g_b[3] << 24);
		}
	}
	return acc;
}

static uint64_t
mix_h(int live_kind)
{
	uint64_t acc = 0;
	int op, lane;
	for (op = 0; op < 4; op++) {
		for (lane = 0; lane < 2; lane++) {
			g_h[0] = 0xAA01u;
			g_h[1] = 0xBB02u;
			g_h[2] = 0xCC03u;
			g_h[3] = 0xDD04u;
			g_h[lane] = (uint16_t)(0x1230u + (unsigned)(op * 19 + lane));
			uint64_t r = live_kind == 0 ? loop8_h(&g_h[lane], op, 16) :
				     live_kind == 1 ? loop10_h(&g_h[lane], op, 16) :
				     live_kind == 2 ? loop12_h(&g_h[lane], op, 16) :
						      loop16_h(&g_h[lane], op, 16);
			acc = acc * 131u + r + g_h[0] + ((uint64_t)g_h[1] << 16);
		}
	}
	return acc;
}

const int ncheck = 8;

uint64_t
check(int k)
{
	if (k < 4)
		return mix_b(k);
	return mix_h(k - 4);
}
