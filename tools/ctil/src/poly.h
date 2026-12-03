/* poly.h - exact modular polynomial identity prover mod 2^w
 * (port of ucas src/stoch.c: poly_identity, ff_zero).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Expands two expressions as multivariate polynomials over Z / 2^w Z (1..64 bits)
 * in their variables and total opaque subterms, then checks whether their
 * difference is identically zero in the monomial basis or vanishes at every
 * integer point via Stirling/falling-factorial divisibility (2^w | c * prod j_k!).
 *
 * Compile with -DCTIL_POLY_STANDALONE to link without the ctil Lisp runtime.
 */
#ifndef CTIL_POLY_H
#define CTIL_POLY_H

#include <stddef.h>
#include <stdint.h>

#define CTIL_PI_MAXV 16
#define CTIL_PI_MAXT 4096
#define CTIL_PI_MAXE 63

enum ctil_pop {
	POP_CONST = 0,  /* ki = constant value */
	POP_VAR,        /* a = unknown atom id (identical ids represent the same subterm) */
	POP_ADD,        /* a + b */
	POP_SUB,        /* a - b */
	POP_MUL,        /* a * b */
	POP_NEG,        /* -a */
	POP_NOT,        /* ~a == -a - 1 (mod 2^w) */
	POP_SHL,        /* a << ki (constant shift 0 <= ki < 64) */
	POP_WRAP,       /* wrap(imm=b, a): ring homomorphism when imm >= width */
	POP_SEXT        /* sext(imm=b, a): preserves low width bits when imm >= width */
};

struct ctil_pnode {
	uint8_t op;
	int32_t a, b;   /* child node indices (or var/atom id for POP_VAR, width for WRAP/SEXT) */
	int64_t ki;     /* constant value for POP_CONST or shift count for POP_SHL */
};

enum ctil_poly_kind {
	CTIL_POLY_UNKNOWN = 0,      /* not proved equal (do not refute; fall through to SAT) */
	CTIL_POLY_IDENTICAL = 1,    /* identical canonical polynomial mod 2^w */
	CTIL_POLY_FALLING_ZERO = 2  /* difference vanishes mod 2^w in falling-factorial basis */
};

struct ctil_poly_result {
	int kind;       /* enum ctil_poly_kind */
	int deg;        /* max total degree of the two polynomials */
	int natoms;     /* number of distinct unknowns */
};

/* Check whether expressions A and B are identically equal mod 2^width (1 <= width <= 64).
 * Returns enum ctil_poly_kind (nonzero iff proved equal for every input). */
int ctil_poly_identity(const struct ctil_pnode *a, int na, int root_a,
                       const struct ctil_pnode *b, int nb, int root_b,
                       int width, struct ctil_poly_result *out);

#ifndef CTIL_POLY_STANDALONE
void poly_init(void);
#endif

#endif
