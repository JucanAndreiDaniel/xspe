/* holes.c - constant-hole template solvers, GF(2) affine solver, pext/pdep,
 * and O(1) snippet DB lookup (port of ucas src/find.c & src/cf_synth.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include "holes.h"

#include <limits.h>
#include <stdlib.h>
#include <string.h>

#ifndef CTIL_HOLES_STANDALONE
#include "lisp.h"
#endif

static void *hl_calloc(size_t n, size_t sz)
{
	void *p = calloc(n ? n : 1, sz ? sz : 1);
	if (!p) {
#ifndef CTIL_HOLES_STANDALONE
		ctil_error(NULL, "holes: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static void *hl_realloc(void *ptr, size_t sz)
{
	void *p = realloc(ptr, sz ? sz : 1);
	if (!p) {
#ifndef CTIL_HOLES_STANDALONE
		ctil_error(NULL, "holes: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static uint64_t hmask(int w)
{
	return w >= 64 ? ~0ULL : (1ULL << (unsigned)w) - 1ULL;
}

static uint64_t inv_odd_u64(uint64_t x)
{
	/* Newton-Raphson multiplicative inverse of odd x mod 2^64 */
	uint64_t r = x;
	r *= 2ULL - x * r;
	r *= 2ULL - x * r;
	r *= 2ULL - x * r;
	r *= 2ULL - x * r;
	r *= 2ULL - x * r;
	return r;
}

static int u64_popcnt(uint64_t x)
{
	int n = 0;
	while (x) {
		x &= x - 1ULL;
		n++;
	}
	return n;
}

/* ---- constant-hole template solvers ---- */

int ctil_holes_affine(const int64_t *c, const int64_t *y, int np, int width,
                      int64_t *a_out, int64_t *b_out)
{
	uint64_t m;
	int i, p = -1;
	uint64_t dc, dy, a_cand = 0, b_cand;
	int have_a = 0;

	if (np < 2 || width < 1 || width > 64)
		return 0;
	m = hmask(width);

	/* Prefer a pair with odd dc = (c[i] - c[0]) mod 2^w for unique mod inverse */
	for (i = 1; i < np; i++) {
		uint64_t d = ((uint64_t)c[i] - (uint64_t)c[0]) & m;
		if (d & 1ULL) {
			p = i;
			break;
		}
		if (p < 0 && d != 0)
			p = i;
	}
	if (p < 0)
		return 0;

	dc = ((uint64_t)c[p] - (uint64_t)c[0]) & m;
	dy = ((uint64_t)y[p] - (uint64_t)y[0]) & m;

	if (dc & 1ULL) {
		a_cand = (dy * inv_odd_u64(dc)) & m;
		have_a = 1;
	} else {
		/* Factor out common power of 2: dc = 2^tz * dc_odd */
		unsigned tz = 0;
		uint64_t dco = dc, dyo = dy;
		while (tz < (unsigned)width && !(dco & 1ULL)) {
			if (dyo & 1ULL)
				return 0;
			dco >>= 1;
			dyo >>= 1;
			tz++;
		}
		if (dco & 1ULL) {
			uint64_t sub_m = hmask(width - (int)tz);
			a_cand = (dyo * inv_odd_u64(dco)) & sub_m;
			have_a = 1;
		}
	}
	if (!have_a)
		return 0;

	b_cand = ((uint64_t)y[0] - a_cand * (uint64_t)c[0]) & m;
	for (i = 0; i < np; i++) {
		uint64_t got = (a_cand * (uint64_t)c[i] + b_cand) & m;
		if (got != ((uint64_t)y[i] & m))
			return 0;
	}
	/* Skip trivial identity a=1,b=0 or degenerate a=0 */
	if (a_cand == 0 || (a_cand == 1 && b_cand == 0))
		return 0;

	/* Prefer signed small representation when top bit is set (e.g. a = -1) */
	if (a_out)
		*a_out = (int64_t)a_cand;
	if (b_out)
		*b_out = (int64_t)b_cand;
	return 1;
}

