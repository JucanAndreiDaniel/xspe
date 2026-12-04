/* holes_test.c - standalone verification test for holes.c (templates, GF(2), snippet DB).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Tests constant-hole solvers (affine, xor, and, or, pext, pdep),
 * GF(2) 8-bit and w-bit affine solvers, and O(1) snippet DB + hole lookup.
 */
#include "holes.h"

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

static uint64_t rng_st = 0x243f6a8885a308d3ULL;

static uint64_t rng_next(void)
{
	uint64_t z = (rng_st += 0x9e3779b97f4a7c15ULL);
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
	z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
	return z ^ (z >> 31);
}

static uint64_t mask_w(int w)
{
	return w >= 64 ? ~0ULL : (1ULL << (unsigned)w) - 1ULL;
}

static uint64_t ref_pext(uint64_t x, uint64_t m, int w)
{
	uint64_t r = 0;
	int i, j = 0;
	for (i = 0; i < w; i++)
		if ((m >> i) & 1ULL) {
			if ((x >> i) & 1ULL)
				r |= 1ULL << j;
			j++;
		}
	return r;
}

static uint64_t ref_pdep(uint64_t x, uint64_t m, int w)
{
	uint64_t r = 0;
	int i, j = 0;
	for (i = 0; i < w; i++)
		if ((m >> i) & 1ULL) {
			if ((x >> j) & 1ULL)
				r |= 1ULL << i;
			j++;
		}
	return r;
}

static int64_t eval_feg(const struct ctil_feg_expr *e, int w, const int64_t *vars)
{
	uint64_t m = mask_w(w);
	int64_t *v = calloc((size_t)(e->n ? e->n : 1), sizeof *v);
	int32_t i;
	int64_t res;

	for (i = 0; i < e->n; i++) {
		uint8_t op = e->op[i];
		uint64_t a = (e->a[i] >= 0 && op != FEG_VAR) ? ((uint64_t)v[e->a[i]] & m) : 0;
		uint64_t b = (e->b[i] >= 0) ? ((uint64_t)v[e->b[i]] & m) : 0;
		uint64_t r = 0;
		switch (op) {
		case FEG_CONST: r = (uint64_t)e->ki[i]; break;
		case FEG_VAR:   r = (uint64_t)vars[e->a[i]]; break;
		case FEG_ADD:   r = a + b; break;
		case FEG_SUB:   r = a - b; break;
		case FEG_MUL:   r = a * b; break;
		case FEG_AND:   r = a & b; break;
		case FEG_OR:    r = a | b; break;
		case FEG_XOR:   r = a ^ b; break;
		case FEG_NEG:   r = (uint64_t)(-(int64_t)a); break;
		case FEG_NOT:   r = ~a; break;
		case FEG_ANDN:  r = (~a) & b; break;
		case FEG_SHL:   r = (b < (uint64_t)w) ? (a << b) : 0ULL; break;
		case FEG_SHR:   r = (b < (uint64_t)w) ? (a >> b) : 0ULL; break;
		default:        r = 0; break;
		}
		v[i] = (int64_t)(r & m);
	}
	res = e->root >= 0 ? v[e->root] : 0;
	free(v);
	return res;
}

static void test_const_holes(void)
{
	static const int widths[] = { 8, 16, 32, 64 };
	int wi, i;

	for (wi = 0; wi < 4; wi++) {
		int w = widths[wi];
		uint64_t m = mask_w(w);
		int64_t pts[CTIL_RULES_P], y[CTIL_RULES_P];
		int64_t a = 0, b = 0;
		uint64_t k = 0;

		ctil_rules_points(1, w, pts);

		/* Affine: y = 37 * x + 19 mod 2^w */
		for (i = 0; i < CTIL_RULES_P; i++)
			y[i] = (int64_t)((37ULL * (uint64_t)pts[i] + 19ULL) & m);
		CHECK(ctil_holes_affine(pts, y, CTIL_RULES_P, w, &a, &b) == 1, "affine 37*x+19 solved");
		CHECK((uint64_t)a == (37ULL & m) && (uint64_t)b == (19ULL & m), "affine a=37 b=19 exact");

		/* Affine negative slope: y = 100 - x mod 2^w */
		for (i = 0; i < CTIL_RULES_P; i++)
			y[i] = (int64_t)((100ULL - (uint64_t)pts[i]) & m);
		CHECK(ctil_holes_affine(pts, y, CTIL_RULES_P, w, &a, &b) == 1, "affine 100-x solved");
		CHECK((uint64_t)a == m && (uint64_t)b == (100ULL & m), "affine a=-1 b=100 exact");

		/* Reject nonlinear x^2 */
		for (i = 0; i < CTIL_RULES_P; i++)
			y[i] = (int64_t)(((uint64_t)pts[i] * (uint64_t)pts[i]) & m);
		CHECK(ctil_holes_affine(pts, y, CTIL_RULES_P, w, &a, &b) == 0, "affine rejects x^2");

		/* XOR, AND, OR */
		{
			uint64_t kx = 0x5a5a5a5a12345678ULL & m;
			uint64_t ka = 0x0f0f0f0f00ff00ffULL & m;
			uint64_t ko = 0x8000000000000001ULL & m;
			if (!kx) kx = 5;
			if (!ka || ka == m) ka = 0x0f & m;
			if (!ko || ko == m) ko = 0x81 & m;

			for (i = 0; i < CTIL_RULES_P; i++) y[i] = (int64_t)(((uint64_t)pts[i] ^ kx) & m);
			CHECK(ctil_holes_xor(pts, y, CTIL_RULES_P, w, &k) == 1 && k == kx, "xor hole exact");

			for (i = 0; i < CTIL_RULES_P; i++) y[i] = (int64_t)(((uint64_t)pts[i] & ka) & m);
			CHECK(ctil_holes_and(pts, y, CTIL_RULES_P, w, &k) == 1 && k == ka, "and hole exact");

			for (i = 0; i < CTIL_RULES_P; i++) y[i] = (int64_t)(((uint64_t)pts[i] | ko) & m);
			CHECK(ctil_holes_or(pts, y, CTIL_RULES_P, w, &k) == 1 && k == ko, "or hole exact");
		}
	}
}

