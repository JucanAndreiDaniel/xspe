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

/* #5080: repeated S[j].x load with overwritten 1st def (pins rt in inv-reg-tbl[192..255]) */
__attribute__((noinline))
double
repeat_load_pinned_ovw(int n)
{
	double r = 0.0, t;
	int i, j;

	for (i = 0; i < n; i++)
		for (j = i + 1; j < n; j++) {
			t = g_d[j].a;
			g_d[i].c += t;
			t = t * 0.5;
			g_d[j].c += t;
			r += g_d[j].a;
		}
	return r;
}

/* #5080 & #5088: nested struct loop past word index 1000 (relative j - lkb + 1 in [64..127]) */
#define BIGFN_STEP(k) do { acc += (int)(g_a8[(k) & 7] ^ ((k) * 3)); g_a8[(k) & 7] = (g_a8[(k) & 7] + 1) & 15; } while (0)
#define BIGFN_16(b) \
	BIGFN_STEP((b) + 0); BIGFN_STEP((b) + 1); BIGFN_STEP((b) + 2); BIGFN_STEP((b) + 3); \
	BIGFN_STEP((b) + 4); BIGFN_STEP((b) + 5); BIGFN_STEP((b) + 6); BIGFN_STEP((b) + 7); \
	BIGFN_STEP((b) + 8); BIGFN_STEP((b) + 9); BIGFN_STEP((b) + 10); BIGFN_STEP((b) + 11); \
	BIGFN_STEP((b) + 12); BIGFN_STEP((b) + 13); BIGFN_STEP((b) + 14); BIGFN_STEP((b) + 15)

__attribute__((noinline))
double
repeat_load_bigfn(int n)
{
	volatile int acc = 0;
	double r = 0.0, t;
	int i, j;

	BIGFN_16(0); BIGFN_16(16); BIGFN_16(32); BIGFN_16(48);
	BIGFN_16(64); BIGFN_16(80); BIGFN_16(96); BIGFN_16(112);
	BIGFN_16(128); BIGFN_16(144); BIGFN_16(160); BIGFN_16(176);
	BIGFN_16(192); BIGFN_16(208); BIGFN_16(224); BIGFN_16(240);
	for (i = 0; i < n; i++)
		for (j = i + 1; j < n; j++) {
			t = g_d[j].a;
			g_d[i].c += t;
			t = t * 0.5;
			g_d[j].c += t;
			r += g_d[j].a;
		}
	return r + (double)(acc & 7);
}

/* #5088: store to S[i].x before first load in inner loop */
__attribute__((noinline))
double
store_before_load_pinv(int n)
{
	double r = 0.0;
	int i, j;

	for (i = 0; i < n; i++)
		for (j = i + 1; j < n; j++) {
			g_d[i].a = g_d[j].b;
			g_d[j].c += 1.0;
			r += g_d[i].a;
		}
	return r;
}

/* #5088: S[i].x read as double and written by 32-bit half */
union dbl_u32 {
	double d;
	uint32_t w[2];
};

struct pair_u {
	union dbl_u32 x;
	double y, z;
};

static struct pair_u g_u[6];

__attribute__((noinline))
double
union_half_write_pinv(int n)
{
	double r = 0.0;
	int i, j;

	for (i = 0; i < n; i++)
		for (j = i + 1; j < n; j++) {
			r += g_u[i].x.d;
			g_u[i].x.w[1] ^= 0x80000000u;
			g_u[j].z += r;
		}
	return r;
}

static long g_z[12];

/* #5080: plain accumulation where Step 4 must not sink store past unhoisted alias load */
__attribute__((noinline))
uint64_t
nested_accum_z(void)
{
	long t = 0;
	uint64_t h = 0;
	int i, j;

	for (i = 0; i < 12; i++)
		g_z[i] = 0;
	for (i = 0; i < 12; i++)
		for (j = i + 1; j < 12; j++) {
			t = g_z[j];
			g_z[i] = g_z[i] + 1;
		}
	for (i = 0; i < 12; i++)
		h = h * 31u + (uint64_t)g_z[i];
	return h ^ (uint64_t)t;
}

/* #5080: external-base pointer load aliasing pinv field updated in inner loop */
__attribute__((noinline))
uint64_t
nested_alias_ptr(void)
{
	long *o = &g_z[3];
	long t = 0;
	int i, j;

	for (i = 0; i < 8; i++)
		g_z[i] = i * 5 + 2;
	for (i = 0; i < 8; i++)
		for (j = i + 1; j < 8; j++) {
			t += *o;
			g_z[i] += g_z[j];
		}
	return (uint64_t)t ^ ((uint64_t)g_z[3] << 1);
}

/* #5080: out-of-stride negative piv load (g_d[j - 1]) aliasing pinv (g_d[i]) */
__attribute__((noinline))
uint64_t
nested_piv_neg_off(void)
{
	double t = 0.0;
	int i, j;

	reset_d();
	for (i = 0; i < 6; i++)
		for (j = i + 1; j < 6; j++) {
			g_d[i].b -= g_d[j].c;
			t += g_d[j - 1].b;
		}
	return d2u(t) ^ d2u(g_d[2].b);
}

const int ncheck = 17;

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
	case 10: {
		double r;
		reset_d();
		r = repeat_load_pinned_ovw(4);
		return d2u(r) ^ d2u(g_d[0].c) ^ d2u(g_d[3].c);
	}
	case 11: {
		int save[8];
		double r;
		memcpy(save, g_a8, sizeof(save));
		reset_d();
		r = repeat_load_bigfn(4);
		memcpy(g_a8, save, sizeof(save));
		return d2u(r) ^ d2u(g_d[0].c) ^ d2u(g_d[3].c);
	}
	case 12: {
		uint64_t h = 0;
		int n;
		reset_d();
		for (n = 1; n < 6; n++) {
			double r = store_before_load_pinv(n);
			h = h * 31u + d2u(r) + d2u(g_d[0].a) + d2u(g_d[1].a);
		}
		return h;
	}
	case 13: {
		int i;
		double r;
		for (i = 0; i < 4; i++) {
			g_u[i].x.d = (double)(2 * i + 1);
			g_u[i].y = 2.0;
			g_u[i].z = 1.0;
		}
		r = union_half_write_pinv(4);
		return d2u(r) ^ d2u(g_u[0].x.d) ^ d2u(g_u[3].z);
	}
	case 14:
		return nested_accum_z();
	case 15:
		return nested_alias_ptr();
	case 16:
		return nested_piv_neg_off();
	}
	return 0;
}