int ctil_holes_xor(const int64_t *c, const int64_t *y, int np, int width,
                   uint64_t *k_out)
{
	uint64_t m, k;
	int i;

	if (np < 1 || width < 1 || width > 64)
		return 0;
	m = hmask(width);
	k = ((uint64_t)c[0] ^ (uint64_t)y[0]) & m;
	if (!k)
		return 0;
	for (i = 1; i < np; i++)
		if ((((uint64_t)c[i] ^ (uint64_t)y[i]) & m) != k)
			return 0;
	if (k_out)
		*k_out = k;
	return 1;
}

int ctil_holes_and(const int64_t *c, const int64_t *y, int np, int width,
                   uint64_t *k_out)
{
	uint64_t m, acc = 0, k;
	int i;

	if (np < 1 || width < 1 || width > 64)
		return 0;
	m = hmask(width);
	for (i = 0; i < np; i++)
		acc |= ((uint64_t)c[i] & ~(uint64_t)y[i]) & m;
	k = (~acc) & m;
	if (k == m || k == 0)
		return 0;
	for (i = 0; i < np; i++)
		if ((((uint64_t)c[i] & k) & m) != ((uint64_t)y[i] & m))
			return 0;
	if (k_out)
		*k_out = k;
	return 1;
}

int ctil_holes_or(const int64_t *c, const int64_t *y, int np, int width,
                  uint64_t *k_out)
{
	uint64_t m, acc, k;
	int i;

	if (np < 1 || width < 1 || width > 64)
		return 0;
	m = hmask(width);
	acc = m;
	for (i = 0; i < np; i++)
		acc &= (uint64_t)y[i] & m;
	k = acc & m;
	if (!k || k == m)
		return 0;
	for (i = 0; i < np; i++)
		if ((((uint64_t)c[i] | k) & m) != ((uint64_t)y[i] & m))
			return 0;
	if (k_out)
		*k_out = k;
	return 1;
}

static int colbit_eq(const int64_t *a, int ia, const int64_t *b, int ib, int np)
{
	int i;
	for (i = 0; i < np; i++)
		if ((((uint64_t)a[i] >> ia) ^ ((uint64_t)b[i] >> ib)) & 1ULL)
			return 0;
	return 1;
}

static int colbit_zero(const int64_t *a, int ia, int np)
{
	int i;
	for (i = 0; i < np; i++)
		if (((uint64_t)a[i] >> ia) & 1ULL)
			return 0;
	return 1;
}

int ctil_holes_pext(const int64_t *c, const int64_t *y, int np, int width,
                    uint64_t *mask_out, int *src, int *dst, int *nbits)
{
	int top = -1, i, j, p;
	uint64_t K = 0;

	if (np < 1 || width < 8 || width > 64)
		return 0;
	for (i = 0; i < np; i++)
		for (j = width; j-- > top + 1;)
			if (((uint64_t)y[i] >> j) & 1ULL) {
				top = j;
				break;
			}
	if (top < 0)
		return 0;
	for (j = 0, p = 0; j <= top; j++, p++) {
		while (p < width && !colbit_eq(c, p, y, j, np))
			p++;
		if (p == width)
			return 0;
		K |= 1ULL << (unsigned)p;
		if (src) src[j] = p;
		if (dst) dst[j] = j;
	}
	if (u64_popcnt(K) <= 1)
		return 0;
	if (mask_out) *mask_out = K;
	if (nbits) *nbits = top + 1;
	return 1;
}

int ctil_holes_pdep(const int64_t *c, const int64_t *y, int np, int width,
                    uint64_t *mask_out, int *src, int *dst, int *nbits)
{
	uint8_t reach[65][65];
	uint8_t how[65][65];
	int p, q, j, n = 0;
	uint64_t K = 0;

	if (np < 1 || width < 8 || width > 64)
		return 0;
	memset(reach, 0, sizeof reach);
	memset(how, 0, sizeof how);
	reach[0][0] = 1;
	for (p = 0; p < width; p++) {
		for (q = 0; q <= p; q++) {
			if (!reach[p][q])
				continue;
			if (colbit_zero(y, p, np) && !reach[p + 1][q]) {
				reach[p + 1][q] = 1;
				how[p + 1][q] = 0;
			}
			if (q < width && colbit_eq(c, q, y, p, np) && !reach[p + 1][q + 1]) {
				reach[p + 1][q + 1] = 1;
				how[p + 1][q + 1] = 1;
			}
		}
	}
	for (q = 0; q <= width && !reach[width][q]; q++)
		;
	if (q <= 1 || q > width)
		return 0;
	{
		int pp = width, qq = q;
		while (pp > 0) {
			if (how[pp][qq]) {
				K |= 1ULL << (unsigned)(pp - 1);
				qq--;
			}
			pp--;
		}
	}
	for (p = 0, j = 0; p < width; p++) {
		if ((K >> p) & 1ULL) {
			if (src) src[n] = j;
			if (dst) dst[n] = p;
			j++;
			n++;
		}
	}
	if (mask_out) *mask_out = K;
	if (nbits) *nbits = n;
	return 1;
}

