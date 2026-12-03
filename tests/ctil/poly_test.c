/* poly_test.c - standalone verification & exhaustive soundness test for poly.c.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Tests modular polynomial identity expansion (w = 8, 16, 32, 64),
 * falling-factorial divisibility via Stirling numbers (ff_zero),
 * opaque atom sharing, wrap/sext transparency, and exhaustive soundness +
 * completeness over Z / 16 Z on 100 random bivariate polynomials.
 */
#include "poly.h"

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

static uint64_t rng_st = 0x123456789abcdef1ULL;

static uint64_t rng_next(void)
{
	uint64_t z = (rng_st += 0x9e3779b97f4a7c15ULL);
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
	z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
	return z ^ (z >> 31);
}

static void test_monomial_identities(void)
{
	struct ctil_poly_result r;

	/* (a + b)^2 == a^2 + 2ab + b^2 mod 2^64 */
	{
		const struct ctil_pnode a[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_VAR, 1, -1, 0 },
			{ POP_ADD, 0, 1, 0 },
			{ POP_MUL, 2, 2, 0 }
		};
		const struct ctil_pnode b[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_VAR, 1, -1, 0 },
			{ POP_CONST, -1, -1, 2 },
			{ POP_MUL, 0, 0, 0 },
			{ POP_MUL, 0, 1, 0 },
			{ POP_MUL, 2, 4, 0 },
			{ POP_MUL, 1, 1, 0 },
			{ POP_ADD, 3, 5, 0 },
			{ POP_ADD, 7, 6, 0 }
		};
		CHECK(ctil_poly_identity(a, 4, 3, b, 9, 8, 64, &r) == CTIL_POLY_IDENTICAL,
		      "(a+b)^2 == a^2 + 2ab + b^2 mod 2^64");
		CHECK(r.deg == 2 && r.natoms == 2, "deg=2, natoms=2");
	}

	/* ~a * ~b == a*b + a + b + 1 mod 2^64 */
	{
		const struct ctil_pnode a[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_VAR, 1, -1, 0 },
			{ POP_NOT, 0, -1, 0 },
			{ POP_NOT, 1, -1, 0 },
			{ POP_MUL, 2, 3, 0 }
		};
		const struct ctil_pnode b[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_VAR, 1, -1, 0 },
			{ POP_CONST, -1, -1, 1 },
			{ POP_MUL, 0, 1, 0 },
			{ POP_ADD, 3, 0, 0 },
			{ POP_ADD, 4, 1, 0 },
			{ POP_ADD, 5, 2, 0 }
		};
		CHECK(ctil_poly_identity(a, 5, 4, b, 7, 6, 64, &r) == CTIL_POLY_IDENTICAL,
		      "~a * ~b == ab + a + b + 1 mod 2^64");
	}

	/* (a << 3) + a == a * 9 mod 2^32, with transparent wrap(64, ...) */
	{
		const struct ctil_pnode a[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_WRAP, 0, 64, 0 },
			{ POP_SHL, 1, -1, 3 },
			{ POP_ADD, 2, 0, 0 }
		};
		const struct ctil_pnode b[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_CONST, -1, -1, 9 },
			{ POP_MUL, 0, 1, 0 }
		};
		CHECK(ctil_poly_identity(a, 4, 3, b, 3, 2, 32, &r) == CTIL_POLY_IDENTICAL,
		      "(wrap(64,a)<<3) + a == a*9 mod 2^32");
	}
}

