/* SPDX-License-Identifier: GPL-3.0-or-later */
/* AVX 2-wide packed f64 pair dataflow, redundant vunpcklpd/vmovddup elision, and 2-wide scalar-reg
 * scaled RMW (tools/cbcaot/fpreg.lisp, #3063): verifies cross-block loop pair propagation even when
 * a downstream loop reuses the same FP registers, broadcast caching across unrolled AXPYs, and
 * strict IEEE-754 bit-exact results including -0.0 and NaN propagation. */
#include <stdint.h>
#include <string.h>

struct body {
	double x, y, z, vx, vy, vz, m;
};

static struct body g_b[4];

static uint64_t
d2u(double d)
{
	uint64_t u;
	memcpy(&u, &d, 8);
	return u;
}

static double
u2d(uint64_t u)
{
	double d;
	memcpy(&d, &u, 8);
	return d;
}

static void
reset_bodies(void)
{
	static const struct body init[4] = {
		{0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 39.47841760435743},
		{4.8414314424647209, -1.1603200440274284, -0.1036220444711231,
		 0.606326392995832, 2.81198684491626, -0.0252183616598876, 0.03769367487038949},
		{8.3433667182445799, 4.1247985641243048, -0.4035234171143214,
		 -1.01077434617430, 1.82566237123041, 0.00841576137658415, 0.01128632613196877},
		{12.894369562139131, -15.111151401698631, -0.2233075788926557,
		 1.08279100644154, 0.868713018169608, -0.0101086306922690, 0.00172372405705971},
	};
	memcpy(g_b, init, sizeof(g_b));
}

__attribute__((noinline))
uint64_t
pair_step_and_energy(int steps)
{
	int s, i, j;

	for (s = 0; s < steps; s++) {
		for (i = 0; i < 4; i++) {
			for (j = i + 1; j < 4; j++) {
				double dx = g_b[i].x - g_b[j].x;
				double dy = g_b[i].y - g_b[j].y;
				double dz = g_b[i].z - g_b[j].z;
				double d2 = dx * dx + dy * dy + dz * dz;
				double mag = 0.01 / (d2 * d2);
				g_b[i].vx -= dx * g_b[j].m * mag;
				g_b[i].vy -= dy * g_b[j].m * mag;
				g_b[i].vz -= dz * g_b[j].m * mag;
				g_b[j].vx += dx * g_b[i].m * mag;
				g_b[j].vy += dy * g_b[i].m * mag;
				g_b[j].vz += dz * g_b[i].m * mag;
			}
		}
		for (i = 0; i < 4; i++) {
			g_b[i].x += 0.01 * g_b[i].vx;
			g_b[i].y += 0.01 * g_b[i].vy;
			g_b[i].z += 0.01 * g_b[i].vz;
		}
	}
	/* Downstream loop in the same function reusing FP registers with scalar ops */
	{
		double e = 0.0;
		for (i = 0; i < 4; i++) {
			e += 0.5 * g_b[i].m * (g_b[i].vx * g_b[i].vx + g_b[i].vy * g_b[i].vy + g_b[i].vz * g_b[i].vz);
			for (j = i + 1; j < 4; j++) {
				double dx = g_b[i].x - g_b[j].x;
				double dy = g_b[i].y - g_b[j].y;
				double dz = g_b[i].z - g_b[j].z;
				e -= g_b[i].m * g_b[j].m / (dx * dx + dy * dy + dz * dz);
			}
		}
		return d2u(e);
	}
}

__attribute__((noinline))
uint64_t
axpy_unrolled4(struct body *b, int rounds)
{
	int r;
	double dt = 0.01;

	for (r = 0; r < rounds; r++) {
		b[0].x += dt * b[0].vx; b[0].y += dt * b[0].vy;
		b[1].x += dt * b[1].vx; b[1].y += dt * b[1].vy;
		b[2].x += dt * b[2].vx; b[2].y += dt * b[2].vy;
		b[3].x += dt * b[3].vx; b[3].y += dt * b[3].vy;
	}
	return d2u(b[0].x) ^ d2u(b[0].y) ^ d2u(b[1].x) ^ d2u(b[1].y) ^
	       d2u(b[2].x) ^ d2u(b[2].y) ^ d2u(b[3].x) ^ d2u(b[3].y);
}