/* ---- GF(2) affine solver (port of ucas/src/cf_synth.c:solve_affine) ---- */

uint8_t ctil_holes_gf2_eval(uint8_t x, uint64_t A, uint8_t imm)
{
	uint8_t out = 0;
	int i;

	/* Intel GF2P8AFFINEQB: row i (for output bit i) is byte (7 - i) of A */
	for (i = 0; i < 8; i++) {
		uint8_t row = (uint8_t)((A >> (8 * (7 - i))) & 0xffU);
		uint8_t prod = row & x;
		/* parity of prod */
		prod ^= prod >> 4;
		prod ^= prod >> 2;
		prod ^= prod >> 1;
		out |= (uint8_t)((prod & 1U) << i);
	}
	return (uint8_t)(out ^ imm);
}

int ctil_holes_gf2_affine(const uint8_t *lut256, uint64_t *mat_out, uint8_t *imm_out)
{
	uint8_t c0 = lut256[0];
	uint8_t col[8];
	uint64_t A = 0;
	int i, j, x;

	for (j = 0; j < 8; j++)
		col[j] = (uint8_t)(lut256[1 << j] ^ c0);
	for (i = 0; i < 8; i++) {
		uint64_t row = 0;
		for (j = 0; j < 8; j++)
			if ((col[j] >> i) & 1U)
				row |= 1ULL << (unsigned)j;
		A |= row << (8 * (7 - i));
	}
	/* Exhaustive verification over all 256 byte values */
	for (x = 0; x < 256; x++)
		if (ctil_holes_gf2_eval((uint8_t)x, A, c0) != lut256[x])
			return 0;
	if (mat_out) *mat_out = A;
	if (imm_out) *imm_out = c0;
	return 1;
}

void ctil_holes_gf2_word(int w, uint64_t f0, const uint64_t *basis_out, uint64_t *rows_out)
{
	int i, j;

	if (w < 1) w = 1;
	if (w > 64) w = 64;
	for (i = 0; i < w; i++) {
		uint64_t row = 0;
		for (j = 0; j < w; j++)
			if (((basis_out[j] ^ f0) >> i) & 1ULL)
				row |= 1ULL << (unsigned)j;
		rows_out[i] = row;
	}
}

uint64_t ctil_holes_gf2_word_eval(int w, uint64_t x, uint64_t f0, const uint64_t *rows)
{
	uint64_t out = 0;
	int i;

	if (w < 1) w = 1;
	if (w > 64) w = 64;
	for (i = 0; i < w; i++) {
		uint64_t p = rows[i] & x;
		if (u64_popcnt(p) & 1)
			out |= 1ULL << (unsigned)i;
	}
	return (out ^ f0) & hmask(w);
}

/* ---- in-memory snippet DB ---- */

static uint64_t snip_hash(const int64_t *c)
{
	uint64_t h = 1469598103934665603ULL;
	int i;
	for (i = 0; i < CTIL_RULES_P; i++)
		h = (h ^ (uint64_t)c[i]) * 1099511628211ULL;
	return h;
}

void ctil_snipdb_build(struct ctil_snipdb *db, int nin, int width, int max_cost, int bmi1)
{
	uint32_t t, j;

	memset(db, 0, sizeof *db);
	ctil_rbank_init(&db->bk, nin, width, bmi1, 64);
	ctil_rbank_enumerate(&db->bk, max_cost);

	db->hash = hl_calloc(db->bk.n ? db->bk.n : 1, sizeof *db->hash);
	db->htcap = 1;
	while (db->htcap < db->bk.n * 2 + 2)
		db->htcap *= 2;
	db->ht = hl_calloc(db->htcap, sizeof *db->ht);

	for (t = 0; t < db->bk.n; t++) {
		const int64_t *col = &db->bk.col[(size_t)t * CTIL_RULES_P];
		uint64_t h = snip_hash(col);
		db->hash[t] = h;
		j = (uint32_t)(h ^ (h >> 32)) & (db->htcap - 1);
		while (db->ht[j])
			j = (j + 1) & (db->htcap - 1);
		db->ht[j] = t + 1;
	}
}

