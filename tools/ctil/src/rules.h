/* rules.h - Ruler-style observational-equivalence rule inference
 * (port of ucas src/find.c: snip_points, enumerate_level, F.rc, rstep/rderived).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Enumerates bitvector expressions by cost on 32 fixed test points, harvests
 * dearer-collides-with-cheaper pairs (observational equivalence candidates),
 * and filters redundant candidates via 2-step forward rewriting (rderived).
 * Every candidate is then proved by SAT before entering the e-graph.
 *
 * Compile with -DCTIL_RULES_STANDALONE to link without the ctil Lisp runtime.
 */
#ifndef CTIL_RULES_H
#define CTIL_RULES_H

#include "feg.h"

#include <stddef.h>
#include <stdint.h>

#define CTIL_RULES_P     32
#define CTIL_RULES_MAXLV 16

/* Bank operations (matching FEG opcodes plus BMI1 macros) */
enum ctil_rop {
	ROP_VAR = 0,
	ROP_CONST,
	ROP_ADD,
	ROP_SUB,
	ROP_MUL,
	ROP_AND,
	ROP_OR,
	ROP_XOR,
	ROP_SHL,
	ROP_SHR,
	ROP_NEG,
	ROP_NOT,
	ROP_ANDN,   /* ~a & b */
	ROP_BLSR,   /* a & (a - 1) */
	ROP_BLSI,   /* a & -a */
	ROP_BLSMSK, /* a ^ (a - 1) */
	ROP_NOPS
};

struct ctil_rcand {
	uint8_t op;
	uint32_t a, b;   /* bank indices for lhs = op(a, b) */
	uint32_t ex;     /* bank index for cheaper rhs */
	uint8_t cost_l;
	uint8_t cost_r;
};

struct ctil_rbank {
	int nin;
	int width;
	int bmi1;
	uint64_t mask;

	uint8_t *op;
	uint32_t *a, *b;
	uint8_t *cost;
	int64_t *col;    /* n * CTIL_RULES_P */
	uint32_t n, cap;
	uint32_t lvl[CTIL_RULES_MAXLV + 1];
	int nlv;

	uint32_t *ht;
	uint32_t htcap;

	struct ctil_rcand *rc;
	uint32_t nrc, caprc;
	uint32_t max_cands;
};

/* Deterministic 32 test points for nin (1..3) inputs of width w (8/16/32/64). */
void ctil_rules_points(int nin, int w, int64_t *out);

void ctil_rbank_init(struct ctil_rbank *bk, int nin, int width, int bmi1, uint32_t max_cands);
void ctil_rbank_free(struct ctil_rbank *bk);

/* Enumerate up to max_cost (1..4) and harvest collision candidates into bk->rc. */
void ctil_rbank_enumerate(struct ctil_rbank *bk, int max_cost);

/* Materialize bank entry t (or candidate lhs op(a,b)) as a flat FEG expression. */
void ctil_rbank_expr(const struct ctil_rbank *bk, uint32_t t, struct ctil_feg_expr *out);
void ctil_rbank_cand_lhs(const struct ctil_rbank *bk, const struct ctil_rcand *c,
                         struct ctil_feg_expr *out);

/* 2-step forward derivability check (port of ucas/src/find.c:rstep + rderived).
 * Returns 1 if lhs rewrites to rhs in <= 2 steps under rules[0..nrules-1]. */
int ctil_rules_derived(const struct ctil_feg_expr *lhs, const struct ctil_feg_expr *rhs,
                       const struct ctil_feg_rule *rules, int nrules, int width);

#ifndef CTIL_RULES_STANDALONE
void rules_init(void);
#endif

#endif
