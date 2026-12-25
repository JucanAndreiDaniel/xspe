/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Loop optimizer soundness tests (tools/xcc/src/opt.lisp, opt-pass-loops; #5080, #5088):
 * verifies constant-trip unrolling with step != 1, U1 multi-use address guards,
 * do-while signed/unsigned pointer-compare guards, Step 4 repeated-load CSE with
 * live-out / post-load uses, external branch targeting loop entry preheader, and
 * Step 2c invariant chain def-clobber stop. */
#include <stdint.h>
#include <string.h>

static int g_a8[8] = {1, 2, 3, 4, 5, 6, 7, 8};

/* #5080 #1: step != 1 with small constant end (must unroll 4 copies, not 8) */
__attribute__((noinline))
int
step2_sum(void)
{
	int i, s = 0;

	for (i = 0; i < 8; i += 2)
		s += g_a8[i];
	return s;
}

__attribute__((noinline))
int
step3_odd_end(void)
{
	int i, s = 0;

	for (i = 0; i < 7; i += 3)
		s += g_a8[i];
	return s;
}

/* #5080 #2: address used twice in U1 byte loop (read + write via same &p[i]) */
__attribute__((noinline))
uint64_t
inc_bytes_64(void)
{
	unsigned char p[64];
	unsigned long i;
	uint64_t h = 0;

	for (i = 0; i < 64; i++)
		p[i] = (unsigned char)(i * 3 + 1);
	for (i = 0; i < 64; i++)
		p[i] = (unsigned char)(p[i] + 1);
	for (i = 0; i < 64; i++)
		h = h * 131 + p[i];
	return h;
}

/* #5080 #3a: do-while with unsigned compare and negative initial signed index */
__attribute__((noinline))
int
dowhile_u32_neg(int *p, int i, unsigned n)
{
	int s = 0;

	do {
		s += p[i];
		i++;
	} while ((unsigned)i < n);
	return s;
}

/* #5080 #3b: do-while with signed compare and negative runtime bound */
__attribute__((noinline))
int
dowhile_s32_neg_lim(int *p, int i, int n)
{
	int s = 0;

	do {
		s += p[i];
		i++;
	} while (i < n);
	return s;
}

/* #5080 #3c: two-IV do-while with unsigned compare */
__attribute__((noinline))
int
dowhile_two_iv_u32(int *p, int i, int j)
{
	int s = 0;

	do {
		s += p[i] + p[j];
		i++;
		j--;
	} while ((unsigned)i < (unsigned)j);
	return s;
}

/* #5080 #4 & #5088 #2: repeated disjoint struct load whose 1st def is live after 2nd load / at exit */
struct pair_d {
	double a, b, c;
};

static struct pair_d g_d[12];

static void
reset_d(void)
{
	int i;

	for (i = 0; i < 12; i++) {
		g_d[i].a = (double)(i + 1);
		g_d[i].b = (double)(i * 2);
		g_d[i].c = (double)(i * 3);
	}
}

__attribute__((noinline))
double
repeat_load_live_exit(int n)
{
	double t = 0.0;
	int j = n;

	do {
		t = g_d[j].a;
		g_d[n].c = 1.0;
		g_d[j].c -= g_d[j].a;
		j++;
	} while (j < 9);
	return t;
}

__attribute__((noinline))
double
repeat_load_live_after(int n)
{
	double t, s = 0.0;
	int j;

	for (j = n; j < 9; j++) {
		t = g_d[j].a;
		g_d[n].c = 1.0;
		g_d[j].c -= g_d[j].a;
		s += t;
	}
	return s;
}

/* #5088 #1: external branch landing on loop entry header (must not skip preheader) */
__attribute__((noinline))
int
if_before_inner_loop(int *a)
{
	int i, j, s = 0;

	for (i = 0; i < 4; i++) {
		j = 0;
		if (i & 1)
			j = i;
		for (; j < 4; j++)
			s = s * 3 + a[j];
	}
	return s;
}

/* #5088 #3: invariant address chain must stop backward def scan on temp overwrite */
struct q3 {
	int a, b, c;
};

static struct q3 g_qs[40];

__attribute__((noinline))
double
hoist_temp_clobber(unsigned a, int a7, int n)
{
	long k = n;
	double x = (double)n;
	int i;

	for (i = 0; i < n; i++) {
		union {
			double d;
			uint64_t u;
		} w;
		w.u = ((uint64_t)a7 & 0xfffffffffffffull) | 0x3ff0000000000000ull;
		x = w.d;
		g_qs[k & 31].c += (int)a;
	}
	return x;
}

static uint64_t
d2u(double d)
{
	uint64_t u;

	memcpy(&u, &d, 8);
	return u;
}

const int ncheck = 10;

uint64_t
check(int k)
{
	switch (k) {
	case 0:
		return (uint64_t)(int64_t)step2_sum();
	case 1:
		return (uint64_t)(int64_t)step3_odd_end();
	case 2:
		return inc_bytes_64();
	case 3:
		return (uint64_t)(int64_t)dowhile_u32_neg(g_a8 + 5, -5, 3u);
	case 4:
		return (uint64_t)(int64_t)dowhile_s32_neg_lim(g_a8, 0, -1000000);
	case 5:
		return (uint64_t)(int64_t)dowhile_two_iv_u32(g_a8 + 5, -5, 2);
	case 6:
		reset_d();
		return d2u(repeat_load_live_exit(6)) ^ d2u(g_d[8].c);
	case 7:
		reset_d();
		return d2u(repeat_load_live_after(6)) ^ d2u(g_d[8].c);
	case 8: {
		int a[4] = {1, 2, 3, 4};
		return (uint64_t)(int64_t)if_before_inner_loop(a);
	}
	case 9: {
		double r;
		memset(g_qs, 0, sizeof(g_qs));
		r = hoist_temp_clobber(77u, 5, 20);
		return d2u(r) ^ ((uint64_t)(uint32_t)g_qs[20].c << 1) ^ (uint64_t)(uint32_t)g_qs[5].c;
	}
	}
	return 0;
}