static void test_falling_factorials(void)
{
	struct ctil_poly_result r;
	const struct ctil_pnode z[] = { { POP_CONST, -1, -1, 0 } };

	/* 128 * (x^2 + x) == 0 mod 2^8 (falling factorial: 128 * 2! = 256) */
	{
		const struct ctil_pnode p[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_MUL, 0, 0, 0 },
			{ POP_ADD, 1, 0, 0 },
			{ POP_CONST, -1, -1, 128 },
			{ POP_MUL, 3, 2, 0 }
		};
		CHECK(ctil_poly_identity(p, 5, 4, z, 1, 0, 8, &r) == CTIL_POLY_FALLING_ZERO,
		      "128*(x^2+x) == 0 mod 2^8 via falling factorials");
	}

	/* 64 * (x^2 + x) != 0 mod 2^8 (at x=1, 64*2 = 128) */
	{
		const struct ctil_pnode p[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_MUL, 0, 0, 0 },
			{ POP_ADD, 1, 0, 0 },
			{ POP_CONST, -1, -1, 64 },
			{ POP_MUL, 3, 2, 0 }
		};
		CHECK(ctil_poly_identity(p, 5, 4, z, 1, 0, 8, &r) == CTIL_POLY_UNKNOWN,
		      "64*(x^2+x) != 0 mod 2^8");
	}

	/* (1ULL << 63) * (x^2 - x) == 0 mod 2^64 */
	{
		const struct ctil_pnode p[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_MUL, 0, 0, 0 },
			{ POP_SUB, 1, 0, 0 },
			{ POP_CONST, -1, -1, (int64_t)(1ULL << 63) },
			{ POP_MUL, 3, 2, 0 }
		};
		CHECK(ctil_poly_identity(p, 5, 4, z, 1, 0, 64, &r) == CTIL_POLY_FALLING_ZERO,
		      "2^63*(x^2-x) == 0 mod 2^64 via falling factorials");
	}

	/* 2^14 * (x^2 + x) * (y^2 + y) == 0 mod 2^16 (2^14 * 2! * 2! = 2^16) */
	{
		const struct ctil_pnode p[] = {
			{ POP_VAR, 0, -1, 0 },
			{ POP_VAR, 1, -1, 0 },
			{ POP_MUL, 0, 0, 0 },
			{ POP_ADD, 2, 0, 0 },
			{ POP_MUL, 1, 1, 0 },
			{ POP_ADD, 4, 1, 0 },
			{ POP_MUL, 3, 5, 0 },
			{ POP_CONST, -1, -1, 16384 },
			{ POP_MUL, 7, 6, 0 }
		};
		CHECK(ctil_poly_identity(p, 9, 8, z, 1, 0, 16, &r) == CTIL_POLY_FALLING_ZERO,
		      "2^14*(x^2+x)*(y^2+y) == 0 mod 2^16");
	}
}

static uint64_t eval_pnode(const struct ctil_pnode *p, int n, uint64_t x, uint64_t y, uint64_t mask)
{
	uint64_t v[64];
	int i;

	for (i = 0; i < n; i++) {
		switch (p[i].op) {
		case POP_CONST: v[i] = (uint64_t)p[i].ki & mask; break;
		case POP_VAR:   v[i] = (p[i].a == 0 ? x : y) & mask; break;
		case POP_ADD:   v[i] = (v[p[i].a] + v[p[i].b]) & mask; break;
		case POP_SUB:   v[i] = (v[p[i].a] - v[p[i].b]) & mask; break;
		case POP_MUL:   v[i] = (v[p[i].a] * v[p[i].b]) & mask; break;
		case POP_NEG:   v[i] = (0ULL - v[p[i].a]) & mask; break;
		case POP_NOT:   v[i] = (~v[p[i].a]) & mask; break;
		default:        v[i] = 0; break;
		}
	}
	return v[n - 1];
}

/* Exhaustive soundness & completeness check over Z / 16 Z */
static void test_exhaustive_mod16(void)
{
	const struct ctil_pnode z[] = { { POP_CONST, -1, -1, 0 } };
	int t;

	for (t = 0; t < 100; t++) {
		struct ctil_pnode p[32];
		int n = 0, x, y, all_zero = 1, got;
		int m, nterms = 1 + (int)(rng_next() % 4);
		int acc = -1;

		p[n++] = (struct ctil_pnode){ POP_VAR, 0, -1, 0 };
		p[n++] = (struct ctil_pnode){ POP_VAR, 1, -1, 0 };

		for (m = 0; m < nterms; m++) {
			/* Build random term c * x^ex * y^ey with small exponents (0..3) */
			int64_t c = (int64_t)(rng_next() & 15ULL);
			int ex = (int)(rng_next() % 4);
			int ey = (int)(rng_next() % 3);
			int cur = n;
			p[n++] = (struct ctil_pnode){ POP_CONST, -1, -1, c };
			while (ex-- > 0) {
				p[n] = (struct ctil_pnode){ POP_MUL, cur, 0, 0 };
				cur = n++;
			}
			while (ey-- > 0) {
				p[n] = (struct ctil_pnode){ POP_MUL, cur, 1, 0 };
				cur = n++;
			}
			if (acc < 0)
				acc = cur;
			else {
				p[n] = (struct ctil_pnode){ POP_ADD, acc, cur, 0 };
				acc = n++;
			}
		}

		for (x = 0; x < 16 && all_zero; x++)
			for (y = 0; y < 16 && all_zero; y++)
				if (eval_pnode(p, n, (uint64_t)x, (uint64_t)y, 15ULL) != 0)
					all_zero = 0;

		got = ctil_poly_identity(p, n, acc, z, 1, 0, 4, NULL) != CTIL_POLY_UNKNOWN;
		if (got != all_zero) {
			fprintf(stderr, "FAIL: mod 16 mismatch case %d (got=%d all_zero=%d)\n",
			        t, got, all_zero);
			failures++;
		}
	}
}

int main(void)
{
	test_monomial_identities();
	test_falling_factorials();
	test_exhaustive_mod16();
	if (failures) {
		fprintf(stderr, "ctil_poly_test: %d failures\n", failures);
		return 1;
	}
	printf("ctil_poly_test: ok\n");
	return 0;
}