static void test_pext_pdep(void)
{
	static const uint64_t masks32[] = {
		0x55555555ULL, 0xaaaaaaaaULL, 0x0f00f00fULL, 0x81818181ULL, 0x00ff00ffULL
	};
	int64_t pts[CTIL_RULES_P], y[CTIL_RULES_P];
	int mi, i;

	ctil_rules_points(1, 32, pts);
	for (mi = 0; mi < 5; mi++) {
		uint64_t want = masks32[mi], got = 0;
		int src[64], dst[64], nb = 0;

		for (i = 0; i < CTIL_RULES_P; i++)
			y[i] = (int64_t)ref_pext((uint64_t)pts[i], want, 32);
		CHECK(ctil_holes_pext(pts, y, CTIL_RULES_P, 32, &got, src, dst, &nb) == 1, "pext solved");
		CHECK(got == want, "pext mask exact");

		for (i = 0; i < CTIL_RULES_P; i++)
			y[i] = (int64_t)ref_pdep((uint64_t)pts[i], want, 32);
		CHECK(ctil_holes_pdep(pts, y, CTIL_RULES_P, 32, &got, src, dst, &nb) == 1, "pdep solved");
		CHECK(got == want, "pdep mask exact");
	}
}

static void test_gf2_affine(void)
{
	uint8_t lut[256], imm = 0;
	uint64_t mat = 0;
	int x, t;

	/* 1. Bit-reverse of a byte */
	for (x = 0; x < 256; x++) {
		uint8_t r = 0;
		int b;
		for (b = 0; b < 8; b++)
			if ((x >> b) & 1)
				r |= (uint8_t)(1U << (7 - b));
		lut[x] = r;
	}
	CHECK(ctil_holes_gf2_affine(lut, &mat, &imm) == 1 && imm == 0, "gf2 byte bit-reverse solved");
	for (x = 0; x < 256; x++)
		CHECK(ctil_holes_gf2_eval((uint8_t)x, mat, imm) == lut[x], "gf2 bit-reverse eval exact");

	/* 2. AES-style affine map: x ^ rol(x,1) ^ rol(x,2) ^ rol(x,3) ^ rol(x,4) ^ 0x63 */
	for (x = 0; x < 256; x++) {
		uint8_t u = (uint8_t)x;
		uint8_t r = (uint8_t)(u ^ ((u << 1) | (u >> 7)) ^ ((u << 2) | (u >> 6)) ^
		                      ((u << 3) | (u >> 5)) ^ ((u << 4) | (u >> 4)) ^ 0x63U);
		lut[x] = r;
	}
	CHECK(ctil_holes_gf2_affine(lut, &mat, &imm) == 1 && imm == 0x63U, "gf2 AES affine solved");

	/* 3. 20 random GF(2) affine maps recovered identically */
	for (t = 0; t < 20; t++) {
		uint64_t want_m = rng_next();
		uint8_t want_i = (uint8_t)(rng_next() & 0xffU);
		for (x = 0; x < 256; x++)
			lut[x] = ctil_holes_gf2_eval((uint8_t)x, want_m, want_i);
		CHECK(ctil_holes_gf2_affine(lut, &mat, &imm) == 1 && mat == want_m && imm == want_i,
		      "random gf2 affine recovered exactly");
	}

	/* 4. Nonlinear byte function x*x mod 256 MUST be rejected */
	for (x = 0; x < 256; x++)
		lut[x] = (uint8_t)((x * x) & 0xff);
	CHECK(ctil_holes_gf2_affine(lut, &mat, &imm) == 0, "gf2 rejects nonlinear x*x");

	/* 5. General 32-bit word GF(2) affine: bswap32 */
	{
		uint64_t basis[32], rows[32];
		int j;
		for (j = 0; j < 32; j++) {
			uint32_t u = 1U << j;
			basis[j] = ((u & 0xffU) << 24) | ((u & 0xff00U) << 8) |
			           ((u & 0xff0000U) >> 8) | ((u >> 24) & 0xffU);
		}
		ctil_holes_gf2_word(32, 0, basis, rows);
		for (t = 0; t < 32; t++) {
			uint32_t u = (uint32_t)rng_next();
			uint32_t want = ((u & 0xffU) << 24) | ((u & 0xff00U) << 8) |
			                ((u & 0xff0000U) >> 8) | ((u >> 24) & 0xffU);
			CHECK(ctil_holes_gf2_word_eval(32, u, 0, rows) == want, "gf2_word bswap32 exact");
		}
	}
}