__attribute__((noinline))
uint64_t
pair_ieee_edge(double x0, double y0, double x1, double y1, double m, double mag)
{
	struct body b[2];
	double dx, dy;

	b[0].x = x0; b[0].y = y0; b[0].z = 0.0;
	b[0].vx = -0.0; b[0].vy = -0.0; b[0].vz = 0.0; b[0].m = m;
	b[1].x = x1; b[1].y = y1; b[1].z = 0.0;
	b[1].vx = -0.0; b[1].vy = -0.0; b[1].vz = 0.0; b[1].m = m;
	dx = b[0].x - b[1].x;
	dy = b[0].y - b[1].y;
	b[0].vx -= dx * b[1].m * mag;
	b[0].vy -= dy * b[1].m * mag;
	b[1].vx += dx * b[0].m * mag;
	b[1].vy += dy * b[0].m * mag;
	if (b[0].vx != b[0].vx || b[1].vx != b[1].vx)
		return ((uint64_t)(b[0].vx != b[0].vx) << 3) |
		       ((uint64_t)(b[0].vy != b[0].vy) << 2) |
		       ((uint64_t)(b[1].vx != b[1].vx) << 1) |
		       (uint64_t)(b[1].vy != b[1].vy);
	return (d2u(b[0].vx) * 1315423911ull) ^ (d2u(b[0].vy) * 2654435761ull) ^
	       (d2u(b[1].vx) * 1099511628211ull) ^ d2u(b[1].vy);
}

__attribute__((noinline))
uint64_t
pair_switch_fallthrough(struct body *b, int sel, int idx)
{
	double x = b[0].x;
	double y = b[0].y;
	double out[2] = {0.0, 0.0};

	/* Dense 6-case switch lowers to a jump table (#x35 jr). Case 1 falls through
	 * from case 0 where (x, y) is a packed pair, while case 1 entered directly via
	 * the jump table must not inherit stale high-lane state in x's XMM register. */
	switch (sel) {
	case 0:
		x = b[1].x;
		y = b[1].y;
		/* fall through */
	case 1:
		out[0] = x - b[2].x;
		out[1] = y - b[2].y;
		break;
	case 2:
		x = b[idx].x;
		y = b[idx].y;
		out[0] = x + b[3].x;
		out[1] = y + b[3].y;
		break;
	case 3:
		out[0] = x * 2.0;
		out[1] = y * 3.0;
		break;
	case 4:
		out[0] = b[1].vx + x;
		out[1] = b[1].vy + y;
		break;
	default:
		out[0] = x - y;
		out[1] = y - x;
		break;
	}
	return (d2u(out[0]) * 1315423911ull) ^ d2u(out[1]);
}

__attribute__((noinline))
uint64_t
pair_switch_half_write(double x0, double y0, int c, int n)
{
	double x = x0, y = y0;
	double q[2] = {0.0, 0.0};
	int i;

	/* Jump-table arms entered only via #x35 jr that overwrite half of the
	 * (x, y) pair: must invalidate the pair at the post-switch merge. */
	for (i = 0; i < n; i++) {
		double a = x - q[0], b = y - q[1];
		q[0] = a;
		q[1] = b;
		if (c == 0) y = a;
		else if (c == 1) x = b;
		else if (c == 2) y = b;
		else if (c == 3) y = 13.0;
		else if (c == 4) x = a;
		else if (c == 5) y = x;
	}
	return (d2u(q[0]) * 1315423911ull) ^ d2u(q[1]);
}

/* 64-word block-cut torture: sweep 0..32 filler statements before a carried-pair loop
 * (both load-only and with a store pair) so the 64-word cut lands at every offset inside
 * the initial carried-pair update. */
#define FILL0(t, x) do { (void)(t); (void)(x); } while (0)
#define FILL1(t, x) do { (t) = (t) * 3 + (x)[0]; } while (0)
#define FILL2(t, x) do { FILL1(t, x); (t) = (t) * 5 + (x)[0]; } while (0)
#define FILL4(t, x) do { FILL2(t, x); (t) = (t) * 7 + (x)[0]; (t) = (t) * 9 + (x)[0]; } while (0)
#define FILL8(t, x) do { FILL4(t, x); FILL4(t, x); } while (0)
#define FILL16(t, x) do { FILL8(t, x); FILL8(t, x); } while (0)
#define FILL32(t, x) do { FILL16(t, x); FILL16(t, x); } while (0)

