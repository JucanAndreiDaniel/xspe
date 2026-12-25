/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Per-function extra GPR alias expansion and partial suspension (src/rec/aot.lisp, tools/cbcaot/fpreg.lisp):
 * 11-variable call-free loops that borrow extra scratch slots, partial suspension around div/rem, ftoi/ftou,
 * 64-bit atomics, narrow comparisons and 3-temp shifts/add64, and call/callr profitability gating. */
#include <stdint.h>

static uint64_t g_arr[16] = {
	11, 23, 37, 53, 71, 89, 101, 131,
	149, 173, 197, 223, 251, 277, 307, 331
};
static double g_flt[8] = {1.25, -3.5, 7.75, 13.125, -19.5, 29.25, 41.75, 53.5};
static uint64_t g_atom = 17;

/* Call-free 11-live-variable hot loop: exercises extra alias slots e=4 (RSI) and e=5 (RDX) on x86-64. */
__attribute__((noinline))
static uint64_t
loop11_pure(const uint64_t *p, int n)
{
	uint64_t a0 = p[0], a1 = p[1], a2 = p[2], a3 = p[3];
	uint64_t a4 = p[4], a5 = p[5], a6 = p[6], a7 = p[7];
	uint64_t a8 = p[8], a9 = p[9], a10 = p[10];
	int i;

	for (i = 0; i < n; i++) {
		uint64_t v = p[i & 15];
		a0 += a1 ^ v;
		a1 += a2 + 3;
		a2 ^= a3 + a0;
		a3 += a4 ^ 7;
		a4 += a5 + a2;
		a5 ^= a6 + 11;
		a6 += a7 ^ a4;
		a7 += a8 + 13;
		a8 ^= a9 + a6;
		a9 += a10 ^ 17;
		a10 += a0 + a8;
	}
	return a0 + a1 * 3 + a2 * 5 + a3 * 7 + a4 * 11 + a5 * 13 +
	       a6 * 17 + a7 * 19 + a8 * 23 + a9 * 29 + a10 * 31;
}

/* 11-live-variable loop with signed/unsigned div and rem (need=4 partial suspension). */
__attribute__((noinline))
static uint64_t
loop11_divrem(const uint64_t *p, int n)
{
	uint64_t a0 = p[0], a1 = p[1], a2 = p[2], a3 = p[3];
	uint64_t a4 = p[4], a5 = p[5], a6 = p[6], a7 = p[7];
	uint64_t a8 = p[8], a9 = p[9];
	int64_t s = -91;
	int i;

	for (i = 0; i < n; i++) {
		uint64_t d = (p[i & 15] & 31) + 3;
		uint64_t q = a0 / d;
		uint64_t r = a1 % d;
		int64_t sq = s / (int64_t)d;
		int64_t sr = s % (int64_t)d;
		a0 += a2 + q;
		a1 += a3 + r;
		a2 ^= a4 + (uint64_t)sq;
		a3 += a5 + (uint64_t)sr;
		a4 += a6 + 5;
		a5 ^= a7 + a0;
		a6 += a8 + 7;
		a7 += a9 + a2;
		a8 ^= a0 + 11;
		a9 += a1 + a4;
		s = (int64_t)(a3 - a5) | 1;
	}
	return a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8 + a9 + (uint64_t)s;
}

/* 11-live-variable loop with ftoi/ftou and live Frame-FP values (need=4 suspension + FP coherency). */
__attribute__((noinline))
static uint64_t
loop11_ftoi(const uint64_t *p, const double *fp, int n)
{
	uint64_t a0 = p[0], a1 = p[1], a2 = p[2], a3 = p[3];
	uint64_t a4 = p[4], a5 = p[5], a6 = p[6], a7 = p[7];
	uint64_t a8 = p[8], a9 = p[9];
	double d0 = fp[0], d1 = fp[1], d2 = fp[2];
	int i;

	for (i = 0; i < n; i++) {
		d0 = d0 + fp[i & 7] * 0.25;
		d1 = d1 * 0.5 + d2;
		d2 = d2 + 1.5;
		int64_t si = (int64_t)d0;
		uint64_t ui = (uint64_t)(d2 * 4.0);
		a0 += a1 + (uint64_t)si;
		a1 += a2 + ui;
		a2 ^= a3 + a0;
		a3 += a4 + 9;
		a4 += a5 + a1;
		a5 ^= a6 + 13;
		a6 += a7 + a3;
		a7 += a8 + 17;
		a8 ^= a9 + a5;
		a9 += a0 + (uint64_t)(int64_t)d1;
	}
	return a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8 + a9;
}

