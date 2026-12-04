/* feg_test.c - standalone verification & semantic differential test for feg.c.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Tests union-find, congruence-closure rebuild, modular constant folding at
 * 8/16/32/64 bits, shift-to-mul, bidirectional saturation, extraction,
 * top-k alternatives, semantic soundness over 200 random saturated expressions,
 * and 10k-node scale bounds.
 */
#include "feg.h"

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

static uint64_t rng_st = 0x517cc1b727220a95ULL;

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

static int64_t eval_op(int width, uint8_t op, int64_t a, int64_t b, int32_t imm)
{
	uint64_t m = mask_w(width);
	uint64_t ua = (uint64_t)a & m;
	uint64_t ub = (uint64_t)b & m;
	uint64_t r = 0;

	switch (op) {
	case FEG_ADD:  r = ua + ub; break;
	case FEG_SUB:  r = ua - ub; break;
	case FEG_MUL:  r = ua * ub; break;
	case FEG_AND:  r = ua & ub; break;
	case FEG_OR:   r = ua | ub; break;
	case FEG_XOR:  r = ua ^ ub; break;
	case FEG_NEG:  r = (uint64_t)(-(int64_t)ua); break;
	case FEG_NOT:  r = ~ua; break;
	case FEG_ANDN: r = (~ua) & ub; break;
	case FEG_SHL:  r = (ub < (uint64_t)width) ? (ua << ub) : 0ULL; break;
	case FEG_SHR:  r = (ub < (uint64_t)width) ? (ua >> ub) : 0ULL; break;
	case FEG_SAR: {
		int64_t sa = ctil_feg_sext(width, (int64_t)ua);
		if (ub >= (uint64_t)width)
			r = sa < 0 ? m : 0ULL;
		else
			r = (uint64_t)(sa >> ub);
		break;
	}
	case FEG_WRAP:
		r = ub & mask_w(imm);
		break;
	case FEG_SEXT:
		r = (uint64_t)ctil_feg_sext(imm, (int64_t)ub);
		break;
	default:
		r = 0;
		break;
	}
	return (int64_t)(r & m);
}

static int64_t eval_expr(const struct ctil_feg_expr *e, int width, const int64_t *vars)
{
	int64_t *val = calloc((size_t)(e->n ? e->n : 1), sizeof *val);
	int32_t i;
	int64_t res;

	for (i = 0; i < e->n; i++) {
		uint8_t op = e->op[i];
		if (op == FEG_CONST)
			val[i] = ctil_feg_norm(width, e->ki[i]);
		else if (op == FEG_VAR)
			val[i] = ctil_feg_norm(width, vars[e->a[i]]);
		else if (op == FEG_WRAP || op == FEG_SEXT)
			val[i] = eval_op(width, op, 0, val[e->b[i]], e->a[i]);
		else if (op == FEG_NEG || op == FEG_NOT)
			val[i] = eval_op(width, op, val[e->a[i]], 0, 0);
		else
			val[i] = eval_op(width, op, val[e->a[i]], val[e->b[i]], 0);
	}
	res = e->root >= 0 ? val[e->root] : 0;
	free(val);
	return res;
}

