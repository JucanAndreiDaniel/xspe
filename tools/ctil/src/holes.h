/* holes.h - constant-hole template solvers, GF(2) affine solver, pext/pdep,
 * and O(1) snippet DB lookup (port of ucas src/find.c & src/cf_synth.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compile with -DCTIL_HOLES_STANDALONE to link without the ctil Lisp runtime.
 */
#ifndef CTIL_HOLES_H
#define CTIL_HOLES_H

#include "rules.h"

#include <stddef.h>
#include <stdint.h>

/* ---- constant-hole template solvers (port of ucas/src/find.c:holes & pdep_pext) ---- */

/* Solve y[i] == (a * c[i] + b) mod 2^width for all i in 0..np-1. Returns 1 iff exact fit. */
int ctil_holes_affine(const int64_t *c, const int64_t *y, int np, int width,
                      int64_t *a_out, int64_t *b_out);

/* Solve y[i] == (c[i] ^ K) mod 2^width. Returns 1 iff exact fit (and K != 0). */
int ctil_holes_xor(const int64_t *c, const int64_t *y, int np, int width,
                   uint64_t *k_out);

/* Solve y[i] == (c[i] & K) mod 2^width. Returns 1 iff exact fit (and K != mask). */
int ctil_holes_and(const int64_t *c, const int64_t *y, int np, int width,
                   uint64_t *k_out);

/* Solve y[i] == (c[i] | K) mod 2^width. Returns 1 iff exact fit (and K != 0). */
int ctil_holes_or(const int64_t *c, const int64_t *y, int np, int width,
                  uint64_t *k_out);

/* Solve y[i] == pext(c[i], mask) exactly via greedy subsequence match.
 * src[0..*nbits-1] -> dst[0..*nbits-1] records bit movement (dst[j] == j). */
int ctil_holes_pext(const int64_t *c, const int64_t *y, int np, int width,
                    uint64_t *mask_out, int *src, int *dst, int *nbits);

/* Solve y[i] == pdep(c[i], mask) exactly via DP reach[p][q].
 * src[0..*nbits-1] -> dst[0..*nbits-1] records bit movement (src[j] == j). */
int ctil_holes_pdep(const int64_t *c, const int64_t *y, int np, int width,
                    uint64_t *mask_out, int *src, int *dst, int *nbits);

/* ---- GF(2) affine solver (port of ucas/src/cf_synth.c:solve_affine) ---- */

/* Evaluate Intel GF2P8AFFINEQB on byte x with 8x8 matrix A and xor byte imm. */
uint8_t ctil_holes_gf2_eval(uint8_t x, uint64_t A, uint8_t imm);

/* Given a 256-byte lookup table lut[0..255], solve exact GF(2) affine map
 * lut[x] == gf2p8affine(x, *mat_out, *imm_out) for ALL 256 inputs. Returns 1 iff exact. */
int ctil_holes_gf2_affine(const uint8_t *lut256, uint64_t *mat_out, uint8_t *imm_out);

/* General w-bit (1..64) GF(2) affine map: given f(0) and f(1<<j) for j=0..w-1,
 * compute row bitmasks rows_out[0..w-1] such that bit i of f(x) = parity(rows_out[i] & x) ^ ((f0>>i)&1). */
void ctil_holes_gf2_word(int w, uint64_t f0, const uint64_t *basis_out, uint64_t *rows_out);
uint64_t ctil_holes_gf2_word_eval(int w, uint64_t x, uint64_t f0, const uint64_t *rows);

/* ---- in-memory snippet DB (port of ucas/src/find.c:sd_from_bank & snip_lookup) ---- */

enum ctil_snip_kind {
	SNIP_EXACT = 0,
	SNIP_AFFINE,
	SNIP_XOR,
	SNIP_AND,
	SNIP_OR,
	SNIP_PEXT,
	SNIP_PDEP
};

struct ctil_snip_hit {
	int kind;               /* enum ctil_snip_kind */
	uint32_t term;          /* bank term index */
	int cost;               /* estimated op cost */
	int64_t a, b;           /* affine a*t+b, or k in a for xor/and/or/pext/pdep */
	int src[64], dst[64], nbits; /* for pext/pdep */
};

struct ctil_snipdb {
	struct ctil_rbank bk;
	uint64_t *hash;         /* per-term FNV-1a column hash */
	uint32_t *ht;           /* open-addressing index: term+1 (0 = empty) */
	uint32_t htcap;
};

void ctil_snipdb_build(struct ctil_snipdb *db, int nin, int width, int max_cost, int bmi1);
void ctil_snipdb_free(struct ctil_snipdb *db);

/* O(1) exact column lookup on the 32 deterministic points. Returns bank term or -1. */
int64_t ctil_snipdb_lookup(const struct ctil_snipdb *db, const int64_t *target_col);

/* Lookup exact hit first, then scan bank terms with constant-hole templates
 * (affine, xor, and, or, pext, pdep). Returns number of hits written (<= max_hits). */
int ctil_snipdb_lookup_holes(const struct ctil_snipdb *db, const int64_t *target_col,
                             struct ctil_snip_hit *hits, int max_hits);

/* Materialize a snip_hit into a FEG expression (for exact, affine, xor, and, or, pext, pdep). */
void ctil_snip_hit_expr(const struct ctil_snipdb *db, const struct ctil_snip_hit *hit,
                        struct ctil_feg_expr *out);

#ifndef CTIL_HOLES_STANDALONE
void holes_init(void);
#endif

#endif
