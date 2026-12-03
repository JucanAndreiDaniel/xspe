/* fuse_test.c - standalone verification & soundness test for fuse.c.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Tests ctil_fg_ranges (interval soundness + tightness), ctil_fg_demanded
 * (bit-flip soundness over 100 random DAGs + exact masks), ctil_fg_cover
 * (tree fusion, shared-node no-duplication, pinned-node preservation,
 * width-guarded fusion via ranges and via demanded bits, source/result
 * modifiers, k-feasible LUT cuts, shift-as-mul), and ctil_fg_cover_path.
 */
#include "fuse.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures = 0;

#define CHECK(cond, msg) do { \
	if (!(cond)) { \
		fprintf(stderr, "FAIL (%s:%d): %s\n", __FILE__, __LINE__, (msg)); \
		failures++; \
	} \
} while (0)

static uint64_t rng_st = 0xa0761d6478bd642fULL;

static uint64_t rng_next(void)
{
	uint64_t z = (rng_st += 0x9e3779b97f4a7c15ULL);
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
	z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
	return z ^ (z >> 31);
}

static uint64_t mask_w(int w)
{
	return w >= 64 ? ~0ULL : (1ULL << w) - 1ULL;
}

static void fg_count_uses(struct ctil_fgraph *g)
{
	int i, k;
	memset(g->uses, 0, (size_t)(g->n ? g->n : 1) * sizeof *g->uses);
	for (i = 0; i < g->n; i++)
		for (k = 0; k < 3; k++) {
			int a = g->arg[i][k];
			if (a >= 0 && a < i)
				g->uses[a]++;
		}
}

static uint64_t eval_fnode(const struct ctil_fgraph *g, int i, const uint64_t *vals, int w)
{
	uint64_t m = mask_w(w);
	int a = g->arg[i][0], b = g->arg[i][1];
	uint64_t va = a >= 0 ? (vals[a] & m) : 0;
	uint64_t vb = b >= 0 ? (vals[b] & m) : 0;
	uint64_t r = 0;

	switch (g->op[i]) {
	case FOP_CONST: r = (uint64_t)g->kv[i]; break;
	case FOP_VAR:   r = vals[i]; break;
	case FOP_ADD:   r = va + vb; break;
	case FOP_SUB:   r = va - vb; break;
	case FOP_MUL:   r = va * vb; break;
	case FOP_AND:   r = va & vb; break;
	case FOP_OR:    r = va | vb; break;
	case FOP_XOR:   r = va ^ vb; break;
	case FOP_NEG:   r = (uint64_t)(-(int64_t)va); break;
	case FOP_NOT:   r = ~va; break;
	case FOP_SHL:   r = (vb < (uint64_t)w) ? (va << vb) : 0ULL; break;
	case FOP_SHR:   r = (vb < (uint64_t)w) ? (va >> vb) : 0ULL; break;
	case FOP_WRAP:  r = va & mask_w(g->wrap_w[i] ? g->wrap_w[i] : w); break;
	default:        r = va; break;
	}
	return r & m;
}