#define DEF_CUT_LOAD(K, BODY) \
__attribute__((noinline)) \
static double cut_load_##K(double *p, const double *q, long *x, int n, double m, double g) { \
	long t = x[0]; \
	BODY; \
	double a = p[0], b = p[1], c = q[0], d = q[1]; \
	int i = 0; \
	do { \
		c = q[i & 1]; d = q[2 + (i & 1)]; \
		a = g * (m * c) + a; b = g * (m * d) + b; \
	} while (++i < n); \
	x[1] = t; \
	return a - b * 2.0; \
}

#define DEF_CUT_STORE(K, BODY) \
__attribute__((noinline)) \
static double cut_store_##K(double *p, const double *q, long *x, int n, double m, double g) { \
	long t = x[0]; \
	BODY; \
	double a = p[0], b = p[1], c = q[0], d = q[1]; \
	int i = 0; \
	do { \
		c = q[i & 1]; d = q[2 + (i & 1)]; \
		a = g * (m * c) + a; b = g * (m * d) + b; \
		p[0] = a; p[1] = b; \
	} while (++i < n); \
	x[1] = t; \
	return a - b * 2.0; \
}

#define DEF_CUT_PAIR(K, BODY) DEF_CUT_LOAD(K, BODY) DEF_CUT_STORE(K, BODY)

DEF_CUT_PAIR(0, FILL0(t, x))
DEF_CUT_PAIR(1, FILL1(t, x))
DEF_CUT_PAIR(2, FILL2(t, x))
DEF_CUT_PAIR(3, FILL2(t, x); FILL1(t, x))
DEF_CUT_PAIR(4, FILL4(t, x))
DEF_CUT_PAIR(5, FILL4(t, x); FILL1(t, x))
DEF_CUT_PAIR(6, FILL4(t, x); FILL2(t, x))
DEF_CUT_PAIR(7, FILL4(t, x); FILL2(t, x); FILL1(t, x))
DEF_CUT_PAIR(8, FILL8(t, x))
DEF_CUT_PAIR(9, FILL8(t, x); FILL1(t, x))
DEF_CUT_PAIR(10, FILL8(t, x); FILL2(t, x))
DEF_CUT_PAIR(11, FILL8(t, x); FILL2(t, x); FILL1(t, x))
DEF_CUT_PAIR(12, FILL8(t, x); FILL4(t, x))
DEF_CUT_PAIR(13, FILL8(t, x); FILL4(t, x); FILL1(t, x))
DEF_CUT_PAIR(14, FILL8(t, x); FILL4(t, x); FILL2(t, x))
DEF_CUT_PAIR(15, FILL8(t, x); FILL4(t, x); FILL2(t, x); FILL1(t, x))
DEF_CUT_PAIR(16, FILL16(t, x))
DEF_CUT_PAIR(17, FILL16(t, x); FILL1(t, x))
DEF_CUT_PAIR(18, FILL16(t, x); FILL2(t, x))
DEF_CUT_PAIR(19, FILL16(t, x); FILL2(t, x); FILL1(t, x))
DEF_CUT_PAIR(20, FILL16(t, x); FILL4(t, x))
DEF_CUT_PAIR(21, FILL16(t, x); FILL4(t, x); FILL1(t, x))
DEF_CUT_PAIR(22, FILL16(t, x); FILL4(t, x); FILL2(t, x))
DEF_CUT_PAIR(23, FILL16(t, x); FILL4(t, x); FILL2(t, x); FILL1(t, x))
DEF_CUT_PAIR(24, FILL16(t, x); FILL8(t, x))
DEF_CUT_PAIR(25, FILL16(t, x); FILL8(t, x); FILL1(t, x))
DEF_CUT_PAIR(26, FILL16(t, x); FILL8(t, x); FILL2(t, x))
DEF_CUT_PAIR(27, FILL16(t, x); FILL8(t, x); FILL2(t, x); FILL1(t, x))
DEF_CUT_PAIR(28, FILL16(t, x); FILL8(t, x); FILL4(t, x))
DEF_CUT_PAIR(29, FILL16(t, x); FILL8(t, x); FILL4(t, x); FILL1(t, x))
DEF_CUT_PAIR(30, FILL16(t, x); FILL8(t, x); FILL4(t, x); FILL2(t, x))
DEF_CUT_PAIR(31, FILL16(t, x); FILL8(t, x); FILL4(t, x); FILL2(t, x); FILL1(t, x))
DEF_CUT_PAIR(32, FILL32(t, x))

