/* feg.h - flat-array C e-graph for equality saturation (port of ucas src/egraph.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Self-contained C99 flat-array e-graph with union-find, FNV-1a open-addressing
 * hash-consing, congruence-closure rebuild, constant folding, shift-to-mul,
 * bidirectional rule matching/instantiation, and cost-guided extraction.
 * Compile with -DCTIL_FEG_STANDALONE to link without the ctil Lisp runtime
 * (used by tests/ctil/feg_diff.c against ucas/src/egraph.c).
 */
#ifndef CTIL_FEG_H
#define CTIL_FEG_H

#include <stddef.h>
#include <stdint.h>

enum ctil_feg_op {
	FEG_NONE = 0,
	FEG_CONST,   /* ki = value (masked to width) */
	FEG_VAR,     /* a = var id */
	FEG_ADD,     /* a + b */
	FEG_SUB,     /* a - b */
	FEG_MUL,     /* a * b */
	FEG_AND,     /* a & b */
	FEG_OR,      /* a | b */
	FEG_XOR,     /* a ^ b */
	FEG_SHL,     /* a << b */
	FEG_SHR,     /* logical a >> b */
	FEG_SAR,     /* arithmetic a >> b */
	FEG_NEG,     /* -a */
	FEG_NOT,     /* ~a */
	FEG_ANDN,    /* ~a & b */
	FEG_WRAP,    /* wrap(a=width, b=val) */
	FEG_SEXT,    /* sext(a=width, b=val) */
	FEG_NOPS
};

#define FEG_MAXPVAR   8
#define FEG_DEF_NODES 16384
#define FEG_DEF_MATCH 300

struct ctil_feg_node {
	uint8_t op;
	int32_t a, b;   /* child class ids (or var id / width for VAR/WRAP/SEXT) */
	int64_t ki;     /* constant value for FEG_CONST */
	int32_t cid;    /* owning class id (pre-union) */
	int32_t next;   /* next node in same class list (-1 = end) */
};

/* Pattern tree node for rewrite rules (stored in flat array, root = last or index). */
struct ctil_feg_pnode {
	uint8_t op;     /* FEG_NOPS = pattern variable (index in a) */
	int32_t a, b;   /* child pattern indices, or var idx / width */
	int64_t ki;     /* constant value when op == FEG_CONST */
};

#define FEG_PAT_VAR FEG_NOPS

struct ctil_feg_rule {
	const struct ctil_feg_pnode *lhs;
	int32_t lhs_root;
	const struct ctil_feg_pnode *rhs;
	int32_t rhs_root;
	uint8_t both;       /* 1 = also apply rhs -> lhs */
	uint8_t enabled;    /* 1 = active */
};

struct ctil_feg {
	int width;          /* bit width for constant folding (8, 16, 32, 64) */
	uint64_t mask;      /* bit mask for width */
	int shift_to_mul;   /* 1 = union (x << k) with (x * 2^k) like ucas */

	struct ctil_feg_node *nd;
	int32_t nnd, capnd;

	int32_t *uf;        /* union-find parent, size capcls */
	int32_t *head;      /* per-class head node index (-1 = empty) */
	int32_t *tail;      /* per-class tail node index (-1 = empty) */
	uint8_t *has_k;     /* per-class known constant flag */
	int64_t *kv;        /* per-class constant value */
	int32_t ncls, capcls;

	int32_t *ht;        /* hash-cons table: index+1 into nd[] (0 = empty) */
	uint32_t htcap;     /* power of 2 */
	uint32_t htused;

	int32_t max_nodes;
	int32_t match_cap;
};

/* Extracted expression DAG (topological, operands precede users). */
struct ctil_feg_expr {
	uint8_t *op;
	int32_t *a, *b;
	int64_t *ki;
	int32_t n, cap;
	int32_t root;
	int64_t cost;
};

void ctil_feg_init(struct ctil_feg *g, int width, int32_t max_nodes);
void ctil_feg_free(struct ctil_feg *g);

int32_t ctil_feg_find(struct ctil_feg *g, int32_t c);
int32_t ctil_feg_add_const(struct ctil_feg *g, int64_t v);
int32_t ctil_feg_add_var(struct ctil_feg *g, int32_t var_id);
int32_t ctil_feg_add_node(struct ctil_feg *g, uint8_t op, int32_t a, int32_t b, int64_t ki);
int ctil_feg_union(struct ctil_feg *g, int32_t a, int32_t b);
int ctil_feg_rebuild(struct ctil_feg *g);

/* Saturate for up to max_rounds using rules[0..nrules-1]. Returns rounds run. */
int ctil_feg_saturate(struct ctil_feg *g, const struct ctil_feg_rule *rules,
                      int nrules, int max_rounds);

/* Count distinct live root classes. */
int32_t ctil_feg_nclasses(struct ctil_feg *g);

/* Extract minimum-cost expression for class root given per-op costs (NULL = unit cost). */
void ctil_feg_extract(struct ctil_feg *g, int32_t root, const int32_t *op_cost,
                      struct ctil_feg_expr *out);
/* Extract up to max_alts cheapest distinct root-node expressions in class root. */
int ctil_feg_extract_alts(struct ctil_feg *g, int32_t root, const int32_t *op_cost,
                          struct ctil_feg_expr *alts, int max_alts);
void ctil_feg_expr_free(struct ctil_feg_expr *e);

/* Helper: wrap/mask v to width bits (unsigned modular value). */
int64_t ctil_feg_norm(int width, int64_t v);
int64_t ctil_feg_sext(int width, int64_t v);

#ifndef CTIL_FEG_STANDALONE
void feg_init(void);
#endif

#endif