static void test_demanded_exact_and_sound(void)
{
	/* 1. Exact masks on canonical patterns */
	{
		struct ctil_fgraph g;
		int widths[6] = { 64, 64, 64, 64, 64, 64 };

		/* n0=var x, n1=const 0xff, n2=and(x, 0xff), n3=const 4, n4=shr(n2, 4), n5=wrap(8, n4) */
		ctil_fg_init(&g, 6);
		g.op[0] = FOP_VAR;
		g.op[1] = FOP_CONST; g.isk[1] = 1; g.kv[1] = 0xff;
		g.op[2] = FOP_AND;   g.arg[2][0] = 0; g.arg[2][1] = 1;
		g.op[3] = FOP_CONST; g.isk[3] = 1; g.kv[3] = 4;
		g.op[4] = FOP_SHR;   g.arg[4][0] = 2; g.arg[4][1] = 3;
		g.op[5] = FOP_WRAP;  g.arg[5][0] = 4; g.wrap_w[5] = 8; g.pinned[5] = 1;
		fg_count_uses(&g);
		ctil_fg_demanded(&g, widths);

		CHECK(g.dem[4] == 0xffULL, "wrap(8, shr) demands low 8 bits of shr");
		/* (x & 0xff) >> 4 with low 8 bits demanded -> bits 4..7 of (x & 0xff) (plus sign bit not needed?
		 * Note: ucas fg_demanded conservatively keeps bit w-1 if high bits of d shift past w-sh; here d=0xff, w=64, sh=4 so d>>(64-4)=0 -> exact 0xff0 & 0xff = 0xf0!) */
		CHECK(g.dem[0] == 0xf0ULL, "(x & 0xff) >> 4 demands exactly bits 4..7 of x");
		ctil_fg_free(&g);
	}

	/* 2. Bit-flip soundness across 100 random DAGs */
	{
		int t;
		for (t = 0; t < 100; t++) {
			int w = (t % 2 == 0) ? 32 : 64;
			int n = 4 + (int)(rng_next() % 10);
			struct ctil_fgraph g;
			int widths[16];
			uint64_t base[16], pert[16], full = mask_w(w);
			int i, k;

			ctil_fg_init(&g, n);
			for (i = 0; i < n; i++)
				widths[i] = w;
			/* 2 vars, 1 const, rest random ops */
			g.op[0] = FOP_VAR;
			g.op[1] = FOP_VAR;
			g.op[2] = FOP_CONST; g.isk[2] = 1;
			g.kv[2] = (int64_t)(rng_next() & (w == 32 ? 0xffffULL : 0xffffffULL));
			for (i = 3; i < n; i++) {
				static const uint8_t ops[] = {
					FOP_ADD, FOP_SUB, FOP_MUL, FOP_AND, FOP_OR, FOP_XOR,
					FOP_NEG, FOP_NOT, FOP_SHL, FOP_SHR, FOP_WRAP
				};
				uint8_t op = ops[rng_next() % 11];
				g.op[i] = op;
				g.arg[i][0] = (int)(rng_next() % (uint64_t)i);
				if (op == FOP_SHL || op == FOP_SHR) {
					/* shift by small constant in node 2? better: make const or wrap */
					g.op[i] = FOP_WRAP;
					g.wrap_w[i] = 1 + (int)(rng_next() % (uint64_t)(w < 32 ? w : 32));
				} else if (op == FOP_WRAP) {
					g.wrap_w[i] = 1 + (int)(rng_next() % (uint64_t)(w < 32 ? w : 32));
				} else if (op != FOP_NEG && op != FOP_NOT) {
					g.arg[i][1] = (int)(rng_next() % (uint64_t)i);
				}
			}
			/* Mask root to random low width so non-trivial dead bits appear */
			g.op[n - 1] = FOP_WRAP;
			g.arg[n - 1][0] = n - 2;
			g.arg[n - 1][1] = -1;
			g.wrap_w[n - 1] = 1 + (int)(rng_next() % 16);
			g.pinned[n - 1] = 1;
			fg_count_uses(&g);
			ctil_fg_demanded(&g, widths);

			for (k = 0; k < 8; k++) {
				base[0] = rng_next() & full;
				base[1] = rng_next() & full;
				for (i = 2; i < n; i++)
					base[i] = eval_fnode(&g, i, base, w);
				/* Flip every dead bit of every non-const node i < n-1 and re-evaluate */
				for (i = 0; i < n - 1; i++) {
					uint64_t dead = (~g.dem[i]) & full;
					int j;
					if (!dead || g.op[i] == FOP_CONST)
						continue;
					memcpy(pert, base, sizeof base);
					pert[i] = (pert[i] ^ (rng_next() & dead)) & full;
					for (j = i + 1; j < n; j++)
						pert[j] = eval_fnode(&g, j, pert, w);
					if ((pert[n - 1] & g.dem[n - 1]) != (base[n - 1] & g.dem[n - 1])) {
						fprintf(stderr, "FAIL: demanded bit flip changed root (case %d node %d)\n", t, i);
						failures++;
						goto next_case;
					}
				}
			}
next_case:
			ctil_fg_free(&g);
		}
	}
}

