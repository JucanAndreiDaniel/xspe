/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Shared-IR 3-way compare fold (tools/xcc/src/opt.lisp) and specialised clone function symbols
 * (tools/xcc/src/optinl.lisp, lstmt.lisp): ((x > y) - (x < y)) cmp 0 folds to a single compare on (x, y)
 * across signed/unsigned 32/64-bit widths, <=/>= forms, flipped sign, edge values (INT_MIN/MAX, 0/UINT_MAX),
 * clobbered-operand guards, and specialised higher-order clones. */
#include <stdint.h>

__attribute__((noinline))
int
cmp3_s32_gt(int a, int b)
{
	int d = (a > b) - (a < b);
	return d > 0;
}

__attribute__((noinline))
int
cmp3_s32_le(int a, int b)
{
	int d = (a > b) - (a < b);
	return d <= 0;
}

__attribute__((noinline))
int
cmp3_s32_lt(int a, int b)
{
	int d = (a > b) - (a < b);
	return d < 0;
}

__attribute__((noinline))
int
cmp3_s32_ge(int a, int b)
{
	int d = (a > b) - (a < b);
	return d >= 0;
}

__attribute__((noinline))
int
cmp3_s32_eq(int a, int b)
{
	int d = (a > b) - (a < b);
	return d == 0;
}

__attribute__((noinline))
int
cmp3_s32_ne(int a, int b)
{
	int d = (a > b) - (a < b);
	return d != 0;
}

__attribute__((noinline))
int
cmp3_u64_le(uint64_t a, uint64_t b)
{
	int d = (a > b) - (a < b);
	return d <= 0;
}

__attribute__((noinline))
int
cmp3_s64_flip_gt(int64_t a, int64_t b)
{
	int64_t d = (int64_t)((a < b) - (a > b));
	return d > 0;
}

__attribute__((noinline))
int
cmp3_le_form(int a, int b)
{
	int d = (a <= b) - (b <= a);
	return d < 0;
}

/* Soundness guard: a is overwritten between sub and compare against 0; must NOT use new a. */
__attribute__((noinline))
int
cmp3_clobber_guard(int a, int b)
{
	int d = (a > b) - (a < b);
	a = (b >> 1) + 10;
	return (d > 0) * 10 + (a > b);
}

/* Unsigned compare against 0 after 32-bit sub must NOT be confused with signed compare. */
__attribute__((noinline))
int
cmp3_unsigned_zext_guard(int a, int b)
{
	uint32_t d = (uint32_t)((a > b) - (a < b));
	return d > 1u;
}

static int
ord_i32(int a, int b)
{
	return (a > b) - (a < b);
}

/* Non-static function with indirect callr triggers clone specialisation (count_ord__spec0) rather than AST inline. */
uint64_t
count_ord(const int *v, int n, int (*cmp)(int, int))
{
	uint64_t acc = 0, fwd = 0, rev = 0;
	int i, j;

	for (i = 1; i < n; i++) {
		int c = cmp(v[i - 1], v[i]);
		if (c <= 0)
			fwd += (uint64_t)(i * 3 + 1);
		if (c > 0)
			rev ^= (uint64_t)(i * 7 + 5);
		if (c == 0)
			acc += 19u;
	}
	for (i = 0; i < n; i++) {
		for (j = i + 1; j < n; j++) {
			int c = cmp(v[i], v[j]);
			if (c < 0)
				acc += (uint64_t)(i + j + 1);
			else if (c > 0)
				acc ^= (uint64_t)((i + 1) * (j + 3));
			else
				acc += 11u;
		}
	}
	return acc ^ (fwd * 17u) ^ (rev * 23u);
}

static const int g_vals[8] = {
	-2147483647 - 1, -100, -1, 0, 1, 100, 2147483647, -5
};
static const uint64_t g_u64[6] = {
	0ull, 1ull, 0x7FFFFFFFFFFFFFFFull, 0x8000000000000000ull,
	0xFFFFFFFFFFFFFFFEull, 0xFFFFFFFFFFFFFFFFull
};

const int ncheck = 6;

uint64_t
check(int k)
{
	uint64_t acc = 0;
	int i, j;

	switch (k) {
	case 0:
		for (i = 0; i < 8; i++)
			for (j = 0; j < 8; j++) {
				int a = g_vals[i], b = g_vals[j];
				uint64_t m = (uint64_t)cmp3_s32_gt(a, b) |
					     ((uint64_t)cmp3_s32_le(a, b) << 1) |
					     ((uint64_t)cmp3_s32_lt(a, b) << 2) |
					     ((uint64_t)cmp3_s32_ge(a, b) << 3) |
					     ((uint64_t)cmp3_s32_eq(a, b) << 4) |
					     ((uint64_t)cmp3_s32_ne(a, b) << 5);
				acc = acc * 131u + m + 1u;
			}
		return acc;
	case 1:
		for (i = 0; i < 6; i++)
			for (j = 0; j < 6; j++)
				acc = acc * 37u + (uint64_t)cmp3_u64_le(g_u64[i], g_u64[j]) + 1u;
		return acc;
	case 2:
		for (i = 0; i < 6; i++)
			for (j = 0; j < 6; j++)
				acc = acc * 41u + (uint64_t)cmp3_s64_flip_gt((int64_t)g_u64[i], (int64_t)g_u64[j]) + 1u;
		return acc;
	case 3:
		for (i = 0; i < 8; i++)
			for (j = 0; j < 8; j++)
				acc = acc * 53u + (uint64_t)cmp3_le_form(g_vals[i], g_vals[j]) + 1u;
		return acc;
	case 4:
		for (i = 0; i < 8; i++)
			for (j = 0; j < 8; j++)
				acc = acc * 29u + (uint64_t)cmp3_clobber_guard(g_vals[i], g_vals[j]) +
				      (uint64_t)cmp3_unsigned_zext_guard(g_vals[i], g_vals[j]) * 100u;
		return acc;
	case 5:
		return count_ord(g_vals, 8, ord_i32) ^ 1u;
	}
	return 0;
}