typedef double (*cut_fn_t)(double *, const double *, long *, int, double, double);

static uint64_t
run_cut_sweep(int with_store)
{
	static const cut_fn_t f_load[33] = {
		cut_load_0, cut_load_1, cut_load_2, cut_load_3, cut_load_4, cut_load_5, cut_load_6, cut_load_7,
		cut_load_8, cut_load_9, cut_load_10, cut_load_11, cut_load_12, cut_load_13, cut_load_14, cut_load_15,
		cut_load_16, cut_load_17, cut_load_18, cut_load_19, cut_load_20, cut_load_21, cut_load_22, cut_load_23,
		cut_load_24, cut_load_25, cut_load_26, cut_load_27, cut_load_28, cut_load_29, cut_load_30, cut_load_31,
		cut_load_32
	};
	static const cut_fn_t f_store[33] = {
		cut_store_0, cut_store_1, cut_store_2, cut_store_3, cut_store_4, cut_store_5, cut_store_6, cut_store_7,
		cut_store_8, cut_store_9, cut_store_10, cut_store_11, cut_store_12, cut_store_13, cut_store_14, cut_store_15,
		cut_store_16, cut_store_17, cut_store_18, cut_store_19, cut_store_20, cut_store_21, cut_store_22, cut_store_23,
		cut_store_24, cut_store_25, cut_store_26, cut_store_27, cut_store_28, cut_store_29, cut_store_30, cut_store_31,
		cut_store_32
	};
	const double q[4] = { 1.0, 2.0, 3.0, 5.0 };
	uint64_t h = 0;
	int k;

	for (k = 0; k <= 32; k++) {
		double p[2] = { 1.0, 10.0 };
		long x[2] = { 5, 0 };
		double r = (with_store ? f_store[k] : f_load[k])(p, q, x, 3, 1.0, 1.0);
		h = (h * 1099511628211ull) ^ d2u(r) ^ d2u(p[0]) ^ (d2u(p[1]) * 3ull);
	}
	return h;
}

const int ncheck = 11;

uint64_t
check(int k)
{
	reset_bodies();
	switch (k) {
	case 0:
		return pair_step_and_energy(25);
	case 1:
		return axpy_unrolled4(g_b, 8);
	case 2:
		return pair_ieee_edge(0.0, -0.0, 0.0, -0.0, 0.0, 0.0);
	case 3:
		return pair_ieee_edge(1.5, -2.25, -0.5, 3.75, 0.125, 0.5);
	case 4:
		return pair_ieee_edge(u2d(0x7FF8000000000123ull), -1.0,
		                      u2d(0x7FF8000000000456ull), 2.0, 1.0, 1.0);
	case 5:
		return pair_switch_fallthrough(g_b, 0, 2) ^
		       (pair_switch_fallthrough(g_b, 1, 2) * 3ull);
	case 6:
		return pair_switch_fallthrough(g_b, 2, 3) ^
		       (pair_switch_fallthrough(g_b, 3, 1) * 5ull);
	case 7: {
		uint64_t h = 0;
		int c;
		for (c = 0; c < 7; c++)
			h = (h * 1099511628211ull) ^ pair_switch_half_write(1.0, 2.0, c, 3);
		return h;
	}
	case 8: {
		uint64_t h = 0;
		int c;
		for (c = 0; c < 7; c++)
			h = (h * 1099511628211ull) ^ pair_switch_half_write(-1.5, 3.25, c, 5);
		return h;
	}
	case 9:
		return run_cut_sweep(0);
	case 10:
		return run_cut_sweep(1);
	}
	return 0;
}
