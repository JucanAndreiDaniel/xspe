/* fuse.h - DAG fusion cover, range analysis, and demanded-bit analysis
 * (port of ucas src/fuse.h and src/fuse.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compile with -DCTIL_FUSE_STANDALONE to link without the ctil Lisp runtime
 * (used by tests/ctil/fuse_diff.c against ucas/src/fuse.c).
 */
#ifndef CTIL_FUSE_H
#define CTIL_FUSE_H

#include <stddef.h>
#include <stdint.h>

#define CTIL_FUSE_MAXP    6
#define CTIL_FUSE_MAXFUSE 64
#define CTIL_FUSE_MAXCUT  24

enum ctil_fop {
	FOP_NONE = 0,
	FOP_CONST,
	FOP_VAR,
	FOP_ADD,
	FOP_SUB,
	FOP_MUL,
	FOP_DIV,
	FOP_MOD,
	FOP_AND,
	FOP_OR,
	FOP_XOR,
	FOP_SHL,
	FOP_SHR,
	FOP_NEG,
	FOP_NOT,
	FOP_MIN,
	FOP_MAX,
	FOP_SEL,
	FOP_WRAP,
	FOP_NOPS
};

enum ctil_fpkind {
	CFP_INT = 0,
	CFP_FLOAT,
	CFP_CONST,
	CFP_ANY,
	CFP_LANE
};

/* Pattern tree node for a fusion rule (flat array, operands precede users). */
struct ctil_fpat_node {
	uint8_t op;       /* FOP_VAR -> param slot in a[0]; FOP_CONST -> ki/kr */
	uint8_t fp;       /* 1 = float pattern node */
	uint8_t isbool;   /* 1 = bool pattern node */
	int32_t a[3];     /* child pattern indices (-1 = unused), or param slot */
	int64_t ki;
	double kr;
};

struct ctil_fusion {
	int id;
	int np;
	uint8_t pkind[CTIL_FUSE_MAXP];
	uint8_t pbits[CTIL_FUSE_MAXP];
	uint8_t psgn[CTIL_FUSE_MAXP];
	const struct ctil_fpat_node *pat;
	int32_t pat_root;
	int lut;          /* >0: k-input bitwise logic LUT (1..6) */
	float price;      /* fusion cost (scalar / fp32) */
	float price_f64;  /* fusion cost for fp64 (if <=0, uses price) */
	float latency;    /* fusion latency for critical path (if <0, uses price) */
	uint8_t contract; /* requires !nocontract */
	uint64_t users;   /* source modifier: class bitmask of allowed users */
	uint64_t makers;  /* result modifier: class bitmask of allowed makers */
};

struct ctil_fgraph {
	int n;
	uint8_t *op;
	uint8_t *fp;
	uint8_t *f64;
	uint8_t *isk;
	uint8_t *uns;
	uint8_t *isbool;
	uint8_t *nocontract;
	uint8_t *pinned;
	uint8_t *islane;
	int64_t *kv;
	double *kr;
	int (*arg)[3];
	int *uses;
	float *own;
	float *own0;
	int *cls;
	float *eff;
	int *fz;          /* fusion index (into fl[]) covering node, or -1 */
	int *by;          /* root node index that absorbed this interior node, or -1 */
	int64_t *lo;      /* range analysis lower bound */
	int64_t *hi;      /* range analysis upper bound */
	uint8_t *ranged;  /* 1 when lo/hi are valid */
	uint64_t *dem;    /* demanded-bit mask per node */
	int *wrap_w;      /* for FOP_WRAP: wrap width (1..64), else 0 */
};

void ctil_fg_init(struct ctil_fgraph *g, int n);
void ctil_fg_free(struct ctil_fgraph *g);

/* Interval range propagation over topological DAG (matches ucas/src/fuse.c:fg_ranges). */
void ctil_fg_ranges(struct ctil_fgraph *g, const int64_t *tlo, const int64_t *thi);

/* Backward demanded-bit mask propagation (matches ucas/src/fuse.c:fg_demanded). */
void ctil_fg_demanded(struct ctil_fgraph *g, const int *width);

/* Exact DAG cover with pattern fusions, modifiers, and k-feasible LUT cuts
 * (matches ucas/src/fuse.c:fg_cover). Returns total cover cost. */
float ctil_fg_cover(struct ctil_fgraph *g, const struct ctil_fusion *fl, int nfl);

/* Critical-path latency of a covered DAG (matches ucas/src/fuse.c:fuse_cover_path). */
float ctil_fg_cover_path(const struct ctil_fgraph *g, const struct ctil_fusion *fl,
                         const float *node_lat);

#ifndef CTIL_FUSE_STANDALONE
void fuse_init(void);
#endif

#endif
