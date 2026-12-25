/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Regression test for #5101: idiom-sym-copy must not treat sext8 of a loaded byte as
 * value-preserving for sum-u8-idx or zext8/sext8 of ld32 as value-preserving for copy-u32-idx.
 * Covers both top-tested (for) and bottom-tested (do-while) loops across int/long/unsigned long
 * accumulators, int/size_t indices, and positive controls (signed-char copy, u8 sum, strlen). */
#include <stddef.h>
#include <stdint.h>

/* ---- 1. Signed-byte sums (top-tested and bottom-tested; must NOT sum unsigned) ---- */

__attribute__((noinline))
static int
sum_s8_int_i(const signed char *p, int n)
{
	int r = 0;
	for (int i = 0; i < n; i++)
		r += p[i];
	return r;
}

__attribute__((noinline))
static int
sum_s8_int_dw(const signed char *p, int n)
{
	int r = 0, i = 0;
	if (n <= 0)
		return 0;
	do {
		r += p[i];
		i++;
	} while (i < n);
	return r;
}

__attribute__((noinline))
static long
sum_s8_long_sz(const signed char *p, size_t n)
{
	long r = 0;
	for (size_t i = 0; i < n; i++)
		r += p[i];
	return r;
}

__attribute__((noinline))
static long
sum_s8_long_dw(const signed char *p, size_t n)
{
	long r = 0;
	size_t i = 0;
	if (n == 0)
		return 0;
	do {
		r += p[i];
		i++;
	} while (i < n);
	return r;
}

__attribute__((noinline))
static unsigned long
sum_s8_ulong_i(const signed char *p, int n)
{
	unsigned long r = 0;
	for (int i = 0; i < n; i++)
		r += (unsigned long)(long)p[i];
	return r;
}

__attribute__((noinline))
static unsigned long
sum_s8_u32cast_sz(const signed char *p, size_t n)
{
	unsigned long r = 0;
	for (size_t i = 0; i < n; i++)
		r += (uint32_t)(int)p[i];
	return r;
}

/* ---- 2. Narrowed 32-bit word copies (top-tested and bottom-tested; must truncate) ---- */

__attribute__((noinline))
static void
copy_u32_via_u8_i(unsigned *d, const unsigned *s, int n)
{
	for (int i = 0; i < n; i++)
		d[i] = (unsigned char)s[i];
}

__attribute__((noinline))
static void
copy_u32_via_u8_dw(unsigned *d, const unsigned *s, int n)
{
	int i = 0;
	if (n <= 0)
		return;
	do {
		d[i] = (unsigned char)s[i];
		i++;
	} while (i < n);
}

__attribute__((noinline))
static void
copy_u32_via_s8_sz(unsigned *d, const unsigned *s, size_t n)
{
	for (size_t i = 0; i < n; i++)
		d[i] = (unsigned)(signed char)s[i];
}

__attribute__((noinline))
static void
copy_u32_via_s8_dw(unsigned *d, const unsigned *s, size_t n)
{
	size_t i = 0;
	if (n == 0)
		return;
	do {
		d[i] = (unsigned)(signed char)s[i];
		i++;
	} while (i < n);
}

/* ---- 3. Positive controls: u8 sum, signed-char byte copy, and signed-char strlen ---- */

__attribute__((noinline))
static unsigned long
sum_u8_ctrl(const unsigned char *p, size_t n)
{
	unsigned long r = 0;
	for (size_t i = 0; i < n; i++)
		r += p[i];
	return r;
}

__attribute__((noinline))
static void
copy_s8_ctrl(signed char *d, const signed char *s, size_t n)
{
	for (size_t i = 0; i < n; i++)
		d[i] = s[i];
}

__attribute__((noinline))
static size_t
strlen_ctrl(const char *s)
{
	size_t i = 0;
	while (s[i] != 0)
		i++;
	return i;
}

const int ncheck = 10;

uint64_t
check(int k)
{
	static const signed char s4[4] = { -1, -2, 3, 4 };
	static const signed char s40[40] = {
		-1, -2, 3, 4, -128, 127, -50, 50, -1, 0,
		10, -20, 30, -40, 50, -60, 70, -80, 90, -100,
		-127, 126, -64, 64, -32, 32, -16, 16, -8, 8,
		-4, 4, -2, 2, -1, 1, -128, -128, 127, 127
	};
	static const unsigned u2[2] = { 0x12345678u, 0x9ABCDEF0u };
	static const unsigned u12[12] = {
		0x12345678u, 0x9ABCDEF0u, 0xAABBCC01u, 0x11223380u,
		0xDEADBEEFu, 0xCAFEBABEu, 0x0102037Fu, 0xFEDCBA81u,
		0x00000100u, 0xFFFFFFFFu, 0x8000007Fu, 0x7FFFFFFEu
	};
	static const char str[] = "signed-char-strlen-still-works-over-32-bytes!";
	unsigned out[12];
	signed char cbuf[40];
	uint64_t h;
	int i;

	switch (k) {
	case 0:
		return (uint64_t)(uint32_t)sum_s8_int_i(s4, 4) ^
		       ((uint64_t)(uint32_t)sum_s8_int_i(s40, 40) << 32);
	case 1:
		return (uint64_t)(uint32_t)sum_s8_int_dw(s4, 4) ^
		       ((uint64_t)(uint32_t)sum_s8_int_dw(s40, 40) << 32);
	case 2:
		return (uint64_t)sum_s8_long_sz(s4, 4) ^
		       ((uint64_t)sum_s8_long_sz(s40, 40) * 1315423911ull);
	case 3:
		return (uint64_t)sum_s8_long_dw(s4, 4) ^
		       ((uint64_t)sum_s8_long_dw(s40, 40) * 1315423911ull);
	case 4:
		return (uint64_t)sum_s8_ulong_i(s40, 40) ^
		       ((uint64_t)sum_s8_u32cast_sz(s40, 40) * 2654435761ull);
	case 5:
		copy_u32_via_u8_i(out, u2, 2);
		h = ((uint64_t)out[0] << 32) | out[1];
		copy_u32_via_u8_i(out, u12, 12);
		for (i = 0; i < 12; i++)
			h = (h * 1099511628211ull) ^ out[i];
		return h;
	case 6:
		copy_u32_via_u8_dw(out, u2, 2);
		h = ((uint64_t)out[0] << 32) | out[1];
		copy_u32_via_u8_dw(out, u12, 12);
		for (i = 0; i < 12; i++)
			h = (h * 1099511628211ull) ^ out[i];
		return h;
	case 7:
		copy_u32_via_s8_sz(out, u12, 12);
		h = 0;
		for (i = 0; i < 12; i++)
			h = (h * 1099511628211ull) ^ out[i];
		return h;
	case 8:
		copy_u32_via_s8_dw(out, u12, 12);
		h = 0;
		for (i = 0; i < 12; i++)
			h = (h * 1099511628211ull) ^ out[i];
		return h;
	case 9:
		copy_s8_ctrl(cbuf, s40, 40);
		h = sum_u8_ctrl((const unsigned char *)cbuf, 40) ^
		    ((uint64_t)strlen_ctrl(str) << 32);
		for (i = 0; i < 40; i++)
			h = (h * 1315423911ull) ^ (unsigned char)cbuf[i];
		return h;
	}
	return 0;
}