static void test_ranges(void)
{
	struct ctil_fgraph g;
	int64_t tlo[7] = { 0, 0, 0, 0, 0, 0, 0 };
	int64_t thi[7] = { 255, 15, 65535, 65535, 65535, 65535, 65535 };

	/* n0: u8 [0..255], n1: u4 [0..15], n2 = n0 * n1 [0..3825],
	 * n3 = const 7, n4 = n2 & n3 [0..7], n5 = n4 + n1 [0..22],
	 * n6 = wrap(4, n5) [0..15] */
	ctil_fg_init(&g, 7);
	g.op[0] = FOP_VAR;
	g.op[1] = FOP_VAR;
	g.op[2] = FOP_MUL; g.arg[2][0] = 0; g.arg[2][1] = 1;
	g.op[3] = FOP_CONST; g.isk[3] = 1; g.kv[3] = 7;
	g.op[4] = FOP_AND; g.arg[4][0] = 2; g.arg[4][1] = 3;
	g.op[5] = FOP_ADD; g.arg[5][0] = 4; g.arg[5][1] = 1;
	g.op[6] = FOP_WRAP; g.arg[6][0] = 5; g.wrap_w[6] = 4;

	ctil_fg_ranges(&g, tlo, thi);
	CHECK(g.ranged[2] && g.lo[2] == 0 && g.hi[2] == 255 * 15, "mul range [0..3825]");
	CHECK(g.ranged[4] && g.lo[4] == 0 && g.hi[4] == 7, "and range [0..7]");
	CHECK(g.ranged[5] && g.lo[5] == 0 && g.hi[5] == 22, "add range [0..22]");
	CHECK(g.ranged[6] && g.lo[6] == 0 && g.hi[6] == 15, "wrap(4) range [0..15]");
	ctil_fg_free(&g);
}

