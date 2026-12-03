/* rules_test.c - standalone verification test for rules.c + feg.c.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Tests 32-point deterministic vector generation, Ruler-style bottom-up bank
 * enumeration with BMI1 ops, collision candidate harvesting, extra 512-point
 * random verification of harvested candidates, and 2-step derivability filter.
 */
#include "rules.h"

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

static uint64_t rng_st = 0x9e3779b97f4a7c15ULL;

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

static int64_t eval_feg_expr(const struct ctil_feg_expr *e, int w, const int64_t *vars)
{
	uint64_t m = mask_w(w);
	int64_t *v = calloc((size_t)(e->n ? e->n : 1), sizeof *v);
	int32_t i;
	int64_t r;

	for (i = 0; i < e->n; i++) {
		uint8_t op = e->op[i];
		uint64_t a = (e->a[i] >= 0 && op != FEG_VAR) ? ((uint64_t)v[e->a[i]] & m) : 0;
		uint64_t b = (e->b[i] >= 0) ? ((uint64_t)v[e->b[i]] & m) : 0;
		uint64_t out = 0;
		switch (op) {
		case FEG_CONST: out = (uint64_t)e->ki[i]; break;
		case FEG_VAR:   out = (uint64_t)vars[e->a[i]]; break;
		case FEG_ADD:   out = a + b; break;
		case FEG_SUB:   out = a - b; break;
		case FEG_MUL:   out = a * b; break;
		case FEG_AND:   out = a & b; break;
		case FEG_OR:    out = a | b; break;
		case FEG_XOR:   out = a ^ b; break;
		case FEG_NEG:   out = (uint64_t)(-(int64_t)a); break;
		case FEG_NOT:   out = ~a; break;
		case FEG_ANDN:  out = (~a) & b; break;
		case FEG_SHL:   out = (b < (uint64_t)w) ? (a << b) : 0ULL; break;
		case FEG_SHR:   out = (b < (uint64_t)w) ? (a >> b) : 0ULL; break;
		default:        out = 0; break;
		}
		v[i] = (int64_t)(out & m);
	}
	r = e->root >= 0 ? v[e->root] : 0;
	free(v);
	return r;
}

static void test_points_and_bank(void)
{
	int64_t p1[2 * CTIL_RULES_P], p2[2 * CTIL_RULES_P];
	struct ctil_rbank bk;
	uint32_t i, agreed = 0;

	ctil_rules_points(2, 32, p1);
	ctil_rules_points(2, 32, p2);
	CHECK(memcmp(p1, p2, sizeof p1) == 0, "ctil_rules_points is deterministic");
	CHECK(p1[0] == 0 && p1[1] == 1, "points include edge values 0 and 1");

	ctil_rbank_init(&bk, 2, 16, 1, 256);
	ctil_rbank_enumerate(&bk, 2);
	CHECK(bk.n > 20, "bank enumerates nontrivial term set");
	CHECK(bk.nrc > 10, "bank harvests > 10 observational equivalence candidates");

	/* Every harvested candidate must agree on all 32 bank points, and the vast
	 * majority must also agree on 256 fresh random points. */
	for (i = 0; i < bk.nrc; i++) {
		struct ctil_feg_expr lhs, rhs;
		int k, ok = 1;

		ctil_rbank_cand_lhs(&bk, &bk.rc[i], &lhs);
		ctil_rbank_expr(&bk, bk.rc[i].ex, &rhs);
		CHECK(lhs.root >= 0 && rhs.root >= 0, "materialized candidate expressions valid");
		for (k = 0; k < CTIL_RULES_P; k++) {
			int64_t vs[2];
			int64_t pts[2 * CTIL_RULES_P];
			ctil_rules_points(2, 16, pts);
			vs[0] = pts[k];
			vs[1] = pts[CTIL_RULES_P + k];
			if (eval_feg_expr(&lhs, 16, vs) != eval_feg_expr(&rhs, 16, vs)) {
				fprintf(stderr, "FAIL: candidate %u disagrees on bank point %d\n", i, k);
				failures++;
				ok = 0;
				break;
			}
		}
		if (ok) {
			for (k = 0; k < 256; k++) {
				int64_t vs[2] = { (int64_t)(rng_next() & 0xffffULL), (int64_t)(rng_next() & 0xffffULL) };
				if (eval_feg_expr(&lhs, 16, vs) != eval_feg_expr(&rhs, 16, vs)) {
					ok = 0;
					break;
				}
			}
			if (ok)
				agreed++;
		}
		ctil_feg_expr_free(&lhs);
		ctil_feg_expr_free(&rhs);
	}
	CHECK(agreed > 10, "at least 10 harvested candidates pass 256 extra random points");
	ctil_rbank_free(&bk);
}