void ctil_snipdb_free(struct ctil_snipdb *db)
{
	ctil_rbank_free(&db->bk);
	free(db->hash);
	free(db->ht);
	memset(db, 0, sizeof *db);
}

int64_t ctil_snipdb_lookup(const struct ctil_snipdb *db, const int64_t *target_col)
{
	uint64_t h;
	uint32_t j, e;

	if (!db->htcap)
		return -1;
	h = snip_hash(target_col);
	j = (uint32_t)(h ^ (h >> 32)) & (db->htcap - 1);
	while ((e = db->ht[j]) != 0) {
		uint32_t t = e - 1;
		if (db->hash[t] == h &&
		    !memcmp(&db->bk.col[(size_t)t * CTIL_RULES_P], target_col,
		            CTIL_RULES_P * sizeof *target_col))
			return (int64_t)t;
		j = (j + 1) & (db->htcap - 1);
	}
	return -1;
}

int ctil_snipdb_lookup_holes(const struct ctil_snipdb *db, const int64_t *target_col,
                             struct ctil_snip_hit *hits, int max_hits)
{
	int nh = 0;
	int64_t exact;
	uint32_t t, lim;

	if (max_hits <= 0)
		return 0;

	/* 1. Exact O(1) lookup */
	exact = ctil_snipdb_lookup(db, target_col);
	if (exact >= 0) {
		memset(&hits[nh], 0, sizeof hits[nh]);
		hits[nh].kind = SNIP_EXACT;
		hits[nh].term = (uint32_t)exact;
		hits[nh].cost = db->bk.cost[exact];
		nh++;
		if (nh >= max_hits)
			return nh;
	}

	/* 2. Scan cheapest bank terms (up to level 2 or 512 terms) with constant-hole templates */
	lim = db->bk.n < 512 ? db->bk.n : 512;
	for (t = 0; t < lim && nh < max_hits; t++) {
		const int64_t *col = &db->bk.col[(size_t)t * CTIL_RULES_P];
		int base = db->bk.cost[t];
		int64_t a, b;
		uint64_t k;

		if (db->bk.op[t] == ROP_CONST)
			continue;

		if (nh < max_hits && ctil_holes_xor(col, target_col, CTIL_RULES_P, db->bk.width, &k)) {
			memset(&hits[nh], 0, sizeof hits[nh]);
			hits[nh].kind = SNIP_XOR;
			hits[nh].term = t;
			hits[nh].cost = base + 1;
			hits[nh].a = (int64_t)k;
			nh++;
		}
		if (nh < max_hits && ctil_holes_and(col, target_col, CTIL_RULES_P, db->bk.width, &k)) {
			memset(&hits[nh], 0, sizeof hits[nh]);
			hits[nh].kind = SNIP_AND;
			hits[nh].term = t;
			hits[nh].cost = base + 1;
			hits[nh].a = (int64_t)k;
			nh++;
		}
		if (nh < max_hits && ctil_holes_or(col, target_col, CTIL_RULES_P, db->bk.width, &k)) {
			memset(&hits[nh], 0, sizeof hits[nh]);
			hits[nh].kind = SNIP_OR;
			hits[nh].term = t;
			hits[nh].cost = base + 1;
			hits[nh].a = (int64_t)k;
			nh++;
		}
		if (nh < max_hits && ctil_holes_affine(col, target_col, CTIL_RULES_P, db->bk.width, &a, &b)) {
			memset(&hits[nh], 0, sizeof hits[nh]);
			hits[nh].kind = SNIP_AFFINE;
			hits[nh].term = t;
			hits[nh].cost = base + (a != 1 ? 1 : 0) + (b != 0 ? 1 : 0);
			hits[nh].a = a;
			hits[nh].b = b;
			nh++;
		}
		if (db->bk.op[t] == ROP_VAR && db->bk.width >= 8) {
			int src[64], dst[64], nb = 0;
			if (nh < max_hits && ctil_holes_pext(col, target_col, CTIL_RULES_P, db->bk.width, &k, src, dst, &nb)) {
				memset(&hits[nh], 0, sizeof hits[nh]);
				hits[nh].kind = SNIP_PEXT;
				hits[nh].term = t;
				hits[nh].cost = base + 3;
				hits[nh].a = (int64_t)k;
				hits[nh].nbits = nb;
				memcpy(hits[nh].src, src, (size_t)nb * sizeof *src);
				memcpy(hits[nh].dst, dst, (size_t)nb * sizeof *dst);
				nh++;
			}
			if (nh < max_hits && ctil_holes_pdep(col, target_col, CTIL_RULES_P, db->bk.width, &k, src, dst, &nb)) {
				memset(&hits[nh], 0, sizeof hits[nh]);
				hits[nh].kind = SNIP_PDEP;
				hits[nh].term = t;
				hits[nh].cost = base + 3;
				hits[nh].a = (int64_t)k;
				hits[nh].nbits = nb;
				memcpy(hits[nh].src, src, (size_t)nb * sizeof *src);
				memcpy(hits[nh].dst, dst, (size_t)nb * sizeof *dst);
				nh++;
			}
		}
	}
	return nh;
}