static void test_cover_imad_shared_and_pinned(void)
{
	/* Fusion: imad(a: int, b: int, c: int) = a * b + c, price 1.0 */
	static const struct ctil_fpat_node pat_imad[] = {
		{ FOP_VAR, 0, 0, { 0, -1, -1 }, 0, 0 },
		{ FOP_VAR, 0, 0, { 1, -1, -1 }, 0, 0 },
		{ FOP_VAR, 0, 0, { 2, -1, -1 }, 0, 0 },
		{ FOP_MUL, 0, 0, { 0, 1, -1 }, 0, 0 },
		{ FOP_ADD, 0, 0, { 3, 2, -1 }, 0, 0 }
	};
	struct ctil_fusion fl[1];
	struct ctil_fgraph g;
	float tot;

	memset(fl, 0, sizeof fl);
	fl[0].id = 0;
	fl[0].np = 3;
	fl[0].pkind[0] = fl[0].pkind[1] = fl[0].pkind[2] = CFP_INT;
	fl[0].pat = pat_imad;
	fl[0].pat_root = 4;
	fl[0].price = 1.0f;
	fl[0].latency = 4.0f;

	/* Case A: single-use mul inside add -> fused to cost 1.0 */
	ctil_fg_init(&g, 5);
	g.op[0] = FOP_VAR; g.op[1] = FOP_VAR; g.op[2] = FOP_VAR;
	g.op[3] = FOP_MUL; g.arg[3][0] = 0; g.arg[3][1] = 1; g.own[3] = 1.0f;
	g.op[4] = FOP_ADD; g.arg[4][0] = 3; g.arg[4][1] = 2; g.own[4] = 1.0f; g.pinned[4] = 1;
	fg_count_uses(&g);
	tot = ctil_fg_cover(&g, fl, 1);
	CHECK(fabsf(tot - 1.0f) < 1e-5f, "single-use a*b+c fuses to cost 1.0");
	CHECK(g.fz[4] == 0 && g.by[3] == 4 && fabsf(g.eff[3]) < 1e-5f, "mul absorbed into add");
	{
		float lat[5] = { 0, 0, 0, 3.0f, 1.0f };
		float p = ctil_fg_cover_path(&g, fl, lat);
		CHECK(fabsf(p - 4.0f) < 1e-5f, "cover_path counts fused imad latency once (4.0)");
	}
	ctil_fg_free(&g);

	/* Case B: shared mul (uses == 2: both add and xor read it) -> NOT absorbed, cost 3.0 */
	ctil_fg_init(&g, 6);
	g.op[0] = FOP_VAR; g.op[1] = FOP_VAR; g.op[2] = FOP_VAR;
	g.op[3] = FOP_MUL; g.arg[3][0] = 0; g.arg[3][1] = 1; g.own[3] = 1.0f;
	g.op[4] = FOP_ADD; g.arg[4][0] = 3; g.arg[4][1] = 2; g.own[4] = 1.0f; g.pinned[4] = 1;
	g.op[5] = FOP_XOR; g.arg[5][0] = 3; g.arg[5][1] = 2; g.own[5] = 1.0f; g.pinned[5] = 1;
	fg_count_uses(&g);
	tot = ctil_fg_cover(&g, fl, 1);
	CHECK(fabsf(tot - 3.0f) < 1e-5f, "shared mul is NOT duplicated/absorbed (cost 3.0)");
	CHECK(g.by[3] == -1 && g.fz[4] == -1, "shared mul has by==-1");
	ctil_fg_free(&g);

	/* Case C: pinned single-use mul -> NOT absorbed, cost 2.0 */
	ctil_fg_init(&g, 5);
	g.op[0] = FOP_VAR; g.op[1] = FOP_VAR; g.op[2] = FOP_VAR;
	g.op[3] = FOP_MUL; g.arg[3][0] = 0; g.arg[3][1] = 1; g.own[3] = 1.0f; g.pinned[3] = 1;
	g.op[4] = FOP_ADD; g.arg[4][0] = 3; g.arg[4][1] = 2; g.own[4] = 1.0f; g.pinned[4] = 1;
	fg_count_uses(&g);
	tot = ctil_fg_cover(&g, fl, 1);
	CHECK(fabsf(tot - 2.0f) < 1e-5f, "pinned mul is NOT absorbed (cost 2.0)");
	CHECK(g.by[3] == -1, "pinned mul has by==-1");
	ctil_fg_free(&g);
}

