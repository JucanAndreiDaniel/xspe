/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Single-block bottom-tested (do-while) loop idioms (tools/cbcaot/idiom.lisp, #3063):
 * verifies sum-u8-idx (AVX2 vpsadbw / SSE2 psadbw) and copy-u32-idx (YMM/XMM) across
 * constant and runtime bounds, u32/u64 accumulators, misaligned/tail sizes (1..129),
 * i >= n single-iteration do-while edge semantics, and overlapping u32 copies. */
#include <stdint.h>

static unsigned char g_buf[256];
static uint32_t g_src[64];
static uint32_t g_dst[64];

static void
init_bufs(void)
{
	int i;

	for (i = 0; i < 256; i++)
		g_buf[i] = (unsigned char)((i * 37 + 13) & 255);
	for (i = 0; i < 64; i++) {
		g_src[i] = (uint32_t)(i * 2654435761u + 7u);
		g_dst[i] = 0xDEADBEEFu;
	}
}

/* Constant-bound bottom-tested byte sum (sieve pattern) */
__attribute__((noinline))
uint64_t
sum_const_200(const unsigned char *p)
{
	int i;
	uint64_t total = 0;

	for (i = 0; i < 200; i++)
		total += p[i];
	return total;
}

/* Runtime-bound do-while byte sum (tests i < n, i == n, i > n, u64 acc) */
__attribute__((noinline))
uint64_t
sum_dowhile_u64(const unsigned char *p, int i0, int n, int *out_i)
{
	int i = i0;
	uint64_t total = 17;

	do {
		total += p[i];
		i++;
	} while (i < n);
	*out_i = i;
	return total;
}

/* Runtime-bound do-while byte sum with u32 accumulator */
__attribute__((noinline))
uint32_t
sum_dowhile_u32(const unsigned char *p, int i0, int n)
{
	int i = i0;
	uint32_t total = 0xFFFFFFF0u;

	do {
		total += p[i];
		i++;
	} while (i < n);
	return total;
}

/* Constant-bound 40-byte u32 stack copy (fannkuch pattern) */
__attribute__((noinline))
uint64_t
copy_u32_stack10(const uint32_t *in)
{
	uint32_t a[10], b[10];
	int i;
	uint64_t h = 0;

	for (i = 0; i < 10; i++)
		a[i] = in[i];
	for (i = 0; i < 10; i++)
		b[i] = a[i];
	for (i = 0; i < 10; i++)
		h = h * 131u + b[i];
	return h;
}

/* Runtime-bound do-while u32 copy (tests i < n, i >= n, and overlapping dst = src + 1) */
__attribute__((noinline))
uint64_t
copy_u32_dowhile(uint32_t *d, const uint32_t *s, int i0, int n, int *out_i)
{
	int i = i0;
	uint64_t h = 0;
	int k;

	do {
		d[i] = s[i];
		i++;
	} while (i < n);
	*out_i = i;
	for (k = 0; k < 40; k++)
		h = h * 31u + d[k];
	return h;
}

const int ncheck = 8;

uint64_t
check(int k)
{
	int out_i = -1;

	init_bufs();
	switch (k) {
	case 0:
		return sum_const_200(g_buf);
	case 1:
		return sum_dowhile_u64(g_buf, 0, 129, &out_i) ^ ((uint64_t)(uint32_t)out_i << 32);
	case 2:
		return sum_dowhile_u64(g_buf, 10, 10, &out_i) ^ ((uint64_t)(uint32_t)out_i << 32);
	case 3:
		return sum_dowhile_u64(g_buf, 25, 10, &out_i) ^ ((uint64_t)(uint32_t)out_i << 32);
	case 4:
		return (uint64_t)sum_dowhile_u32(g_buf, 0, 97);
	case 5:
		return copy_u32_stack10(g_src);
	case 6:
		return copy_u32_dowhile(g_dst, g_src, 0, 37, &out_i) ^ ((uint64_t)(uint32_t)out_i << 32);
	case 7:
		/* i >= n edge + overlapping forward copy dst = src + 1 */
		return copy_u32_dowhile(g_dst, g_src, 5, 5, &out_i) ^
		       ((uint64_t)(uint32_t)out_i << 32) ^
		       copy_u32_dowhile(g_src + 1, g_src, 0, 20, &out_i);
	}
	return 0;
}
