/* feg.c - flat-array C e-graph for equality saturation (port of ucas src/egraph.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Mirrors ucas/src/egraph.c's flat-array e-graph design:
 *  - contiguous node array + union-find parent array + FNV-1a hash-cons table;
 *  - congruence-closure rebuild() re-canonicalizing and merging congruent nodes;
 *  - constant folding over modular w-bit arithmetic and shift-to-mul (x<<k = x*2^k);
 *  - bidirectional pattern matching and instantiation with a per-rule match cap;
 *  - fixed-point cheapest-term extraction (and top-k root alternatives).
 */
#include "feg.h"

#include <limits.h>
#include <stdlib.h>
#include <string.h>

#ifndef CTIL_FEG_STANDALONE
#include "lisp.h"

/* Each primitive's arguments, and its definition, as every ctil source spells them (mca.c) */
#define A0 car(args)
#define A1 car(cdr(args))
#define A2 car(cdr(cdr(args)))
#define A3 car(cdr(cdr(cdr(args))))
#define A4 car(cdr(cdr(cdr(cdr(args)))))
#define A5 car(cdr(cdr(cdr(cdr(cdr(args))))))
#define DEF(name) static L name(L args, L form)
#endif

static void *feg_malloc(size_t sz)
{
	void *p = malloc(sz ? sz : 1);
	if (!p) {
#ifndef CTIL_FEG_STANDALONE
		ctil_error(NULL, "feg: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static void *feg_calloc(size_t n, size_t sz)
{
	void *p = calloc(n ? n : 1, sz ? sz : 1);
	if (!p) {
#ifndef CTIL_FEG_STANDALONE
		ctil_error(NULL, "feg: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static void *feg_realloc(void *ptr, size_t sz)
{
	void *p = realloc(ptr, sz ? sz : 1);
	if (!p) {
#ifndef CTIL_FEG_STANDALONE
		ctil_error(NULL, "feg: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static int feg_arity(uint8_t op)
{
	switch (op) {
	case FEG_CONST:
	case FEG_VAR:
		return 0;
	case FEG_NEG:
	case FEG_NOT:
		return 1;
	case FEG_ADD:
	case FEG_SUB:
	case FEG_MUL:
	case FEG_AND:
	case FEG_OR:
	case FEG_XOR:
	case FEG_SHL:
	case FEG_SHR:
	case FEG_SAR:
	case FEG_ANDN:
	case FEG_WRAP:
	case FEG_SEXT:
		return 2;
	default:
		return 0;
	}
}

static int feg_first_is_imm(uint8_t op)
{
	return op == FEG_WRAP || op == FEG_SEXT;
}

int64_t ctil_feg_norm(int width, int64_t v)
{
	if (width <= 0 || width >= 64)
		return v;
	return (int64_t)((uint64_t)v & ((1ULL << width) - 1ULL));
}

int64_t ctil_feg_sext(int width, int64_t v)
{
	uint64_t u, sign;
	if (width <= 0 || width >= 64)
		return v;
	u = (uint64_t)v & ((1ULL << width) - 1ULL);
	sign = 1ULL << (width - 1);
	if (u & sign)
		u |= ~((1ULL << width) - 1ULL);
	return (int64_t)u;
}

static uint32_t feg_hash(uint8_t op, int32_t a, int32_t b, int64_t ki)
{
	uint64_t h = 1469598103934665603ULL;
	h = (h ^ (uint64_t)op) * 1099511628211ULL;
	h = (h ^ (uint64_t)(uint32_t)a) * 1099511628211ULL;
	h = (h ^ (uint64_t)(uint32_t)b) * 1099511628211ULL;
	if (op == FEG_CONST)
		h = (h ^ (uint64_t)ki) * 1099511628211ULL;
	h ^= h >> 33;
	return (uint32_t)h;
}

static void feg_ht_grow(struct ctil_feg *g)
{
	uint32_t ncap = g->htcap ? g->htcap * 2 : 1024;
	int32_t *nht = feg_calloc(ncap, sizeof *nht);
	uint32_t i, mask = ncap - 1;

	for (i = 0; i < g->htcap; i++) {
		int32_t e = g->ht[i];
		if (e > 0) {
			const struct ctil_feg_node *nd = &g->nd[e - 1];
			uint32_t s = feg_hash(nd->op, nd->a, nd->b, nd->ki) & mask;
			while (nht[s])
				s = (s + 1) & mask;
			nht[s] = e;
		}
	}
	free(g->ht);
	g->ht = nht;
	g->htcap = ncap;
}

static int32_t feg_ht_find(const struct ctil_feg *g, uint8_t op, int32_t a, int32_t b, int64_t ki)
{
	uint32_t mask = g->htcap - 1;
	uint32_t s = feg_hash(op, a, b, ki) & mask;
	int32_t e;

	while ((e = g->ht[s]) != 0) {
		const struct ctil_feg_node *nd = &g->nd[e - 1];
		if (nd->op == op && nd->a == a && nd->b == b && (op != FEG_CONST || nd->ki == ki))
			return e - 1;
		s = (s + 1) & mask;
	}
	return -1;
}

static void feg_ht_put(struct ctil_feg *g, int32_t idx)
{
	const struct ctil_feg_node *nd;
	uint32_t mask, s;

	if (g->htused * 2 >= g->htcap)
		feg_ht_grow(g);
	nd = &g->nd[idx];
	mask = g->htcap - 1;
	s = feg_hash(nd->op, nd->a, nd->b, nd->ki) & mask;
	while (g->ht[s])
		s = (s + 1) & mask;
	g->ht[s] = idx + 1;
	g->htused++;
}

void ctil_feg_init(struct ctil_feg *g, int width, int32_t max_nodes)
{
	memset(g, 0, sizeof *g);
	g->width = (width > 0 && width <= 64) ? width : 64;
	g->mask = g->width == 64 ? ~0ULL : (1ULL << g->width) - 1ULL;
	g->shift_to_mul = 1;
	g->max_nodes = max_nodes > 0 ? max_nodes : FEG_DEF_NODES;
	g->match_cap = FEG_DEF_MATCH;
	g->capnd = 256;
	g->nd = feg_malloc((size_t)g->capnd * sizeof *g->nd);
	g->capcls = 256;
	g->uf = feg_malloc((size_t)g->capcls * sizeof *g->uf);
	g->head = feg_malloc((size_t)g->capcls * sizeof *g->head);
	g->tail = feg_malloc((size_t)g->capcls * sizeof *g->tail);
	g->has_k = feg_calloc((size_t)g->capcls, sizeof *g->has_k);
	g->kv = feg_calloc((size_t)g->capcls, sizeof *g->kv);
	g->htcap = 1024;
	g->ht = feg_calloc(g->htcap, sizeof *g->ht);
}

void ctil_feg_free(struct ctil_feg *g)
{
	free(g->nd);
	free(g->uf);
	free(g->head);
	free(g->tail);
	free(g->has_k);
	free(g->kv);
	free(g->ht);
	memset(g, 0, sizeof *g);
}

int32_t ctil_feg_find(struct ctil_feg *g, int32_t c)
{
	int32_t r = c;
	while (g->uf[r] != r)
		r = g->uf[r];
	while (g->uf[c] != r) {
		int32_t p = g->uf[c];
		g->uf[c] = r;
		c = p;
	}
	return r;
}

static int32_t feg_new_class(struct ctil_feg *g)
{
	int32_t c = g->ncls;
	if (c == g->capcls) {
		int32_t nc = g->capcls * 2;
		g->uf = feg_realloc(g->uf, (size_t)nc * sizeof *g->uf);
		g->head = feg_realloc(g->head, (size_t)nc * sizeof *g->head);
		g->tail = feg_realloc(g->tail, (size_t)nc * sizeof *g->tail);
		g->has_k = feg_realloc(g->has_k, (size_t)nc * sizeof *g->has_k);
		g->kv = feg_realloc(g->kv, (size_t)nc * sizeof *g->kv);
		memset(g->has_k + g->capcls, 0, (size_t)(nc - g->capcls) * sizeof *g->has_k);
		memset(g->kv + g->capcls, 0, (size_t)(nc - g->capcls) * sizeof *g->kv);
		g->capcls = nc;
	}
	g->uf[c] = c;
	g->head[c] = -1;
	g->tail[c] = -1;
	g->has_k[c] = 0;
	g->kv[c] = 0;
	g->ncls++;
	return c;
}

static int feg_fold_const(int width, uint8_t op, int64_t ka, int64_t kb, int32_t wparam, int64_t *out)
{
	uint64_t ua = (uint64_t)ctil_feg_norm(width, ka);
	uint64_t ub = (uint64_t)ctil_feg_norm(width, kb);
	int64_t r = 0;

	switch (op) {
	case FEG_ADD:  r = (int64_t)(ua + ub); break;
	case FEG_SUB:  r = (int64_t)(ua - ub); break;
	case FEG_MUL:  r = (int64_t)(ua * ub); break;
	case FEG_AND:  r = (int64_t)(ua & ub); break;
	case FEG_OR:   r = (int64_t)(ua | ub); break;
	case FEG_XOR:  r = (int64_t)(ua ^ ub); break;
	case FEG_ANDN: r = (int64_t)((~ua) & ub); break;
	case FEG_NEG:  r = (int64_t)(0ULL - ua); break;
	case FEG_NOT:  r = (int64_t)(~ua); break;
	case FEG_SHL:
		if (ub >= (uint64_t)width)
			return 0;
		r = (int64_t)(ua << ub);
		break;
	case FEG_SHR:
		if (ub >= (uint64_t)width)
			return 0;
		r = (int64_t)(ua >> ub);
		break;
	case FEG_SAR:
		if (ub >= (uint64_t)width)
			return 0;
		r = ctil_feg_sext(width, (int64_t)ua) >> ub;
		break;
	case FEG_WRAP:
		if (wparam <= 0 || wparam > 64)
			return 0;
		r = ctil_feg_norm(wparam, kb);
		break;
	case FEG_SEXT:
		if (wparam <= 0 || wparam > 64)
			return 0;
		r = ctil_feg_sext(wparam, kb);
		break;
	default:
		return 0;
	}
	*out = ctil_feg_norm(width, r);
	return 1;
}

int32_t ctil_feg_add_node(struct ctil_feg *g, uint8_t op, int32_t a, int32_t b, int64_t ki)
{
	int ar = feg_arity(op);
	int32_t hit, idx, c;

	if (op == FEG_CONST) {
		a = 0;
		b = 0;
		ki = ctil_feg_norm(g->width, ki);
	} else if (op == FEG_VAR) {
		b = 0;
		ki = 0;
	} else {
		ki = 0;
		if (ar >= 1 && !feg_first_is_imm(op))
			a = ctil_feg_find(g, a);
		if (ar >= 2)
			b = ctil_feg_find(g, b);
		else
			b = -1;
	}

	hit = feg_ht_find(g, op, a, b, ki);
	if (hit >= 0)
		return ctil_feg_find(g, g->nd[hit].cid);

	if (g->nnd >= g->max_nodes)
		return -1;
	if (g->nnd == g->capnd) {
		g->capnd *= 2;
		g->nd = feg_realloc(g->nd, (size_t)g->capnd * sizeof *g->nd);
	}

	c = feg_new_class(g);
	idx = g->nnd++;
	g->nd[idx].op = op;
	g->nd[idx].a = a;
	g->nd[idx].b = b;
	g->nd[idx].ki = ki;
	g->nd[idx].cid = c;
	g->nd[idx].next = -1;
	g->head[c] = idx;
	g->tail[c] = idx;
	feg_ht_put(g, idx);

	if (op == FEG_CONST) {
		g->has_k[c] = 1;
		g->kv[c] = ki;
	} else if (ar >= 1) {
		int64_t fv = 0;
		int folded = 0;
		if (feg_first_is_imm(op)) {
			if (g->has_k[b])
				folded = feg_fold_const(g->width, op, 0, g->kv[b], a, &fv);
		} else if (ar == 1) {
			if (g->has_k[a])
				folded = feg_fold_const(g->width, op, g->kv[a], 0, 0, &fv);
		} else {
			if (g->has_k[a] && g->has_k[b])
				folded = feg_fold_const(g->width, op, g->kv[a], g->kv[b], 0, &fv);
		}
		if (folded) {
			int32_t kc = ctil_feg_add_const(g, fv);
			if (kc >= 0)
				ctil_feg_union(g, c, kc);
			c = ctil_feg_find(g, c);
		}
	}
	return c;
}

int32_t ctil_feg_add_const(struct ctil_feg *g, int64_t v)
{
	return ctil_feg_add_node(g, FEG_CONST, 0, 0, v);
}

int32_t ctil_feg_add_var(struct ctil_feg *g, int32_t var_id)
{
	return ctil_feg_add_node(g, FEG_VAR, var_id, 0, 0);
}

int ctil_feg_union(struct ctil_feg *g, int32_t a, int32_t b)
{
	if (a < 0 || b < 0)
		return 0;
	a = ctil_feg_find(g, a);
	b = ctil_feg_find(g, b);
	if (a == b)
		return 0;
	if (b < a) {
		int32_t t = a;
		a = b;
		b = t;
	}
	g->uf[b] = a;
	if (g->head[b] >= 0) {
		if (g->head[a] < 0) {
			g->head[a] = g->head[b];
			g->tail[a] = g->tail[b];
		} else {
			g->nd[g->tail[a]].next = g->head[b];
			g->tail[a] = g->tail[b];
		}
		g->head[b] = -1;
		g->tail[b] = -1;
	}
	if (g->has_k[b] && !g->has_k[a]) {
		g->has_k[a] = 1;
		g->kv[a] = g->kv[b];
	}
	return 1;
}

/* Rebuild congruence closure & hash-cons table (matches ucas/src/egraph.c). */
int ctil_feg_rebuild(struct ctil_feg *g)
{
	int any = 0, changed;

	do {
		int32_t i;
		changed = 0;
		memset(g->ht, 0, g->htcap * sizeof *g->ht);
		g->htused = 0;

		for (i = 0; i < g->nnd; i++) {
			struct ctil_feg_node *nd = &g->nd[i];
			int ar = feg_arity(nd->op);
			int32_t hit;

			nd->cid = ctil_feg_find(g, nd->cid);
			if (ar >= 1 && !feg_first_is_imm(nd->op))
				nd->a = ctil_feg_find(g, nd->a);
			if (ar >= 2)
				nd->b = ctil_feg_find(g, nd->b);

			hit = feg_ht_find(g, nd->op, nd->a, nd->b, nd->ki);
			if (hit >= 0) {
				if (ctil_feg_union(g, g->nd[hit].cid, nd->cid)) {
					changed = 1;
					any = 1;
				}
			} else {
				feg_ht_put(g, i);
			}
		}

		/* Constant folding & shift-to-mul on merged classes */
		{
			int32_t ncur = g->nnd;
			for (i = 0; i < ncur; i++) {
				uint8_t op = g->nd[i].op;
				int32_t a = g->nd[i].a, b = g->nd[i].b;
				int32_t cid = ctil_feg_find(g, g->nd[i].cid);
				int ar = feg_arity(op);
				int64_t fv = 0;

				if (op == FEG_CONST || op == FEG_VAR)
					continue;
				if (!g->has_k[cid]) {
					int folded = 0;
					if (feg_first_is_imm(op)) {
						if (g->has_k[b])
							folded = feg_fold_const(g->width, op, 0, g->kv[b], a, &fv);
					} else if (ar == 1) {
						if (g->has_k[a])
							folded = feg_fold_const(g->width, op, g->kv[a], 0, 0, &fv);
					} else if (ar == 2) {
						if (g->has_k[a] && g->has_k[b])
							folded = feg_fold_const(g->width, op, g->kv[a], g->kv[b], 0, &fv);
					}
					if (folded) {
						int32_t kc = ctil_feg_add_const(g, fv);
						if (kc >= 0 && ctil_feg_union(g, cid, kc)) {
							changed = 1;
							any = 1;
						}
					}
				}
				/* ucas/src/egraph.c: x << k == x * 2^k for constant 0 <= k < width */
				if (g->shift_to_mul && op == FEG_SHL && g->has_k[b]) {
					int64_t sh = g->kv[b];
					if (sh >= 0 && sh < g->width && sh < 63) {
						int32_t k2 = ctil_feg_add_const(g, (int64_t)(1ULL << (unsigned)sh));
						if (k2 >= 0) {
							int32_t mc = ctil_feg_add_node(g, FEG_MUL, a, k2, 0);
							if (mc >= 0 && ctil_feg_union(g, cid, mc)) {
								changed = 1;
								any = 1;
							}
						}
					}
				}
			}
		}
	} while (changed);

	return any;
}

/* ---- pattern matching and instantiation ---- */

struct feg_match {
	int32_t root_c;
	int32_t bind[FEG_MAXPVAR];
};

struct feg_mlist {
	struct feg_match *v;
	int n, cap, lim;
};

static void feg_mlist_push(struct feg_mlist *ml, int32_t root_c, const int32_t *bind)
{
	if (ml->n >= ml->lim)
		return;
	if (ml->n == ml->cap) {
		ml->cap = ml->cap ? ml->cap * 2 : 64;
		ml->v = feg_realloc(ml->v, (size_t)ml->cap * sizeof *ml->v);
	}
	ml->v[ml->n].root_c = root_c;
	memcpy(ml->v[ml->n].bind, bind, sizeof ml->v[ml->n].bind);
	ml->n++;
}

static void feg_match_rec(struct ctil_feg *g, const struct ctil_feg_pnode *pat, int32_t p,
                          int32_t c, int32_t root_c, int32_t *bind, struct feg_mlist *ml,
                          void (*cont)(struct ctil_feg *, const struct ctil_feg_pnode *, int32_t,
                                       int32_t, int32_t *, struct feg_mlist *, void *),
                          void *ctx);

struct bin_ctx {
	int32_t pb;
	int32_t cb;
	void (*cont)(struct ctil_feg *, const struct ctil_feg_pnode *, int32_t,
	             int32_t, int32_t *, struct feg_mlist *, void *);
	void *ctx;
};

static void bin_cont(struct ctil_feg *g, const struct ctil_feg_pnode *pat, int32_t root_c,
                     int32_t unused, int32_t *bind, struct feg_mlist *ml, void *vctx)
{
	struct bin_ctx *bc = (struct bin_ctx *)vctx;
	(void)unused;
	feg_match_rec(g, pat, bc->pb, bc->cb, root_c, bind, ml, bc->cont, bc->ctx);
}

static void leaf_done(struct ctil_feg *g, const struct ctil_feg_pnode *pat, int32_t root_c,
                      int32_t unused, int32_t *bind, struct feg_mlist *ml, void *ctx)
{
	(void)g;
	(void)pat;
	(void)unused;
	(void)ctx;
	feg_mlist_push(ml, root_c, bind);
}

static void feg_match_rec(struct ctil_feg *g, const struct ctil_feg_pnode *pat, int32_t p,
                          int32_t c, int32_t root_c, int32_t *bind, struct feg_mlist *ml,
                          void (*cont)(struct ctil_feg *, const struct ctil_feg_pnode *, int32_t,
                                       int32_t, int32_t *, struct feg_mlist *, void *),
                          void *ctx)
{
	uint8_t op = pat[p].op;
	int32_t idx;

	if (ml->n >= ml->lim)
		return;
	c = ctil_feg_find(g, c);

	if (op == FEG_PAT_VAR) {
		int32_t v = pat[p].a;
		int32_t prev;
		if (v < 0 || v >= FEG_MAXPVAR)
			return;
		prev = bind[v];
		if (prev >= 0) {
			if (ctil_feg_find(g, prev) == c)
				cont(g, pat, root_c, 0, bind, ml, ctx);
			return;
		}
		bind[v] = c;
		cont(g, pat, root_c, 0, bind, ml, ctx);
		bind[v] = -1;
		return;
	}

	if (op == FEG_CONST) {
		int64_t want = ctil_feg_norm(g->width, pat[p].ki);
		if (g->has_k[c] && g->kv[c] == want)
			cont(g, pat, root_c, 0, bind, ml, ctx);
		return;
	}

	for (idx = g->head[c]; idx >= 0 && ml->n < ml->lim; idx = g->nd[idx].next) {
		const struct ctil_feg_node *nd = &g->nd[idx];
		int ar;
		if (nd->op != op)
			continue;
		ar = feg_arity(op);
		if (ar == 0) {
			if (op == FEG_VAR && nd->a != pat[p].a)
				continue;
			cont(g, pat, root_c, 0, bind, ml, ctx);
		} else if (ar == 1) {
			feg_match_rec(g, pat, pat[p].a, nd->a, root_c, bind, ml, cont, ctx);
		} else if (feg_first_is_imm(op)) {
			if (nd->a != pat[p].a)
				continue;
			feg_match_rec(g, pat, pat[p].b, nd->b, root_c, bind, ml, cont, ctx);
		} else {
			struct bin_ctx bc;
			bc.pb = pat[p].b;
			bc.cb = nd->b;
			bc.cont = cont;
			bc.ctx = ctx;
			feg_match_rec(g, pat, pat[p].a, nd->a, root_c, bind, ml, bin_cont, &bc);
		}
	}
}

static int32_t feg_instantiate(struct ctil_feg *g, const struct ctil_feg_pnode *pat,
                               int32_t p, const int32_t *bind)
{
	uint8_t op = pat[p].op;
	int ar;

	if (op == FEG_PAT_VAR) {
		int32_t v = pat[p].a;
		if (v < 0 || v >= FEG_MAXPVAR || bind[v] < 0)
			return -1;
		return ctil_feg_find(g, bind[v]);
	}
	if (op == FEG_CONST)
		return ctil_feg_add_const(g, pat[p].ki);
	if (op == FEG_VAR)
		return ctil_feg_add_var(g, pat[p].a);

	ar = feg_arity(op);
	if (ar == 1) {
		int32_t a = feg_instantiate(g, pat, pat[p].a, bind);
		return a < 0 ? -1 : ctil_feg_add_node(g, op, a, -1, 0);
	}
	if (feg_first_is_imm(op)) {
		int32_t b = feg_instantiate(g, pat, pat[p].b, bind);
		return b < 0 ? -1 : ctil_feg_add_node(g, op, pat[p].a, b, 0);
	}
	{
		int32_t a = feg_instantiate(g, pat, pat[p].a, bind);
		int32_t b;
		if (a < 0)
			return -1;
		b = feg_instantiate(g, pat, pat[p].b, bind);
		return b < 0 ? -1 : ctil_feg_add_node(g, op, a, b, 0);
	}
}

static void feg_apply_dir(struct ctil_feg *g, const struct ctil_feg_pnode *lhs, int32_t lroot,
                          const struct ctil_feg_pnode *rhs, int32_t rroot,
                          struct feg_mlist *ml, int *changed)
{
	int32_t c;
	int i;
	int32_t bind[FEG_MAXPVAR];

	ml->n = 0;
	ml->lim = g->match_cap;
	for (c = 0; c < g->ncls && ml->n < ml->lim; c++) {
		if (g->uf[c] != c || g->head[c] < 0)
			continue;
		for (i = 0; i < FEG_MAXPVAR; i++)
			bind[i] = -1;
		feg_match_rec(g, lhs, lroot, c, c, bind, ml, leaf_done, NULL);
	}
	for (i = 0; i < ml->n; i++) {
		int32_t rc;
		if (g->nnd >= g->max_nodes)
			break;
		rc = feg_instantiate(g, rhs, rroot, ml->v[i].bind);
		if (rc >= 0 && ctil_feg_union(g, ml->v[i].root_c, rc))
			*changed = 1;
	}
}

int ctil_feg_saturate(struct ctil_feg *g, const struct ctil_feg_rule *rules,
                      int nrules, int max_rounds)
{
	struct feg_mlist ml;
	int round, r;

	memset(&ml, 0, sizeof ml);
	ctil_feg_rebuild(g);

	for (round = 0; round < max_rounds; round++) {
		int changed = 0;
		for (r = 0; r < nrules; r++) {
			if (!rules[r].enabled)
				continue;
			feg_apply_dir(g, rules[r].lhs, rules[r].lhs_root,
			              rules[r].rhs, rules[r].rhs_root, &ml, &changed);
			if (rules[r].both)
				feg_apply_dir(g, rules[r].rhs, rules[r].rhs_root,
				              rules[r].lhs, rules[r].lhs_root, &ml, &changed);
			if (g->nnd >= g->max_nodes)
				break;
		}
		if (ctil_feg_rebuild(g))
			changed = 1;
		if (!changed || g->nnd >= g->max_nodes) {
			round++;
			break;
		}
	}
	free(ml.v);
	return round;
}

int32_t ctil_feg_nclasses(struct ctil_feg *g)
{
	int32_t c, n = 0;
	for (c = 0; c < g->ncls; c++)
		if (g->uf[c] == c && g->head[c] >= 0)
			n++;
	return n;
}

/* ---- extraction ---- */

static int32_t feg_op_weight(uint8_t op, const int32_t *op_cost)
{
	if (op == FEG_CONST || op == FEG_VAR)
		return op_cost ? op_cost[op] : 0;
	return op_cost ? op_cost[op] : 1;
}

static void feg_best_table(struct ctil_feg *g, const int32_t *op_cost,
                           int64_t *best_cost, int32_t *best_nd)
{
	int32_t c, idx;
	int changed;
	const int64_t INF = (1LL << 60);

	for (c = 0; c < g->ncls; c++) {
		best_cost[c] = INF;
		best_nd[c] = -1;
	}
	do {
		changed = 0;
		for (c = 0; c < g->ncls; c++) {
			if (g->uf[c] != c || g->head[c] < 0)
				continue;
			for (idx = g->head[c]; idx >= 0; idx = g->nd[idx].next) {
				const struct ctil_feg_node *nd = &g->nd[idx];
				int ar = feg_arity(nd->op);
				int64_t cost = feg_op_weight(nd->op, op_cost);
				if (ar == 1) {
					int32_t ca = ctil_feg_find(g, nd->a);
					if (best_cost[ca] >= INF)
						continue;
					cost += best_cost[ca];
				} else if (ar == 2) {
					if (feg_first_is_imm(nd->op)) {
						int32_t cb = ctil_feg_find(g, nd->b);
						if (best_cost[cb] >= INF)
							continue;
						cost += best_cost[cb];
					} else {
						int32_t ca = ctil_feg_find(g, nd->a);
						int32_t cb = ctil_feg_find(g, nd->b);
						if (best_cost[ca] >= INF || best_cost[cb] >= INF)
							continue;
						cost += best_cost[ca] + best_cost[cb];
					}
				}
				if (cost < best_cost[c]) {
					best_cost[c] = cost;
					best_nd[c] = idx;
					changed = 1;
				}
			}
		}
	} while (changed);
}

static int32_t feg_expr_push(struct ctil_feg_expr *e, uint8_t op, int32_t a, int32_t b, int64_t ki)
{
	if (e->n == e->cap) {
		e->cap = e->cap ? e->cap * 2 : 32;
		e->op = feg_realloc(e->op, (size_t)e->cap * sizeof *e->op);
		e->a = feg_realloc(e->a, (size_t)e->cap * sizeof *e->a);
		e->b = feg_realloc(e->b, (size_t)e->cap * sizeof *e->b);
		e->ki = feg_realloc(e->ki, (size_t)e->cap * sizeof *e->ki);
	}
	e->op[e->n] = op;
	e->a[e->n] = a;
	e->b[e->n] = b;
	e->ki[e->n] = ki;
	return e->n++;
}

static int32_t feg_emit_node(struct ctil_feg *g, int32_t idx, const int32_t *best_nd,
                             int32_t *memo, uint8_t *vis, struct ctil_feg_expr *out);

static int32_t feg_emit_class(struct ctil_feg *g, int32_t c, const int32_t *best_nd,
                              int32_t *memo, uint8_t *vis, struct ctil_feg_expr *out)
{
	c = ctil_feg_find(g, c);
	if (memo[c] >= 0)
		return memo[c];
	if (vis[c] || best_nd[c] < 0)
		return -1;
	vis[c] = 1;
	memo[c] = feg_emit_node(g, best_nd[c], best_nd, memo, vis, out);
	vis[c] = 0;
	return memo[c];
}

static int32_t feg_emit_node(struct ctil_feg *g, int32_t idx, const int32_t *best_nd,
                             int32_t *memo, uint8_t *vis, struct ctil_feg_expr *out)
{
	const struct ctil_feg_node *nd = &g->nd[idx];
	int ar = feg_arity(nd->op);
	int32_t ea = nd->a, eb = nd->b;

	if (ar == 1) {
		ea = feg_emit_class(g, nd->a, best_nd, memo, vis, out);
		if (ea < 0)
			return -1;
		eb = -1;
	} else if (ar == 2) {
		if (feg_first_is_imm(nd->op)) {
			eb = feg_emit_class(g, nd->b, best_nd, memo, vis, out);
			if (eb < 0)
				return -1;
		} else {
			ea = feg_emit_class(g, nd->a, best_nd, memo, vis, out);
			if (ea < 0)
				return -1;
			eb = feg_emit_class(g, nd->b, best_nd, memo, vis, out);
			if (eb < 0)
				return -1;
		}
	}
	return feg_expr_push(out, nd->op, ea, eb, nd->ki);
}

void ctil_feg_extract(struct ctil_feg *g, int32_t root, const int32_t *op_cost,
                      struct ctil_feg_expr *out)
{
	int64_t *best_cost = feg_malloc((size_t)(g->ncls ? g->ncls : 1) * sizeof *best_cost);
	int32_t *best_nd = feg_malloc((size_t)(g->ncls ? g->ncls : 1) * sizeof *best_nd);
	int32_t *memo = feg_malloc((size_t)(g->ncls ? g->ncls : 1) * sizeof *memo);
	uint8_t *vis = feg_calloc((size_t)(g->ncls ? g->ncls : 1), sizeof *vis);
	int32_t c;

	memset(out, 0, sizeof *out);
	out->root = -1;
	feg_best_table(g, op_cost, best_cost, best_nd);
	root = ctil_feg_find(g, root);
	for (c = 0; c < g->ncls; c++)
		memo[c] = -1;
	out->root = feg_emit_class(g, root, best_nd, memo, vis, out);
	out->cost = best_cost[root];

	free(best_cost);
	free(best_nd);
	free(memo);
	free(vis);
}

struct alt_cand {
	int32_t idx;
	int64_t cost;
};

static int cmp_alt(const void *x, const void *y)
{
	const struct alt_cand *a = (const struct alt_cand *)x;
	const struct alt_cand *b = (const struct alt_cand *)y;
	if (a->cost < b->cost) return -1;
	if (a->cost > b->cost) return 1;
	return a->idx < b->idx ? -1 : a->idx > b->idx;
}

int ctil_feg_extract_alts(struct ctil_feg *g, int32_t root, const int32_t *op_cost,
                          struct ctil_feg_expr *alts, int max_alts)
{
	int64_t *best_cost = feg_malloc((size_t)(g->ncls ? g->ncls : 1) * sizeof *best_cost);
	int32_t *best_nd = feg_malloc((size_t)(g->ncls ? g->ncls : 1) * sizeof *best_nd);
	int32_t *memo = feg_malloc((size_t)(g->ncls ? g->ncls : 1) * sizeof *memo);
	uint8_t *vis = feg_calloc((size_t)(g->ncls ? g->ncls : 1), sizeof *vis);
	struct alt_cand *cands = NULL;
	int nc = 0, capc = 0, nout = 0, i;
	int32_t idx;
	const int64_t INF = (1LL << 60);

	feg_best_table(g, op_cost, best_cost, best_nd);
	root = ctil_feg_find(g, root);

	for (idx = g->head[root]; idx >= 0; idx = g->nd[idx].next) {
		const struct ctil_feg_node *nd = &g->nd[idx];
		int ar = feg_arity(nd->op);
		int64_t cost = feg_op_weight(nd->op, op_cost);
		int self_loop = 0;

		if (ar == 1) {
			int32_t ca = ctil_feg_find(g, nd->a);
			if (ca == root || best_cost[ca] >= INF)
				self_loop = 1;
			else
				cost += best_cost[ca];
		} else if (ar == 2) {
			if (feg_first_is_imm(nd->op)) {
				int32_t cb = ctil_feg_find(g, nd->b);
				if (cb == root || best_cost[cb] >= INF)
					self_loop = 1;
				else
					cost += best_cost[cb];
			} else {
				int32_t ca = ctil_feg_find(g, nd->a);
				int32_t cb = ctil_feg_find(g, nd->b);
				if (ca == root || cb == root || best_cost[ca] >= INF || best_cost[cb] >= INF)
					self_loop = 1;
				else
					cost += best_cost[ca] + best_cost[cb];
			}
		}
		if (self_loop)
			continue;
		if (nc == capc) {
			capc = capc ? capc * 2 : 32;
			cands = feg_realloc(cands, (size_t)capc * sizeof *cands);
		}
		cands[nc].idx = idx;
		cands[nc].cost = cost;
		nc++;
	}

	if (nc > 1)
		qsort(cands, (size_t)nc, sizeof *cands, cmp_alt);

	for (i = 0; i < nc && nout < max_alts; i++) {
		int32_t c;
		memset(&alts[nout], 0, sizeof alts[nout]);
		alts[nout].root = -1;
		for (c = 0; c < g->ncls; c++)
			memo[c] = -1;
		vis[root] = 1;
		alts[nout].root = feg_emit_node(g, cands[i].idx, best_nd, memo, vis, &alts[nout]);
		vis[root] = 0;
		if (alts[nout].root >= 0) {
			alts[nout].cost = cands[i].cost;
			nout++;
		} else {
			ctil_feg_expr_free(&alts[nout]);
		}
	}

	free(cands);
	free(best_cost);
	free(best_nd);
	free(memo);
	free(vis);
	return nout;
}

void ctil_feg_expr_free(struct ctil_feg_expr *e)
{
	free(e->op);
	free(e->a);
	free(e->b);
	free(e->ki);
	memset(e, 0, sizeof *e);
}

/* ---- ctil Lisp primitives ------------------------------------------------------------ */

#ifndef CTIL_FEG_STANDALONE

static uint8_t feg_sym_to_op(L sym, L form)
{
	const char *s;
	if (!SYMBOLP(sym))
		ctil_error(form, "%%feg: expected op symbol, got %s", print_to_string(sym, 1));
	/* a keyword's name keeps its colon (obj.c's pkg_intern): the op is the name after it */
	s = sym->u.s.name[0] == ':' ? sym->u.s.name + 1 : sym->u.s.name;
	if (!strcmp(s, "ADD") || !strcmp(s, "+")) return FEG_ADD;
	if (!strcmp(s, "SUB") || !strcmp(s, "-")) return FEG_SUB;
	if (!strcmp(s, "MUL") || !strcmp(s, "*")) return FEG_MUL;
	if (!strcmp(s, "AND") || !strcmp(s, "LOGAND")) return FEG_AND;
	if (!strcmp(s, "OR") || !strcmp(s, "LOGIOR")) return FEG_OR;
	if (!strcmp(s, "XOR") || !strcmp(s, "LOGXOR")) return FEG_XOR;
	if (!strcmp(s, "SHL")) return FEG_SHL;
	if (!strcmp(s, "SHR")) return FEG_SHR;
	if (!strcmp(s, "SAR")) return FEG_SAR;
	if (!strcmp(s, "NEG")) return FEG_NEG;
	if (!strcmp(s, "NOT") || !strcmp(s, "LOGNOT")) return FEG_NOT;
	if (!strcmp(s, "ANDN")) return FEG_ANDN;
	if (!strcmp(s, "WRAP")) return FEG_WRAP;
	if (!strcmp(s, "SEXT")) return FEG_SEXT;
	ctil_error(form, "%%feg: unknown op %s", s);
	return FEG_NONE;
}

static L feg_op_to_kw(uint8_t op)
{
	switch (op) {
	case FEG_ADD:  return intern(":ADD");
	case FEG_SUB:  return intern(":SUB");
	case FEG_MUL:  return intern(":MUL");
	case FEG_AND:  return intern(":AND");
	case FEG_OR:   return intern(":OR");
	case FEG_XOR:  return intern(":XOR");
	case FEG_SHL:  return intern(":SHL");
	case FEG_SHR:  return intern(":SHR");
	case FEG_SAR:  return intern(":SAR");
	case FEG_NEG:  return intern(":NEG");
	case FEG_NOT:  return intern(":NOT");
	case FEG_ANDN: return intern(":ANDN");
	case FEG_WRAP: return intern(":WRAP");
	case FEG_SEXT: return intern(":SEXT");
	default:       return intern(":NONE");
	}
}

static int64_t feg_i64(L x, const char *what, L form)
{
	if (!INTP(x))
		ctil_error(form, "%%feg: %s must be integer, got %s", what, print_to_string(x, 1));
	return (int64_t)iv_lo(x->u.i);
}

static int32_t feg_parse_expr(struct ctil_feg *g, L x, L form)
{
	L hd;
	uint8_t op;

	if (INTP(x))
		return ctil_feg_add_const(g, (int64_t)iv_lo(x->u.i));
	if (!CONSP(x))
		ctil_error(form, "%%feg: bad expr %s", print_to_string(x, 1));
	hd = CAR(x);
	if (hd == intern(":VAR"))
		return ctil_feg_add_var(g, (int32_t)feg_i64(car(CDR(x)), "var id", form));
	op = feg_sym_to_op(hd, form);
	if (feg_arity(op) == 1) {
		int32_t a = feg_parse_expr(g, car(CDR(x)), form);
		return a < 0 ? -1 : ctil_feg_add_node(g, op, a, -1, 0);
	}
	if (feg_first_is_imm(op)) {
		int32_t w = (int32_t)feg_i64(car(CDR(x)), "width", form);
		int32_t b = feg_parse_expr(g, car(cdr(CDR(x))), form);
		return b < 0 ? -1 : ctil_feg_add_node(g, op, w, b, 0);
	}
	{
		int32_t a = feg_parse_expr(g, car(CDR(x)), form);
		int32_t b = feg_parse_expr(g, car(cdr(CDR(x))), form);
		if (a < 0 || b < 0)
			return -1;
		return ctil_feg_add_node(g, op, a, b, 0);
	}
}

struct pbuf {
	struct ctil_feg_pnode *p;
	int32_t n, cap;
};

static int32_t pbuf_push(struct pbuf *pb, uint8_t op, int32_t a, int32_t b, int64_t ki)
{
	if (pb->n == pb->cap) {
		pb->cap = pb->cap ? pb->cap * 2 : 16;
		pb->p = feg_realloc(pb->p, (size_t)pb->cap * sizeof *pb->p);
	}
	pb->p[pb->n].op = op;
	pb->p[pb->n].a = a;
	pb->p[pb->n].b = b;
	pb->p[pb->n].ki = ki;
	return pb->n++;
}

static int32_t feg_parse_pat(struct pbuf *pb, L x, L form)
{
	L hd;
	uint8_t op;

	if (INTP(x))
		return pbuf_push(pb, FEG_CONST, 0, 0, (int64_t)iv_lo(x->u.i));
	if (!CONSP(x))
		ctil_error(form, "%%feg: bad pattern %s", print_to_string(x, 1));
	hd = CAR(x);
	if (hd == intern(":PVAR"))
		return pbuf_push(pb, FEG_PAT_VAR, (int32_t)feg_i64(car(CDR(x)), "pvar id", form), 0, 0);
	if (hd == intern(":VAR"))
		return pbuf_push(pb, FEG_VAR, (int32_t)feg_i64(car(CDR(x)), "var id", form), 0, 0);
	op = feg_sym_to_op(hd, form);
	if (feg_arity(op) == 1) {
		int32_t a = feg_parse_pat(pb, car(CDR(x)), form);
		return pbuf_push(pb, op, a, -1, 0);
	}
	if (feg_first_is_imm(op)) {
		int32_t w = (int32_t)feg_i64(car(CDR(x)), "width", form);
		int32_t b = feg_parse_pat(pb, car(cdr(CDR(x))), form);
		return pbuf_push(pb, op, w, b, 0);
	}
	{
		int32_t a = feg_parse_pat(pb, car(CDR(x)), form);
		int32_t b = feg_parse_pat(pb, car(cdr(CDR(x))), form);
		return pbuf_push(pb, op, a, b, 0);
	}
}

static L feg_expr_to_lisp(const struct ctil_feg_expr *e, int32_t i)
{
	uint8_t op = e->op[i];
	if (op == FEG_CONST)
		return mk_int64(e->ki[i]);
	if (op == FEG_VAR)
		return list2(intern(":VAR"), mk_int64(e->a[i]));
	if (feg_arity(op) == 1)
		return list2(feg_op_to_kw(op), feg_expr_to_lisp(e, e->a[i]));
	if (feg_first_is_imm(op))
		return list3(feg_op_to_kw(op), mk_int64(e->a[i]), feg_expr_to_lisp(e, e->b[i]));
	return list3(feg_op_to_kw(op), feg_expr_to_lisp(e, e->a[i]), feg_expr_to_lisp(e, e->b[i]));
}

/* (%feg-saturate expr rules width rounds max-nodes max-alts)
 * -> (best-expr best-cost nclasses nnodes rounds-run alts-list) */
DEF(p_feg_saturate)
{
	int width = (int)feg_i64(A2, "width", form);
	int rounds = (int)feg_i64(A3, "rounds", form);
	int32_t max_nodes = (int32_t)feg_i64(A4, "max-nodes", form);
	int max_alts = (int)feg_i64(A5, "max-alts", form);
	struct ctil_feg g;
	struct pbuf lbuf = {0}, rbuf = {0};
	struct ctil_feg_rule *rules = NULL;
	int nrules = 0, capr = 0, i, nrun, nalts;
	int32_t root;
	struct ctil_feg_expr best;
	struct ctil_feg_expr *alts = NULL;
	L cur, alt_list = NIL, best_l, res;

	if (max_alts < 1) max_alts = 1;
	if (max_alts > 32) max_alts = 32;

	ctil_feg_init(&g, width, max_nodes);
	root = feg_parse_expr(&g, A0, form);

	for (cur = A1; CONSP(cur); cur = CDR(cur)) {
		L r = CAR(cur);
		int32_t lr, rr;
		if (nrules == capr) {
			capr = capr ? capr * 2 : 32;
			rules = feg_realloc(rules, (size_t)capr * sizeof *rules);
		}
		lr = feg_parse_pat(&lbuf, car(r), form);
		rr = feg_parse_pat(&rbuf, car(cdr(r)), form);
		rules[nrules].lhs_root = lr;
		rules[nrules].rhs_root = rr;
		rules[nrules].both = truthy(car(cdr(cdr(r)))) ? 1 : 0;
		rules[nrules].enabled = 1;
		nrules++;
	}
	for (i = 0; i < nrules; i++) {
		rules[i].lhs = lbuf.p;
		rules[i].rhs = rbuf.p;
	}

	nrun = ctil_feg_saturate(&g, rules, nrules, rounds);
	ctil_feg_extract(&g, root, NULL, &best);
	best_l = best.root >= 0 ? feg_expr_to_lisp(&best, best.root) : NIL;

	alts = feg_calloc((size_t)max_alts, sizeof *alts);
	nalts = ctil_feg_extract_alts(&g, root, NULL, alts, max_alts);
	for (i = nalts - 1; i >= 0; i--) {
		alt_list = cons(feg_expr_to_lisp(&alts[i], alts[i].root), alt_list);
		ctil_feg_expr_free(&alts[i]);
	}

	res = cons(alt_list, NIL);
	res = cons(mk_int64(nrun), res);
	res = cons(mk_int64(g.nnd), res);
	res = cons(mk_int64(ctil_feg_nclasses(&g)), res);
	res = cons(mk_int64(best.cost), res);
	res = cons(best_l, res);

	free(alts);
	ctil_feg_expr_free(&best);
	free(rules);
	free(lbuf.p);
	free(rbuf.p);
	ctil_feg_free(&g);
	return res;
}

/* (%feg-equiv expr1 expr2 rules width rounds max-nodes) -> T or NIL */
DEF(p_feg_equiv)
{
	int width = (int)feg_i64(A3, "width", form);
	int rounds = (int)feg_i64(A4, "rounds", form);
	int32_t max_nodes = (int32_t)feg_i64(A5, "max-nodes", form);
	struct ctil_feg g;
	struct pbuf lbuf = {0}, rbuf = {0};
	struct ctil_feg_rule *rules = NULL;
	int nrules = 0, capr = 0, i, eq;
	int32_t r1, r2;
	L cur;

	ctil_feg_init(&g, width, max_nodes);
	r1 = feg_parse_expr(&g, A0, form);
	r2 = feg_parse_expr(&g, A1, form);

	for (cur = A2; CONSP(cur); cur = CDR(cur)) {
		L r = CAR(cur);
		int32_t lr, rr;
		if (nrules == capr) {
			capr = capr ? capr * 2 : 32;
			rules = feg_realloc(rules, (size_t)capr * sizeof *rules);
		}
		lr = feg_parse_pat(&lbuf, car(r), form);
		rr = feg_parse_pat(&rbuf, car(cdr(r)), form);
		rules[nrules].lhs_root = lr;
		rules[nrules].rhs_root = rr;
		rules[nrules].both = truthy(car(cdr(cdr(r)))) ? 1 : 0;
		rules[nrules].enabled = 1;
		nrules++;
	}
	for (i = 0; i < nrules; i++) {
		rules[i].lhs = lbuf.p;
		rules[i].rhs = rbuf.p;
	}

	ctil_feg_saturate(&g, rules, nrules, rounds);
	eq = (r1 >= 0 && r2 >= 0 && ctil_feg_find(&g, r1) == ctil_feg_find(&g, r2));

	free(rules);
	free(lbuf.p);
	free(rbuf.p);
	ctil_feg_free(&g);
	return BOOL(eq);
}

void feg_init(void)
{
	defprim("%FEG-SATURATE", p_feg_saturate, 6, 6);
	defprim("%FEG-EQUIV", p_feg_equiv, 6, 6);
}

#endif /* !CTIL_FEG_STANDALONE */