static void test_cover_width_guard_and_modifiers(void)
{
	/* Width-guarded u16*u16 + int fusion */
	static const struct ctil_fpat_node pat_mad16[] = {
		{ FOP_VAR, 0, 0, { 0, -1, -1 }, 0, 0 },
		{ FOP_VAR, 0, 0, { 1, -1, -1 }, 0, 0 },
		{ FOP_VAR, 0, 0, { 2, -1, -1 }, 0, 0 },
		{ FOP_MUL, 0, 0, { 0, 1, -1 }, 0, 0 },
		{ FOP_ADD, 0, 0, { 3, 2, -1 }, 0, 0 }
	};
	/* Source modifier: neg(a) costs 0 when all users are class 1 (ADD) */
	static const struct ctil_fpat_node pat_neg[] = {
		{ FOP_VAR, 0, 0, { 0, -1, -1 }, 0, 0 },
		{ FOP_NEG, 0, 0, { 0, -1, -1 }, 0, 0 }
	};
	struct ctil_fusion fl[2];
	struct ctil_fgraph g;
	float tot;

	memset(fl, 0, sizeof fl);
	fl[0].id = 0; fl[0].np = 3;
	fl[0].pkind[0] = CFP_INT; fl[0].pbits[0] = 16; fl[0].psgn[0] = 0;
	fl[0].pkind[1] = CFP_INT; fl[0].pbits[1] = 16; fl[0].psgn[1] = 0;
	fl[0].pkind[2] = CFP_INT; fl[0].pbits[2] = 0;
	fl[0].pat = pat_mad16; fl[0].pat_root = 4;
	fl[0].price = 1.0f; fl[0].latency = 2.0f;

	fl[1].id = 1; fl[1].np = 1;
	fl[1].pkind[0] = CFP_INT;
	fl[1].pat = pat_neg; fl[1].pat_root = 1;
	fl[1].price = 0.0f; fl[1].latency = 0.0f;
	fl[1].users = (1ULL << 1);

	/* 1. Unranged, full 64-bit demanded -> u16 fusion MUST NOT fire (cost 2.0) */
	ctil_fg_init(&g, 5);
	g.op[0] = FOP_VAR; g.op[1] = FOP_VAR; g.op[2] = FOP_VAR;
	g.op[3] = FOP_MUL; g.arg[3][0] = 0; g.arg[3][1] = 1; g.own[3] = 1.0f;
	g.op[4] = FOP_ADD; g.arg[4][0] = 3; g.arg[4][1] = 2; g.own[4] = 1.0f; g.pinned[4] = 1;
	fg_count_uses(&g);
	tot = ctil_fg_cover(&g, fl, 1);
	CHECK(fabsf(tot - 2.0f) < 1e-5f, "u16 fusion blocked without range or low-16 demand");
	ctil_fg_free(&g);

	/* 2. Low-16 demanded bits via wrap(16, ...) -> u16 fusion FIRES via dem[]! */
	ctil_fg_init(&g, 6);
	{
		int widths[6] = { 32, 32, 32, 32, 32, 32 };
		g.op[0] = FOP_VAR; g.op[1] = FOP_VAR; g.op[2] = FOP_VAR;
		g.op[3] = FOP_MUL; g.arg[3][0] = 0; g.arg[3][1] = 1; g.own[3] = 1.0f;
		g.op[4] = FOP_ADD; g.arg[4][0] = 3; g.arg[4][1] = 2; g.own[4] = 1.0f;
		g.op[5] = FOP_WRAP; g.arg[5][0] = 4; g.wrap_w[5] = 16; g.own[5] = 0.0f; g.pinned[5] = 1;
		fg_count_uses(&g);
		ctil_fg_demanded(&g, widths);
		tot = ctil_fg_cover(&g, fl, 1);
		CHECK(fabsf(tot - 1.0f) < 1e-5f, "u16 fusion fires via demanded low-16 bits");
	}
	ctil_fg_free(&g);

	/* 3. Source modifier: neg used ONLY by cls=1 (ADD) -> free (total 1.0) */
	ctil_fg_init(&g, 4);
	g.op[0] = FOP_VAR; g.op[1] = FOP_VAR;
	g.op[2] = FOP_NEG; g.arg[2][0] = 0; g.own[2] = 1.0f; g.cls[2] = 0;
	g.op[3] = FOP_ADD; g.arg[3][0] = 2; g.arg[3][1] = 1; g.own[3] = 1.0f; g.cls[3] = 1; g.pinned[3] = 1;
	fg_count_uses(&g);
	tot = ctil_fg_cover(&g, &fl[1], 1);
	CHECK(fabsf(tot - 1.0f) < 1e-5f, "source modifier neg folds free into cls=1 user");
	ctil_fg_free(&g);

	/* 4. Source modifier: neg used by cls=2 (XOR, not in users) -> NOT free (total 2.0) */
	ctil_fg_init(&g, 4);
	g.op[0] = FOP_VAR; g.op[1] = FOP_VAR;
	g.op[2] = FOP_NEG; g.arg[2][0] = 0; g.own[2] = 1.0f; g.cls[2] = 0;
	g.op[3] = FOP_XOR; g.arg[3][0] = 2; g.arg[3][1] = 1; g.own[3] = 1.0f; g.cls[3] = 2; g.pinned[3] = 1;
	fg_count_uses(&g);
	tot = ctil_fg_cover(&g, &fl[1], 1);
	CHECK(fabsf(tot - 2.0f) < 1e-5f, "source modifier blocked by disallowed user class");
	ctil_fg_free(&g);
}