static void test_snipdb(void)
{
	struct ctil_snipdb db1, db2;
	int64_t pts1[CTIL_RULES_P], pts2[2 * CTIL_RULES_P], tgt[CTIL_RULES_P];
	struct ctil_snip_hit hits[8];
	int i, nh;

	/* 1-input 16-bit snippet DB */
	ctil_snipdb_build(&db1, 1, 16, 2, 1);
	ctil_rules_points(1, 16, pts1);

	/* Exact O(1) lookup: blsr = x & (x - 1) */
	for (i = 0; i < CTIL_RULES_P; i++) {
		uint64_t x = (uint64_t)pts1[i] & 0xffffULL;
		tgt[i] = (int64_t)(x & (x - 1ULL));
	}
	{
		int64_t t = ctil_snipdb_lookup(&db1, tgt);
		CHECK(t >= 0 && db1.bk.cost[t] == 1, "snipdb O(1) finds blsr at cost 1");
	}

	/* Hole lookup: 37*x + 19 mod 2^16 */
	for (i = 0; i < CTIL_RULES_P; i++)
		tgt[i] = (int64_t)((37ULL * (uint64_t)pts1[i] + 19ULL) & 0xffffULL);
	nh = ctil_snipdb_lookup_holes(&db1, tgt, hits, 8);
	CHECK(nh >= 1, "snipdb_lookup_holes finds affine fit for 37*x+19");
	if (nh >= 1) {
		struct ctil_feg_expr ex;
		int ok = 1;
		ctil_snip_hit_expr(&db1, &hits[0], &ex);
		for (i = 0; i < 64; i++) {
			int64_t v[1] = { (int64_t)(rng_next() & 0xffffULL) };
			int64_t want = (int64_t)((37ULL * (uint64_t)v[0] + 19ULL) & 0xffffULL);
			if (eval_feg(&ex, 16, v) != want) {
				ok = 0;
				break;
			}
		}
		CHECK(ok, "materialized affine hit matches 37*x+19 on 64 fresh points");
		ctil_feg_expr_free(&ex);
	}

	/* Hole lookup: pext(x, 0x5555) materialized as shift/mask bitmoves */
	for (i = 0; i < CTIL_RULES_P; i++)
		tgt[i] = (int64_t)ref_pext((uint64_t)pts1[i], 0x5555ULL, 16);
	nh = ctil_snipdb_lookup_holes(&db1, tgt, hits, 8);
	{
		int found_pext = 0;
		for (i = 0; i < nh; i++) {
			if (hits[i].kind == SNIP_PEXT && (uint64_t)hits[i].a == 0x5555ULL) {
				struct ctil_feg_expr ex;
				int k, ok = 1;
				ctil_snip_hit_expr(&db1, &hits[i], &ex);
				for (k = 0; k < 64; k++) {
					int64_t v[1] = { (int64_t)(rng_next() & 0xffffULL) };
					if (eval_feg(&ex, 16, v) != (int64_t)ref_pext((uint64_t)v[0], 0x5555ULL, 16)) {
						ok = 0;
						break;
					}
				}
				CHECK(ok, "materialized pext hit matches on 64 fresh points");
				ctil_feg_expr_free(&ex);
				found_pext = 1;
				break;
			}
		}
		CHECK(found_pext, "snipdb_lookup_holes finds pext(x, 0x5555)");
	}
	ctil_snipdb_free(&db1);

	/* 2-input 16-bit snippet DB: exact O(1) lookup of ~a & b (andn) */
	ctil_snipdb_build(&db2, 2, 16, 1, 1);
	ctil_rules_points(2, 16, pts2);
	for (i = 0; i < CTIL_RULES_P; i++)
		tgt[i] = (int64_t)((~(uint64_t)pts2[i] & (uint64_t)pts2[CTIL_RULES_P + i]) & 0xffffULL);
	{
		int64_t t = ctil_snipdb_lookup(&db2, tgt);
		CHECK(t >= 0 && db2.bk.cost[t] == 1, "snipdb 2-in O(1) finds andn at cost 1");
	}
	ctil_snipdb_free(&db2);
}

int main(void)
{
	test_const_holes();
	test_pext_pdep();
	test_gf2_affine();
	test_snipdb();
	if (failures) {
		fprintf(stderr, "ctil_holes_test: %d failures\n", failures);
		return 1;
	}
	printf("ctil_holes_test: ok\n");
	return 0;
}