static int32_t expr_push(struct ctil_feg_expr *e, uint8_t op, int32_t a, int32_t b, int64_t ki)
{
	if (e->n == e->cap) {
		e->cap = e->cap ? e->cap * 2 : 32;
		e->op = hl_realloc(e->op, (size_t)e->cap * sizeof *e->op);
		e->a = hl_realloc(e->a, (size_t)e->cap * sizeof *e->a);
		e->b = hl_realloc(e->b, (size_t)e->cap * sizeof *e->b);
		e->ki = hl_realloc(e->ki, (size_t)e->cap * sizeof *e->ki);
	}
	e->op[e->n] = op;
	e->a[e->n] = a;
	e->b[e->n] = b;
	e->ki[e->n] = ki;
	return e->n++;
}

static int32_t emit_bitmoves(struct ctil_feg_expr *e, int32_t x, int width,
                             const int *src, const int *dst, int n)
{
	int j = 0;
	int32_t acc = -1;
	uint64_t wm = hmask(width);

	while (j < n) {
		int k = j + 1, sh;
		uint64_t m;
		int32_t cur = x, km;
		while (k < n && src[k] == src[k - 1] + 1 && dst[k] == dst[k - 1] + 1)
			k++;
		m = ((k - j >= 64 ? ~0ULL : ((1ULL << (unsigned)(k - j)) - 1ULL)) << (unsigned)dst[j]) & wm;
		sh = dst[j] - src[j];
		if (sh > 0) {
			int32_t ks = expr_push(e, FEG_CONST, -1, -1, sh);
			cur = expr_push(e, FEG_SHL, cur, ks, 0);
		} else if (sh < 0) {
			int32_t ks = expr_push(e, FEG_CONST, -1, -1, -sh);
			cur = expr_push(e, FEG_SHR, cur, ks, 0);
		}
		km = expr_push(e, FEG_CONST, -1, -1, (int64_t)m);
		cur = expr_push(e, FEG_AND, cur, km, 0);
		acc = acc < 0 ? cur : expr_push(e, FEG_OR, acc, cur, 0);
		j = k;
	}
	return acc >= 0 ? acc : expr_push(e, FEG_CONST, -1, -1, 0);
}

void ctil_snip_hit_expr(const struct ctil_snipdb *db, const struct ctil_snip_hit *hit,
                        struct ctil_feg_expr *out)
{
	int32_t base;