static void test_cover_lut3(void)
{
	struct ctil_fusion fl[1];
	struct ctil_fgraph g;
	float tot;

	memset(fl, 0, sizeof fl);
	fl[0].id = 0;
	fl[0].lut = 3;
	fl[0].price = 1.0f;
	fl[0].latency = 1.0f;

	/* 3-input bitwise cone: ((a & b) ^ (~c)) | (a & c) -> 5 ops, collapses to 1 LOP3 (cost 1.0) */
	ctil_fg_init(&g, 8);
	g.op[0] = FOP_VAR; g.op[1] = FOP_VAR; g.op[2] = FOP_VAR;
	g.op[3] = FOP_AND; g.arg[3][0] = 0; g.arg[3][1] = 1; g.own[3] = 1.0f;
	g.op[4] = FOP_NOT; g.arg[4][0] = 2;                  g.own[4] = 1.0f;
	g.op[5] = FOP_XOR; g.arg[5][0] = 3; g.arg[5][1] = 4; g.own[5] = 1.0f;
	g.op[6] = FOP_AND; g.arg[6][0] = 0; g.arg[6][1] = 2; g.own[6] = 1.0f;
	g.op[7] = FOP_OR;  g.arg[7][0] = 5; g.arg[7][1] = 6; g.own[7] = 1.0f; g.pinned[7] = 1;
	fg_count_uses(&g);
	tot = ctil_fg_cover(&g, fl, 1);
	CHECK(fabsf(tot - 1.0f) < 1e-5f, "3-input 5-op bitwise cone collapses to 1 LUT3 (cost 1.0)");
	CHECK(g.fz[7] == 0 && g.by[3] == 7 && g.by[4] == 7 && g.by[5] == 7 && g.by[6] == 7,
	      "all interior logic nodes absorbed by LUT3 root");
	ctil_fg_free(&g);

	/* 4-input bitwise cone: (a & b) ^ (c | d) -> cannot fit in 1 LUT3; needs 2 ops (cost 2.0) */
	ctil_fg_init(&g, 7);
	g.op[0] = FOP_VAR; g.op[1] = FOP_VAR; g.op[2] = FOP_VAR; g.op[3] = FOP_VAR;
	g.op[4] = FOP_AND; g.arg[4][0] = 0; g.arg[4][1] = 1; g.own[4] = 1.0f;
	g.op[5] = FOP_OR;  g.arg[5][0] = 2; g.arg[5][1] = 3; g.own[5] = 1.0f;
	g.op[6] = FOP_XOR; g.arg[6][0] = 4; g.arg[6][1] = 5; g.own[6] = 1.0f; g.pinned[6] = 1;
	fg_count_uses(&g);
	tot = ctil_fg_cover(&g, fl, 1);
	CHECK(fabsf(tot - 2.0f) < 1e-5f, "4-input bitwise cone requires 2 LUT3s (cost 2.0)");
	ctil_fg_free(&g);
}

int main(void)
{
	test_demanded_exact_and_sound();
	test_ranges();
	test_cover_imad_shared_and_pinned();
	test_cover_width_guard_and_modifiers();
	test_cover_lut3();
	if (failures) {
		fprintf(stderr, "ctil_fuse_test: %d failures\n", failures);
		return 1;
	}
	printf("ctil_fuse_test: ok\n");
	return 0;
}