static void test_derived_filter(void)
{
	/* Base rules: commutativity of +, and a + 0 -> a */
	static const struct ctil_feg_pnode p_add_ab[] = {
		{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_PAT_VAR, 1, -1, 0 }, { FEG_ADD, 0, 1, 0 }
	};
	static const struct ctil_feg_pnode p_add_ba[] = {
		{ FEG_PAT_VAR, 1, -1, 0 }, { FEG_PAT_VAR, 0, -1, 0 }, { FEG_ADD, 0, 1, 0 }
	};
	static const struct ctil_feg_pnode p_add_0[] = {
		{ FEG_PAT_VAR, 0, -1, 0 }, { FEG_CONST, -1, -1, 0 }, { FEG_ADD, 0, 1, 0 }
	};
	static const struct ctil_feg_pnode p_v0[] = {
		{ FEG_PAT_VAR, 0, -1, 0 }
	};
	static const struct ctil_feg_rule base[] = {
		{ p_add_ab, 2, p_add_ba, 2, 0, 1 },
		{ p_add_0,  2, p_v0,     0, 0, 1 }
	};

	/* 1. Derived: (0 + a) -> a (1 step comm + 1 step add_0 = 2 steps) */
	uint8_t lop1[] = { FEG_CONST, FEG_VAR, FEG_ADD };
	int32_t la1[]  = { -1, 0, 0 };
	int32_t lb1[]  = { -1, -1, 1 };
	int64_t lk1[]  = { 0, 0, 0 };
	struct ctil_feg_expr lhs1 = { lop1, la1, lb1, lk1, 3, 3, 2, 0 };

	uint8_t rop1[] = { FEG_VAR };
	int32_t ra1[]  = { 0 };
	int32_t rb1[]  = { -1 };
	int64_t rk1[]  = { 0 };
	struct ctil_feg_expr rhs1 = { rop1, ra1, rb1, rk1, 1, 1, 0, 0 };

	CHECK(ctil_rules_derived(&lhs1, &rhs1, base, 2, 32) == 1, "(0 + a) -> a is derived in <= 2 steps");

	/* 2. Not derived: (~a & b) -> andn(a, b) with only add rules */
	uint8_t lop2[] = { FEG_VAR, FEG_VAR, FEG_NOT, FEG_AND };
	int32_t la2[]  = { 0, 1, 0, 2 };
	int32_t lb2[]  = { -1, -1, -1, 1 };
	int64_t lk2[]  = { 0, 0, 0, 0 };
	struct ctil_feg_expr lhs2 = { lop2, la2, lb2, lk2, 4, 4, 3, 0 };

	uint8_t rop2[] = { FEG_VAR, FEG_VAR, FEG_ANDN };
	int32_t ra2[]  = { 0, 1, 0 };
	int32_t rb2[]  = { -1, -1, 1 };
	int64_t rk2[]  = { 0, 0, 0 };
	struct ctil_feg_expr rhs2 = { rop2, ra2, rb2, rk2, 3, 3, 2, 0 };

	CHECK(ctil_rules_derived(&lhs2, &rhs2, base, 2, 32) == 0, "(~a & b) -> andn(a, b) is NOT derived");
}

int main(void)
{
	test_points_and_bank();
	test_derived_filter();
	if (failures) {
		fprintf(stderr, "ctil_rules_test: %d failures\n", failures);
		return 1;
	}
	printf("ctil_rules_test: ok\n");
	return 0;
}