	ctil_rbank_expr(&db->bk, hit->term, out);
	base = out->root;
	switch (hit->kind) {
	case SNIP_EXACT:
		break;
	case SNIP_XOR: {
		int32_t k = expr_push(out, FEG_CONST, -1, -1, hit->a);
		out->root = expr_push(out, FEG_XOR, base, k, 0);
		break;
	}
	case SNIP_AND: {
		int32_t k = expr_push(out, FEG_CONST, -1, -1, hit->a);
		out->root = expr_push(out, FEG_AND, base, k, 0);
		break;
	}
	case SNIP_OR: {
		int32_t k = expr_push(out, FEG_CONST, -1, -1, hit->a);
		out->root = expr_push(out, FEG_OR, base, k, 0);
		break;
	}
	case SNIP_AFFINE: {
		int32_t cur = base;
		uint64_t m = hmask(db->bk.width);
		uint64_t ua = (uint64_t)hit->a & m;
		uint64_t ub = (uint64_t)hit->b & m;
		if (ua == m) {
			cur = expr_push(out, FEG_NEG, cur, -1, 0);
		} else if (ua != 1ULL) {
			int32_t ka = expr_push(out, FEG_CONST, -1, -1, (int64_t)ua);
			cur = expr_push(out, FEG_MUL, cur, ka, 0);
		}
		if (ub != 0) {
			int32_t kb = expr_push(out, FEG_CONST, -1, -1, (int64_t)ub);
			cur = expr_push(out, FEG_ADD, cur, kb, 0);
		}
		out->root = cur;
		break;
	}
	case SNIP_PEXT:
	case SNIP_PDEP:
		out->root = emit_bitmoves(out, base, db->bk.width, hit->src, hit->dst, hit->nbits);
		break;
	}
}

/* ---- ctil Lisp primitives ---- */
#ifndef CTIL_HOLES_STANDALONE

#define A0 car(args)
#define A1 car(cdr(args))
#define A2 car(cdr(cdr(args)))
#define A3 car(cdr(cdr(cdr(args))))
#define DEF(name) static L name(L args, L form)

static int64_t hl_i64(L x, const char *what, L form)
{
	if (!INTP(x))
		ctil_error(form, "%%holes: %s must be integer", what);
	return (int64_t)iv_lo(x->u.i);
}

static int hl_flag(L x)
{
	if (!truthy(x)) return 0;
	if (INTP(x) && iv_sign(x->u.i) == 0) return 0;
	return 1;
}

static int hl_read_col(L seq, int64_t **out, L form)
{
	int n, i;
	int64_t *v;
	if (seq->kind == K_VEC) {
		n = (int)seq->u.vec.n;
		v = hl_calloc((size_t)(n ? n : 1), sizeof *v);
		for (i = 0; i < n; i++)
			v[i] = hl_i64(seq->u.vec.p[i], "col elem", form);
	} else {
		L cur = seq;
		n = list_length(seq);
		if (n < 0)
			ctil_error(form, "%%holes: expected vector or list");
		v = hl_calloc((size_t)(n ? n : 1), sizeof *v);
		for (i = 0; i < n; i++, cur = CDR(cur))
			v[i] = hl_i64(CAR(cur), "col elem", form);
	}
	*out = v;
	return n;
}