/* 11-live-variable loop with 64-bit atomic CAS and fetch-add (need=4 inside rec-aot-own). */
__attribute__((noinline))
static uint64_t
loop11_atomic(uint64_t *slot, const uint64_t *p, int n)
{
	uint64_t a0 = p[0], a1 = p[1], a2 = p[2], a3 = p[3];
	uint64_t a4 = p[4], a5 = p[5], a6 = p[6], a7 = p[7];
	uint64_t a8 = p[8], a9 = p[9];
	int i;

	for (i = 0; i < n; i++) {
		uint64_t exp = *slot;
		uint64_t want = exp + (p[i & 15] & 7) + 1;
		__atomic_compare_exchange_n(slot, &exp, want, 0, __ATOMIC_SEQ_CST, __ATOMIC_RELAXED);
		uint64_t prev = __atomic_fetch_add(slot, 3, __ATOMIC_SEQ_CST);
		a0 += a1 ^ prev;
		a1 += a2 + exp;
		a2 ^= a3 + a0;
		a3 += a4 + 5;
		a4 += a5 + a1;
		a5 ^= a6 + 7;
		a6 += a7 + a3;
		a7 += a8 + 11;
		a8 ^= a9 + a5;
		a9 += a0 + a7;
	}
	return a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8 + a9 + *slot;
}

/* 11-live-variable loop with 8-bit/16-bit comparisons and variable shifts (need=3/4 suspension). */
__attribute__((noinline))
static uint64_t
loop11_narrow_shift(const uint64_t *p, int n)
{
	uint64_t a0 = p[0], a1 = p[1], a2 = p[2], a3 = p[3];
	uint64_t a4 = p[4], a5 = p[5], a6 = p[6], a7 = p[7];
	uint64_t a8 = p[8], a9 = p[9];
	int i;

	for (i = 0; i < n; i++) {
		int8_t b0 = (int8_t)(a0 + (uint64_t)i);
		int8_t b1 = (int8_t)(a1 - (uint64_t)i);
		uint16_t h0 = (uint16_t)a2;
		uint16_t h1 = (uint16_t)a3;
		unsigned sh = (unsigned)(a4 & 7) + 1;
		if (b0 < b1)
			a0 += (a5 << sh) ^ (a6 >> sh);
		if (h0 >= h1)
			a1 += (a7 << sh) + (a8 >> sh);
		a2 += a3 + 1;
		a3 ^= a4 + a0;
		a4 += a5 + 3;
		a5 += a6 + a1;
		a6 ^= a7 + 5;
		a7 += a8 + a2;
		a8 += a9 + 7;
		a9 ^= a0 + a3;
	}
	return a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8 + a9;
}

__attribute__((noinline))
static uint64_t
leaf_cb(uint64_t x, uint64_t y)
{
	return (x * 131u) ^ (y + 17u);
}

/* Indirect callr inside a hot loop with cold outer callee-saved locals live across the loop. */
__attribute__((noinline))
static uint64_t
loop_callr(const uint64_t *p, int n, uint64_t (*fn)(uint64_t, uint64_t))
{
	uint64_t c0 = p[0] + 1, c1 = p[1] + 2, c2 = p[2] + 3;
	uint64_t c3 = p[3] + 4, c4 = p[4] + 5, c5 = p[5] + 6, c6 = p[6] + 7;
	uint64_t acc = 0;
	int i;

	for (i = 0; i < n; i++)
		acc += fn(p[i & 15], acc ^ (uint64_t)i);
	return acc + c0 + c1 * 3 + c2 * 5 + c3 * 7 + c4 * 11 + c5 * 13 + c6 * 17;
}

/* Nested loop with direct call in inner loop and outer-loop callee-saved counters. */
__attribute__((noinline))
static uint64_t
loop_nested_call(const uint64_t *p, int outer, int inner)
{
	uint64_t sum = 0, tag = p[7] ^ 0x55aa55aau;
	int o, j;

	for (o = 0; o < outer; o++) {
		for (j = 0; j < inner; j++)
			sum += leaf_cb(p[(o + j) & 15], sum + (uint64_t)j);
		tag = (tag * 33u) ^ sum;
	}
	return sum ^ tag;
}

const int ncheck = 7;

uint64_t
check(int k)
{
	switch (k) {
	case 0: return loop11_pure(g_arr, 64);
	case 1: return loop11_divrem(g_arr, 48);
	case 2: return loop11_ftoi(g_arr, g_flt, 48);
	case 3: g_atom = 17; return loop11_atomic(&g_atom, g_arr, 32);
	case 4: return loop11_narrow_shift(g_arr, 48);
	case 5: return loop_callr(g_arr, 32, leaf_cb);
	case 6: return loop_nested_call(g_arr, 6, 8);
	}
	return 0;
}
