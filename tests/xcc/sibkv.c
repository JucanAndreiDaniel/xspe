/* SPDX-License-Identifier: GPL-3.0-or-later */
/* SIB constant-store fusion for window st{8,16,32,64}-kv (tools/cbcaot/fpreg.lisp):
 * verifies add64; st*-kv and li+shl64+add64; st*-kv fuse into single x86-64 mov{b,w,l,q} $imm, disp(base,idx,scale)
 * across all four widths, signed 32-bit sign-extension to 64-bit, positive/negative displacements, and live-address
 * soundness guards. */
#include <stdint.h>

static uint64_t
fnv_bytes(const uint8_t *p, int n)
{
	uint64_t h = 14695981039346656037ull;
	int i;

	for (i = 0; i < n; i++) {
		h ^= (uint64_t)p[i];
		h *= 1099511628211ull;
	}
	return h;
}

__attribute__((noinline))
void
sieve_mark(uint8_t *buf, int n, int step)
{
	uint8_t *p = buf;
	uint8_t *end = buf + n;
	int step2 = step + step;

	while (p + step2 <= end) {
		p[0] = 0;
		p[step] = 0;
		p += step2;
	}
	while (p < end) {
		*p = 0;
		p += step;
	}
}

__attribute__((noinline))
void
mark_disp_u8(uint8_t *buf, int n, int step)
{
	uint8_t *p = buf + 4;
	uint8_t *end = buf + n - 4;

	while (p + step <= end) {
		p[step + 3] = 0x5Au;
		p[step - 2] = 0xA5u;
		p += step;
	}
}

__attribute__((noinline))
void
fill_u16_scaled(uint16_t *a, const int *idx, int n)
{
	int k;

	for (k = 0; k < n; k++) {
		int i = idx[k];
		a[i] = 0x5A3Cu;
		a[i + 1] = 0xA5C3u;
		a[i - 1] = 0x8001u;
	}
}

__attribute__((noinline))
void
fill_u32_scaled(uint32_t *b, const int *idx, int n)
{
	int k;

	for (k = 0; k < n; k++) {
		int i = idx[k];
		b[i] = 0xDEADBEEFu;
		b[i + 1] = 0x12345678u;
		b[i - 1] = 0xCAFEBABEu;
	}
}

__attribute__((noinline))
void
fill_s64_scaled(int64_t *c, const int *idx, int n)
{
	int k;

	for (k = 0; k < n; k++) {
		int i = idx[k];
		c[i] = -1234567ll;
		c[i + 1] = 0x7FFFFFFFll;
		c[i - 1] = -2147483647ll - 1ll;
	}
}

/* Soundness guard: pointer q = p + step stays live after the constant store; add64 must NOT be dropped. */
__attribute__((noinline))
uint64_t
live_addr_guard(uint8_t *p, int n, int step)
{
	uint64_t acc = 0;
	int i;

	for (i = 0; i + step + 1 < n; i += step) {
		uint8_t *q = p + i + step;
		*q = 0x33u;
		acc = acc * 31u + (uint64_t)(q - p) + (uint64_t)q[1];
	}
	return acc;
}

static uint8_t g_u8[256];
static uint16_t g_u16[128];
static uint32_t g_u32[128];
static int64_t g_s64[128];
static const int g_idx[12] = { 1, 7, 15, 22, 31, 45, 58, 70, 83, 96, 111, 125 };

const int ncheck = 6;

uint64_t
check(int k)
{
	int i;

	switch (k) {
	case 0:
		for (i = 0; i < 256; i++)
			g_u8[i] = (uint8_t)(i * 7 + 1);
		sieve_mark(g_u8, 256, 3);
		sieve_mark(g_u8 + 1, 250, 5);
		return fnv_bytes(g_u8, 256);
	case 1:
		for (i = 0; i < 256; i++)
			g_u8[i] = (uint8_t)(i * 13 + 3);
		mark_disp_u8(g_u8, 256, 7);
		return fnv_bytes(g_u8, 256);
	case 2:
		for (i = 0; i < 128; i++)
			g_u16[i] = (uint16_t)(i * 17 + 9);
		fill_u16_scaled(g_u16, g_idx, 12);
		return fnv_bytes((const uint8_t *)g_u16, (int)sizeof(g_u16));
	case 3:
		for (i = 0; i < 128; i++)
			g_u32[i] = (uint32_t)(i * 29 + 11);
		fill_u32_scaled(g_u32, g_idx, 12);
		return fnv_bytes((const uint8_t *)g_u32, (int)sizeof(g_u32));
	case 4:
		for (i = 0; i < 128; i++)
			g_s64[i] = (int64_t)i * 1000003ll - 77ll;
		fill_s64_scaled(g_s64, g_idx, 12);
		return fnv_bytes((const uint8_t *)g_s64, (int)sizeof(g_s64));
	case 5: {
		uint64_t a;
		for (i = 0; i < 256; i++)
			g_u8[i] = (uint8_t)(i * 5 + 2);
		a = live_addr_guard(g_u8, 256, 6);
		return a ^ fnv_bytes(g_u8, 256);
	}
	}
	return 0;
}