static L hl_expr_to_lisp(const struct ctil_feg_expr *e, int32_t idx)
{
	uint8_t op;
	if (idx < 0 || idx >= e->n)
		return mk_int64(0);
	op = e->op[idx];
	switch (op) {
	case FEG_CONST: return mk_int(iv_from_u64((uint64_t)e->ki[idx]));
	case FEG_VAR:   return list2(intern(":VAR"), mk_int64(e->a[idx]));
	case FEG_ADD:   return list3(intern(":ADD"), hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	case FEG_SUB:   return list3(intern(":SUB"), hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	case FEG_MUL:   return list3(intern(":MUL"), hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	case FEG_AND:   return list3(intern(":AND"), hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	case FEG_OR:    return list3(intern(":OR"),  hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	case FEG_XOR:   return list3(intern(":XOR"), hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	case FEG_SHL:   return list3(intern(":SHL"), hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	case FEG_SHR:   return list3(intern(":SHR"), hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	case FEG_NEG:   return list2(intern(":NEG"), hl_expr_to_lisp(e, e->a[idx]));
	case FEG_NOT:   return list2(intern(":NOT"), hl_expr_to_lisp(e, e->a[idx]));
	case FEG_ANDN:  return list3(intern(":ANDN"), hl_expr_to_lisp(e, e->a[idx]), hl_expr_to_lisp(e, e->b[idx]));
	default:        return mk_int64(0);
	}
}

/* (%holes-solve-const col target width) -> list of solved templates */
DEF(p_holes_solve_const)
{
	int64_t *col = NULL, *tgt = NULL;
	int nc, nt, w;
	int64_t a, b;
	uint64_t k;
	int src[64], dst[64], nb = 0;
	L out = NIL;

	nc = hl_read_col(A0, &col, form);
	nt = hl_read_col(A1, &tgt, form);
	w = (int)hl_i64(A2, "width", form);
	if (nc != nt || nc < 1) {
		free(col);
		free(tgt);
		return NIL;
	}
	if (ctil_holes_pdep(col, tgt, nc, w, &k, src, dst, &nb))
		out = cons(list2(intern(":PDEP"), mk_int(iv_from_u64(k))), out);
	if (ctil_holes_pext(col, tgt, nc, w, &k, src, dst, &nb))
		out = cons(list2(intern(":PEXT"), mk_int(iv_from_u64(k))), out);
	if (ctil_holes_affine(col, tgt, nc, w, &a, &b))
		out = cons(list3(intern(":AFFINE"), mk_int(iv_from_u64((uint64_t)a)), mk_int(iv_from_u64((uint64_t)b))), out);
	if (ctil_holes_or(col, tgt, nc, w, &k))
		out = cons(list2(intern(":OR"), mk_int(iv_from_u64(k))), out);
	if (ctil_holes_and(col, tgt, nc, w, &k))
		out = cons(list2(intern(":AND"), mk_int(iv_from_u64(k))), out);
	if (ctil_holes_xor(col, tgt, nc, w, &k))
		out = cons(list2(intern(":XOR"), mk_int(iv_from_u64(k))), out);

	free(col);
	free(tgt);
	return out;
}

/* (%holes-gf2-affine lut256) -> (mat . imm) or NIL */
DEF(p_holes_gf2_affine)
{
	int64_t *raw = NULL;
	uint8_t lut[256], imm = 0;
	uint64_t mat = 0;
	int n, i;

	n = hl_read_col(A0, &raw, form);
	if (n != 256) {
		free(raw);
		return NIL;
	}
	for (i = 0; i < 256; i++)
		lut[i] = (uint8_t)(raw[i] & 0xff);
	free(raw);
	if (!ctil_holes_gf2_affine(lut, &mat, &imm))
		return NIL;
	return cons(mk_int(iv_from_u64(mat)), mk_int64((int64_t)imm));
}

/* (%holes-gf2-eval x mat imm) -> byte 0..255 */
DEF(p_holes_gf2_eval)
{
	uint8_t x = (uint8_t)(hl_i64(A0, "x", form) & 0xff);
	uint64_t mat = (uint64_t)hl_i64(A1, "mat", form);
	uint8_t imm = (uint8_t)(hl_i64(A2, "imm", form) & 0xff);
	return mk_int64((int64_t)ctil_holes_gf2_eval(x, mat, imm));
}

/* Cached snippet DB slots */
#define MAX_SNIPDB 16
static struct {
	int used;
	int nin, width, max_cost, bmi1;
	struct ctil_snipdb db;
} SDB[MAX_SNIPDB];

/* (%snipdb-build nin width max-cost bmi1) -> handle */
DEF(p_snipdb_build)
{
	int nin = (int)hl_i64(A0, "nin", form);
	int w = (int)hl_i64(A1, "width", form);
	int mc = (int)hl_i64(A2, "max-cost", form);
	int bmi1 = hl_flag(A3);
	int i;

	for (i = 0; i < MAX_SNIPDB; i++)
		if (SDB[i].used && SDB[i].nin == nin && SDB[i].width == w &&
		    SDB[i].max_cost == mc && SDB[i].bmi1 == bmi1)
			return mk_int64(i);
	for (i = 0; i < MAX_SNIPDB; i++)
		if (!SDB[i].used) {
			ctil_snipdb_build(&SDB[i].db, nin, w, mc, bmi1);
			SDB[i].used = 1;
			SDB[i].nin = nin;
			SDB[i].width = w;
			SDB[i].max_cost = mc;
			SDB[i].bmi1 = bmi1;
			return mk_int64(i);
		}
	ctil_error(form, "%%snipdb-build: snippet DB table full");
	return NIL;
}

/* (%snipdb-points nin width) -> vector of nin vectors of 32 points */
DEF(p_snipdb_points)
{
	int nin = (int)hl_i64(A0, "nin", form);
	int w = (int)hl_i64(A1, "width", form);
	int64_t pts[3 * CTIL_RULES_P];
	L out;
	int j, i;

	if (nin < 1 || nin > 3)
		ctil_error(form, "%%snipdb-points: nin must be 1..3");
	ctil_rules_points(nin, w, pts);
	out = mk_vec((size_t)nin, NIL);
	for (j = 0; j < nin; j++) {
		L v = mk_vec(CTIL_RULES_P, NIL);
		for (i = 0; i < CTIL_RULES_P; i++)
			v->u.vec.p[i] = mk_int(iv_from_u64((uint64_t)pts[(size_t)j * CTIL_RULES_P + i]));
		out->u.vec.p[j] = v;
	}
	return out;
}

/* (%snipdb-lookup handle target-col) -> (feg-expr . cost) or NIL */
DEF(p_snipdb_lookup)
{
	int id = (int)hl_i64(A0, "handle", form);
	int64_t *col = NULL;
	int n;
	int64_t t;
	struct ctil_feg_expr ex;
	L res;

	if (id < 0 || id >= MAX_SNIPDB || !SDB[id].used)
		ctil_error(form, "%%snipdb-lookup: invalid handle");
	n = hl_read_col(A1, &col, form);
	if (n != CTIL_RULES_P) {
		free(col);
		return NIL;
	}
	t = ctil_snipdb_lookup(&SDB[id].db, col);
	free(col);
	if (t < 0)
		return NIL;
	ctil_rbank_expr(&SDB[id].db.bk, (uint32_t)t, &ex);
	res = cons(hl_expr_to_lisp(&ex, ex.root), mk_int64(SDB[id].db.bk.cost[t]));
	ctil_feg_expr_free(&ex);
	return res;
}

static L snip_kind_kw(int kind)
{
	switch (kind) {
	case SNIP_EXACT:  return intern(":EXACT");
	case SNIP_AFFINE: return intern(":AFFINE");
	case SNIP_XOR:    return intern(":XOR");
	case SNIP_AND:    return intern(":AND");
	case SNIP_OR:     return intern(":OR");
	case SNIP_PEXT:   return intern(":PEXT");
	case SNIP_PDEP:   return intern(":PDEP");
	default:          return intern(":UNKNOWN");
	}
}

/* (%snipdb-lookup-holes handle target-col [max-hits]) -> list of (feg-expr cost kind) */
DEF(p_snipdb_lookup_holes)
{
	int id = (int)hl_i64(A0, "handle", form);
	int max_h = list_length(args) >= 3 ? (int)hl_i64(A2, "max-hits", form) : 8;
	int64_t *col = NULL;
	struct ctil_snip_hit hits[32];
	int n, nh, i;
	L out = NIL;

	if (id < 0 || id >= MAX_SNIPDB || !SDB[id].used)
		ctil_error(form, "%%snipdb-lookup-holes: invalid handle");
	if (max_h < 1) max_h = 1;
	if (max_h > 32) max_h = 32;
	n = hl_read_col(A1, &col, form);
	if (n != CTIL_RULES_P) {
		free(col);
		return NIL;
	}
	nh = ctil_snipdb_lookup_holes(&SDB[id].db, col, hits, max_h);
	free(col);
	for (i = nh - 1; i >= 0; i--) {
		struct ctil_feg_expr ex;
		ctil_snip_hit_expr(&SDB[id].db, &hits[i], &ex);
		out = cons(list3(hl_expr_to_lisp(&ex, ex.root), mk_int64(hits[i].cost),
		                 snip_kind_kw(hits[i].kind)), out);
		ctil_feg_expr_free(&ex);
	}
	return out;
}

void holes_init(void)
{
	defprim("%HOLES-SOLVE-CONST", p_holes_solve_const, 3, 3);
	defprim("%HOLES-GF2-AFFINE", p_holes_gf2_affine, 1, 1);
	defprim("%HOLES-GF2-EVAL", p_holes_gf2_eval, 3, 3);
	defprim("%SNIPDB-BUILD", p_snipdb_build, 4, 4);
	defprim("%SNIPDB-POINTS", p_snipdb_points, 2, 2);
	defprim("%SNIPDB-LOOKUP", p_snipdb_lookup, 2, 2);
	defprim("%SNIPDB-LOOKUP-HOLES", p_snipdb_lookup_holes, 2, 3);
}

#endif /* !CTIL_HOLES_STANDALONE */
