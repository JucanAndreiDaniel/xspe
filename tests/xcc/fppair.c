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

const int ncheck = 9;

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
	}
	return 0;
}