/* Core algebraic rule table for C tests */
static const struct ctil_feg_pnode p_add_ab[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_ADD, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_add_ba[] = {
	{ FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 0, -1, 0 }, { FEG_ADD, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_mul_ab[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_MUL, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_mul_ba[] = {
	{ FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 0, -1, 0 }, { FEG_MUL, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_and_ab[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_AND, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_and_ba[] = {
	{ FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 0, -1, 0 }, { FEG_AND, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_or_ab[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_OR, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_or_ba[] = {
	{ FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 0, -1, 0 }, { FEG_OR, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_xor_ab[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_XOR, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_xor_ba[] = {
	{ FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 0, -1, 0 }, { FEG_XOR, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_add_assoc_l[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 2, -1, 0 },
	{ FEG_ADD, 0, 1, 0 }, { FEG_ADD, 3, 2, 0 }
};
static const struct ctil_feg_pnode p_add_assoc_r[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 2, -1, 0 },
	{ FEG_ADD, 1, 2, 0 }, { FEG_ADD, 0, 3, 0 }
};
static const struct ctil_feg_pnode p_add_0[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_CONST, -1, -1, 0 }, { FEG_ADD, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_v0[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }
};
static const struct ctil_feg_pnode p_k0[] = {
	{ FEG_CONST, -1, -1, 0 }
};
static const struct ctil_feg_pnode p_sub_aa[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_SUB, 0, 0, 0 }
};
static const struct ctil_feg_pnode p_xor_aa[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_XOR, 0, 0, 0 }
};
static const struct ctil_feg_pnode p_and_aa[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_AND, 0, 0, 0 }
};
static const struct ctil_feg_pnode p_or_aa[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_OR, 0, 0, 0 }
};
static const struct ctil_feg_pnode p_not_not[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_NOT, 0, -1, 0 }, { FEG_NOT, 1, -1, 0 }
};
static const struct ctil_feg_pnode p_neg_neg[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_NEG, 0, -1, 0 }, { FEG_NEG, 1, -1, 0 }
};
static const struct ctil_feg_pnode p_not_p1[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_NOT, 0, -1, 0 },
	{ FEG_CONST, -1, -1, 1 }, { FEG_ADD, 1, 2, 0 }
};
static const struct ctil_feg_pnode p_neg_a[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_NEG, 0, -1, 0 }
};
static const struct ctil_feg_pnode p_add_neg[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 },
	{ FEG_NEG, 1, -1, 0 }, { FEG_ADD, 0, 2, 0 }
};
static const struct ctil_feg_pnode p_sub_ab[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_SUB, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_and_nota_b[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 },
	{ FEG_NOT, 0, -1, 0 }, { FEG_AND, 2, 1, 0 }
};
static const struct ctil_feg_pnode p_andn_ab[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_ANDN, 0, 1, 0 }
};
static const struct ctil_feg_pnode p_mul_dist_l[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 2, -1, 0 },
	{ FEG_ADD, 1, 2, 0 }, { FEG_MUL, 0, 3, 0 }
};
static const struct ctil_feg_pnode p_mul_dist_r[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 2, -1, 0 },
	{ FEG_MUL, 0, 1, 0 }, { FEG_MUL, 0, 2, 0 }, { FEG_ADD, 3, 4, 0 }
};
static const struct ctil_feg_pnode p_mul_1[] = {
	{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_CONST, -1, -1, 1 }, { FEG_MUL, 0, 1, 0 }
};

static const struct ctil_feg_rule core_rules[] = {
	{ p_add_ab, 2, p_add_ba, 2, 0, 1 },
	{ p_mul_ab, 2, p_mul_ba, 2, 0, 1 },
	{ p_and_ab, 2, p_and_ba, 2, 0, 1 },
	{ p_or_ab,  2, p_or_ba,  2, 0, 1 },
	{ p_xor_ab, 2, p_xor_ba, 2, 0, 1 },
	{ p_add_assoc_l, 4, p_add_assoc_r, 4, 1, 1 },
	{ p_add_0, 2, p_v0, 0, 0, 1 },
	{ p_mul_1, 2, p_v0, 0, 0, 1 },
	{ p_sub_aa, 1, p_k0, 0, 0, 1 },
	{ p_xor_aa, 1, p_k0, 0, 0, 1 },
	{ p_and_aa, 1, p_v0, 0, 0, 1 },
	{ p_or_aa,  1, p_v0, 0, 0, 1 },
	{ p_not_not, 2, p_v0, 0, 0, 1 },
	{ p_neg_neg, 2, p_v0, 0, 0, 1 },
	{ p_not_p1, 3, p_neg_a, 1, 1, 1 },
	{ p_add_neg, 3, p_sub_ab, 2, 1, 1 },
	{ p_and_nota_b, 3, p_andn_ab, 2, 1, 1 },
	{ p_mul_dist_l, 4, p_mul_dist_r, 5, 1, 1 },
};
static const int n_core_rules = (int)(sizeof core_rules / sizeof core_rules[0]);

static void test_congruence_rebuild(void)
{
	struct ctil_feg g;
	int32_t a, b, c, fac, fbc, g1, g2;

	ctil_feg_init(&g, 64, 1024);
	a = ctil_feg_add_var(&g, 0);
	b = ctil_feg_add_var(&g, 1);
	c = ctil_feg_add_var(&g, 2);
	fac = ctil_feg_add_node(&g, FEG_ADD, a, c, 0);
	fbc = ctil_feg_add_node(&g, FEG_ADD, b, c, 0);
	g1 = ctil_feg_add_node(&g, FEG_XOR, fac, c, 0);
	g2 = ctil_feg_add_node(&g, FEG_XOR, fbc, c, 0);

	CHECK(ctil_feg_find(&g, fac) != ctil_feg_find(&g, fbc), "pre-union fac != fbc");
	CHECK(ctil_feg_find(&g, g1) != ctil_feg_find(&g, g2), "pre-union g1 != g2");

	ctil_feg_union(&g, a, b);
	ctil_feg_rebuild(&g);

	CHECK(ctil_feg_find(&g, fac) == ctil_feg_find(&g, fbc), "congruence merges fac == fbc");
	CHECK(ctil_feg_find(&g, g1) == ctil_feg_find(&g, g2), "transitive congruence merges g1 == g2");
	ctil_feg_free(&g);
}

static void test_const_fold_and_shift(void)
{
	static const int widths[] = { 8, 16, 32, 64 };
	int wi;

	for (wi = 0; wi < 4; wi++) {
		int w = widths[wi];
		struct ctil_feg g;
		int32_t k1, k2, sum, n1, x, sh, mul, k8;
		struct ctil_feg_expr ex;

		ctil_feg_init(&g, w, 1024);
		k1 = ctil_feg_add_const(&g, 200);
		k2 = ctil_feg_add_const(&g, 100);
		sum = ctil_feg_add_node(&g, FEG_ADD, k1, k2, 0);
		n1 = ctil_feg_add_node(&g, FEG_NOT, sum, -1, 0);
		ctil_feg_rebuild(&g);
		ctil_feg_extract(&g, n1, NULL, &ex);
		CHECK(ex.n == 1 && ex.op[ex.root] == FEG_CONST, "const fold collapses to 1 const");
		CHECK(ex.ki[ex.root] == ctil_feg_norm(w, ~(ctil_feg_norm(w, 300))), "const fold value exact");
		ctil_feg_expr_free(&ex);

		/* shift_to_mul: (x << 3) == (x * 8) */
		x = ctil_feg_add_var(&g, 0);
		sh = ctil_feg_add_node(&g, FEG_SHL, x, ctil_feg_add_const(&g, 3), 0);
		k8 = ctil_feg_add_const(&g, 8);
		mul = ctil_feg_add_node(&g, FEG_MUL, x, k8, 0);
		ctil_feg_rebuild(&g);
		CHECK(ctil_feg_find(&g, sh) == ctil_feg_find(&g, mul), "shift_to_mul merges x<<3 == x*8");

		/* a class that is a constant only once a union makes it one: the rebuild folds what
		 * uses it (x + 1 is 42 once x is 41), where adding a node folds only constant operands */
		x = ctil_feg_add_var(&g, 1);
		sum = ctil_feg_add_node(&g, FEG_ADD, x, ctil_feg_add_const(&g, 1), 0);
		ctil_feg_union(&g, x, ctil_feg_add_const(&g, 41));
		ctil_feg_rebuild(&g);
		ctil_feg_extract(&g, sum, NULL, &ex);
		CHECK(ex.n == 1 && ex.op[ex.root] == FEG_CONST && ex.ki[ex.root] == 42,
		      "a class made constant by a union folds its users on rebuild");
		ctil_feg_expr_free(&ex);
		ctil_feg_free(&g);
	}
}

static void test_identities_and_alts(void)
{
	struct ctil_feg g;
	int32_t a, b, lhs, rhs;
	struct ctil_feg_expr ex, alts[6];
	int nalts, i;

	/* ~a + b + 1 == b - a */
	ctil_feg_init(&g, 64, 4096);
	a = ctil_feg_add_var(&g, 0);
	b = ctil_feg_add_var(&g, 1);
	lhs = ctil_feg_add_node(&g, FEG_ADD,
	          ctil_feg_add_node(&g, FEG_ADD, ctil_feg_add_node(&g, FEG_NOT, a, -1, 0), b, 0),
	          ctil_feg_add_const(&g, 1), 0);
	rhs = ctil_feg_add_node(&g, FEG_SUB, b, a, 0);
	ctil_feg_saturate(&g, core_rules, n_core_rules, 6);
	CHECK(ctil_feg_find(&g, lhs) == ctil_feg_find(&g, rhs), "~a + b + 1 == b - a");
	ctil_feg_extract(&g, lhs, NULL, &ex);
	CHECK(ex.cost <= 1, "~a + b + 1 extracts at cost <= 1");
	ctil_feg_expr_free(&ex);
	ctil_feg_free(&g);

	/* (b & ~a) -> andn(a, b), plus alts sorted by cost */
	ctil_feg_init(&g, 64, 4096);
	a = ctil_feg_add_var(&g, 0);
	b = ctil_feg_add_var(&g, 1);
	lhs = ctil_feg_add_node(&g, FEG_AND, b, ctil_feg_add_node(&g, FEG_NOT, a, -1, 0), 0);
	ctil_feg_saturate(&g, core_rules, n_core_rules, 4);
	ctil_feg_extract(&g, lhs, NULL, &ex);
	CHECK(ex.op[ex.root] == FEG_ANDN && ex.cost == 1, "b & ~a extracts as andn (cost 1)");
	nalts = ctil_feg_extract_alts(&g, lhs, NULL, alts, 6);
	CHECK(nalts >= 2, "extract_alts finds >= 2 distinct root forms");
	for (i = 0; i < nalts; i++) {
		int64_t vars[3] = { 0x123456789abcdef0LL, (int64_t)0xfedcba9876543210ULL, 0 };
		int64_t want = (~vars[0]) & vars[1];
		CHECK(eval_expr(&alts[i], 64, vars) == want, "every alt semantically matches");
		if (i > 0)
			CHECK(alts[i].cost >= alts[i - 1].cost, "alts sorted by non-decreasing cost");
		ctil_feg_expr_free(&alts[i]);
	}
	ctil_feg_expr_free(&ex);
	ctil_feg_free(&g);

	/* (a << 3) + (a << 1) -> a * 10, via shift_to_mul, distributivity and the constant fold.
	 * Not (a << 3) + a: like ucas's e-graph (egraph.c skips a rule side that is a bare
	 * variable), this one never writes a as a * 1, so a * 8 + a has no factor in common */
	ctil_feg_init(&g, 64, 8192);
	a = ctil_feg_add_var(&g, 0);
	lhs = ctil_feg_add_node(&g, FEG_ADD,
	          ctil_feg_add_node(&g, FEG_SHL, a, ctil_feg_add_const(&g, 3), 0),
	          ctil_feg_add_node(&g, FEG_SHL, a, ctil_feg_add_const(&g, 1), 0), 0);
	rhs = ctil_feg_add_node(&g, FEG_MUL, a, ctil_feg_add_const(&g, 10), 0);
	ctil_feg_saturate(&g, core_rules, n_core_rules, 6);
	CHECK(ctil_feg_find(&g, lhs) == ctil_feg_find(&g, rhs), "(a << 3) + (a << 1) == a * 10");
	ctil_feg_free(&g);
}

static int32_t build_rand_expr(struct ctil_feg *g, int depth, struct ctil_feg_expr *ref)
{
	if (depth <= 0 || (rng_next() % 4) == 0) {
		if ((rng_next() % 3) == 0) {
			static const int64_t ks[] = { 0, 1, 2, 3, 7, -1, 255 };
			int64_t k = ks[rng_next() % 7];
			int32_t ri = ref->n++;
			ref->op[ri] = FEG_CONST; ref->a[ri] = -1; ref->b[ri] = -1; ref->ki[ri] = k;
			return ctil_feg_add_const(g, k);
		} else {
			int32_t v = (int32_t)(rng_next() % 3);
			int32_t ri = ref->n++;
			ref->op[ri] = FEG_VAR; ref->a[ri] = v; ref->b[ri] = -1; ref->ki[ri] = 0;
			return ctil_feg_add_var(g, v);
		}
	}
	{
		static const uint8_t ops[] = {
			FEG_ADD, FEG_SUB, FEG_MUL, FEG_AND, FEG_OR, FEG_XOR, FEG_NEG, FEG_NOT, FEG_SHL
		};
		uint8_t op = ops[rng_next() % 9];
		int32_t ca, ra, cb = -1, rb = -1, ri;

		ca = build_rand_expr(g, depth - 1, ref);
		ra = ref->n - 1;
		if (op == FEG_SHL) {
			int64_t sh = (int64_t)(rng_next() % 5);
			rb = ref->n++;
			ref->op[rb] = FEG_CONST; ref->a[rb] = -1; ref->b[rb] = -1; ref->ki[rb] = sh;
			cb = ctil_feg_add_const(g, sh);
		} else if (op != FEG_NEG && op != FEG_NOT) {
			cb = build_rand_expr(g, depth - 1, ref);
			rb = ref->n - 1;
		}
		ri = ref->n++;
		ref->op[ri] = op; ref->a[ri] = ra; ref->b[ri] = rb; ref->ki[ri] = 0;
		return ctil_feg_add_node(g, op, ca, cb, 0);
	}
}

static void test_random_soundness(void)
{
	int t;
	int checked = 0;

	for (t = 0; t < 200; t++) {
		int w = (t % 2 == 0) ? 64 : 32;
		struct ctil_feg g;
		struct ctil_feg_expr ref, ex;
		int32_t root;
		int p;

		memset(&ref, 0, sizeof ref);
		ref.cap = 256;
		ref.op = calloc(256, sizeof *ref.op);
		ref.a = calloc(256, sizeof *ref.a);
		ref.b = calloc(256, sizeof *ref.b);
		ref.ki = calloc(256, sizeof *ref.ki);

		ctil_feg_init(&g, w, 2048);
		root = build_rand_expr(&g, 3, &ref);
		ref.root = ref.n - 1;
		ctil_feg_saturate(&g, core_rules, n_core_rules, 4);
		ctil_feg_extract(&g, root, NULL, &ex);

		CHECK(ex.root >= 0, "random extract succeeded");
		for (p = 0; p < 32; p++) {
			int64_t vars[3];
			vars[0] = (int64_t)rng_next();
			vars[1] = (int64_t)rng_next();
			vars[2] = (int64_t)rng_next();
			if (eval_expr(&ref, w, vars) != eval_expr(&ex, w, vars)) {
				fprintf(stderr, "FAIL: semantic mismatch on random expr %d\n", t);
				failures++;
				break;
			}
		}
		checked++;
		ctil_feg_expr_free(&ex);
		ctil_feg_expr_free(&ref);
		ctil_feg_free(&g);
	}
	CHECK(checked == 200, "200 random expressions verified");
}

static void test_scale_10k(void)
{
	struct ctil_feg g;
	int32_t v0, v1, v2, e;
	struct ctil_feg_expr ex;

	ctil_feg_init(&g, 64, 10000);
	v0 = ctil_feg_add_var(&g, 0);
	v1 = ctil_feg_add_var(&g, 1);
	v2 = ctil_feg_add_var(&g, 2);
	e = ctil_feg_add_node(&g, FEG_ADD,
	        ctil_feg_add_node(&g, FEG_MUL, ctil_feg_add_node(&g, FEG_ADD, v0, v1, 0),
	                          ctil_feg_add_node(&g, FEG_ADD, v1, v2, 0), 0),
	        ctil_feg_add_node(&g, FEG_ADD, v2, v0, 0), 0);
	ctil_feg_saturate(&g, core_rules, n_core_rules, 8);
	CHECK(g.nnd <= 10000, "scale respects max_nodes <= 10000");
	CHECK(ctil_feg_nclasses(&g) > 0, "scale has live classes");
	ctil_feg_extract(&g, e, NULL, &ex);
	CHECK(ex.root >= 0, "scale extracts valid expression");
	ctil_feg_expr_free(&ex);
	ctil_feg_free(&g);
}

int main(void)
{
	test_congruence_rebuild();
	test_const_fold_and_shift();
	test_identities_and_alts();
	test_random_soundness();
	test_scale_10k();
	if (failures) {
		fprintf(stderr, "ctil_feg_test: %d failures\n", failures);
		return 1;
	}
	printf("ctil_feg_test: ok\n");
	return 0;
}
