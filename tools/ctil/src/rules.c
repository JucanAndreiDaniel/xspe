/* rules.c - Ruler-style observational-equivalence rule inference
 * (port of ucas src/find.c: snip_points, enumerate_level, F.rc, rstep/rderived).
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include "rules.h"

#include <stdlib.h>
#include <string.h>

#ifndef CTIL_RULES_STANDALONE
#include "lisp.h"

/* Each primitive's arguments, and its definition, as every ctil source spells them (mca.c) */
#define A0 car(args)
#define A1 car(cdr(args))
#define A2 car(cdr(cdr(args)))
#define A3 car(cdr(cdr(cdr(args))))
#define A4 car(cdr(cdr(cdr(cdr(args)))))
#define DEF(name) static L name(L args, L form)
#endif

static void *rules_malloc(size_t sz)
{
	void *p = malloc(sz ? sz : 1);
	if (!p) {
#ifndef CTIL_RULES_STANDALONE
		ctil_error(NULL, "rules: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static void *rules_calloc(size_t n, size_t sz)
{
	void *p = calloc(n ? n : 1, sz ? sz : 1);
	if (!p) {
#ifndef CTIL_RULES_STANDALONE
		ctil_error(NULL, "rules: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static void *rules_realloc(void *ptr, size_t sz)
{
	void *p = realloc(ptr, sz ? sz : 1);
	if (!p) {
#ifndef CTIL_RULES_STANDALONE
		ctil_error(NULL, "rules: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static int rop_arity(uint8_t op)
{
	switch (op) {
	case ROP_NEG:
	case ROP_NOT:
	case ROP_BLSR:
	case ROP_BLSI:
	case ROP_BLSMSK:
		return 1;
	case ROP_ADD:
	case ROP_SUB:
	case ROP_MUL:
	case ROP_AND:
	case ROP_OR:
	case ROP_XOR:
	case ROP_SHL:
	case ROP_SHR:
	case ROP_ANDN:
		return 2;
	default:
		return 0;
	}
}

static int rop_comm(uint8_t op)
{
	return op == ROP_ADD || op == ROP_MUL || op == ROP_AND || op == ROP_OR || op == ROP_XOR;
}

static uint64_t rmask(int w)
{
	return w >= 64 ? ~0ULL : (1ULL << w) - 1ULL;
}

static int64_t rnorm(int w, uint64_t u)
{
	return (int64_t)(u & rmask(w));
}

static uint64_t splitmix64(uint64_t *st)
{
	uint64_t z = (*st += 0x9e3779b97f4a7c15ULL);
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
	z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
	return z ^ (z >> 31);
}

void ctil_rules_points(int nin, int w, int64_t *out)
{
	uint64_t m = rmask(w);
	uint64_t hi = 1ULL << (w - 1);
	uint64_t edges[8] = {
		0ULL, 1ULL, 2ULL, m, hi, hi - 1ULL,
		0x5555555555555555ULL & m, 0xaaaaaaaaaaaaaaaaULL & m
	};
	uint64_t rng = 0x243f6a8885a308d3ULL ^ ((uint64_t)nin << 8) ^ (uint64_t)w;
	int j, i;

	for (j = 0; j < nin; j++) {
		for (i = 0; i < CTIL_RULES_P; i++) {
			uint64_t v;
			if (i < 8)
				v = edges[(i + j * 3) & 7];
			else if (i < 12)
				v = edges[i & 7] ^ (uint64_t)(j * 0x13579bdfULL);
			else
				v = splitmix64(&rng);
			out[(size_t)j * CTIL_RULES_P + i] = rnorm(w, v);
		}
	}
}

static uint32_t col_hash(const int64_t *c)
{
	uint64_t h = 1469598103934665603ULL;
	int i;
	for (i = 0; i < CTIL_RULES_P; i++)
		h = (h ^ (uint64_t)c[i]) * 1099511628211ULL;
	h ^= h >> 33;
	return (uint32_t)h;
}

static void rbank_ht_grow(struct ctil_rbank *bk)
{
	uint32_t ncap = bk->htcap ? bk->htcap * 2 : 4096;
	uint32_t *nht = rules_calloc(ncap, sizeof *nht);
	uint32_t mask = ncap - 1, t;

	for (t = 0; t < bk->n; t++) {
		const int64_t *c = &bk->col[(size_t)t * CTIL_RULES_P];
		uint32_t s = col_hash(c) & mask;
		while (nht[s])
			s = (s + 1) & mask;
		nht[s] = t + 1;
	}
	free(bk->ht);
	bk->ht = nht;
	bk->htcap = ncap;
}

static int64_t rbank_lookup(const struct ctil_rbank *bk, const int64_t *c)
{
	uint32_t mask = bk->htcap - 1;
	uint32_t s = col_hash(c) & mask;
	uint32_t e;

	while ((e = bk->ht[s]) != 0) {
		const int64_t *ec = &bk->col[(size_t)(e - 1) * CTIL_RULES_P];
		if (!memcmp(ec, c, CTIL_RULES_P * sizeof *c))
			return (int64_t)(e - 1);
		s = (s + 1) & mask;
	}
	return -1;
}

static int rbank_insert(struct ctil_rbank *bk, uint8_t op, uint32_t a, uint32_t b,
                        uint8_t cost, const int64_t *c, uint32_t *out_idx)
{
	int64_t ex = rbank_lookup(bk, c);
	if (ex >= 0) {
		if (out_idx)
			*out_idx = (uint32_t)ex;
		return 0;
	}
	if (bk->n * 2 >= bk->htcap)
		rbank_ht_grow(bk);
	if (bk->n == bk->cap) {
		uint32_t nc = bk->cap ? bk->cap * 2 : 1024;
		bk->op = rules_realloc(bk->op, nc * sizeof *bk->op);
		bk->a = rules_realloc(bk->a, nc * sizeof *bk->a);
		bk->b = rules_realloc(bk->b, nc * sizeof *bk->b);
		bk->cost = rules_realloc(bk->cost, nc * sizeof *bk->cost);
		bk->col = rules_realloc(bk->col, (size_t)nc * CTIL_RULES_P * sizeof *bk->col);
		bk->cap = nc;
	}
	{
		uint32_t t = bk->n++;
		uint32_t mask = bk->htcap - 1;
		uint32_t s = col_hash(c) & mask;
		bk->op[t] = op;
		bk->a[t] = a;
		bk->b[t] = b;
		bk->cost[t] = cost;
		memcpy(&bk->col[(size_t)t * CTIL_RULES_P], c, CTIL_RULES_P * sizeof *c);
		while (bk->ht[s])
			s = (s + 1) & mask;
		bk->ht[s] = t + 1;
		if (out_idx)
			*out_idx = t;
		return 1;
	}
}

void ctil_rbank_init(struct ctil_rbank *bk, int nin, int width, int bmi1, uint32_t max_cands)
{
	int64_t pts[3 * CTIL_RULES_P], kc[CTIL_RULES_P];
	int64_t ks[3] = {0, 1, -1};
	int j, i;

	memset(bk, 0, sizeof *bk);
	bk->nin = nin < 1 ? 1 : nin > 3 ? 3 : nin;
	bk->width = (width == 8 || width == 16 || width == 32 || width == 64) ? width : 32;
	bk->bmi1 = bmi1 ? 1 : 0;
	bk->mask = rmask(bk->width);
	bk->max_cands = max_cands ? max_cands : 4096;
	bk->htcap = 4096;
	bk->ht = rules_calloc(bk->htcap, sizeof *bk->ht);

	ctil_rules_points(bk->nin, bk->width, pts);
	bk->lvl[0] = 0;
	for (j = 0; j < bk->nin; j++)
		rbank_insert(bk, ROP_VAR, (uint32_t)j, 0, 0, &pts[(size_t)j * CTIL_RULES_P], NULL);
	for (j = 0; j < 3; j++) {
		int64_t v = rnorm(bk->width, (uint64_t)ks[j]);
		for (i = 0; i < CTIL_RULES_P; i++)
			kc[i] = v;
		rbank_insert(bk, ROP_CONST, 0, 0, 0, kc, NULL);
	}
	bk->lvl[1] = bk->n;
	bk->nlv = 1;
}

void ctil_rbank_free(struct ctil_rbank *bk)
{
	free(bk->op);
	free(bk->a);
	free(bk->b);
	free(bk->cost);
	free(bk->col);
	free(bk->ht);
	free(bk->rc);
	memset(bk, 0, sizeof *bk);
}

static int eval_col(const struct ctil_rbank *bk, uint8_t op, uint32_t a, uint32_t b, int64_t *out)
{
	const int64_t *ca = &bk->col[(size_t)a * CTIL_RULES_P];
	const int64_t *cb = rop_arity(op) > 1 ? &bk->col[(size_t)b * CTIL_RULES_P] : ca;
	int i, w = bk->width;

	for (i = 0; i < CTIL_RULES_P; i++) {
		uint64_t ua = (uint64_t)ca[i] & bk->mask;
		uint64_t ub = (uint64_t)cb[i] & bk->mask;
		uint64_t r = 0;
		switch (op) {
		case ROP_ADD:    r = ua + ub; break;
		case ROP_SUB:    r = ua - ub; break;
		case ROP_MUL:    r = ua * ub; break;
		case ROP_AND:    r = ua & ub; break;
		case ROP_OR:     r = ua | ub; break;
		case ROP_XOR:    r = ua ^ ub; break;
		case ROP_NEG:    r = 0ULL - ua; break;
		case ROP_NOT:    r = ~ua; break;
		case ROP_ANDN:   r = (~ua) & ub; break;
		case ROP_BLSR:   r = ua & (ua - 1ULL); break;
		case ROP_BLSI:   r = ua & (0ULL - ua); break;
		case ROP_BLSMSK: r = ua ^ (ua - 1ULL); break;
		case ROP_SHL:
			if (ub >= (uint64_t)w) return 0;
			r = ua << ub;
			break;
		case ROP_SHR:
			if (ub >= (uint64_t)w) return 0;
			r = ua >> ub;
			break;
		default:
			return 0;
		}
		out[i] = rnorm(w, r);
	}
	return 1;
}

static void record_cand(struct ctil_rbank *bk, uint8_t op, uint32_t a, uint32_t b,
                        uint32_t ex, uint8_t cost_l)
{
	if (bk->nrc >= bk->max_cands)
		return;
	if (bk->nrc == bk->caprc) {
		bk->caprc = bk->caprc ? bk->caprc * 2 : 256;
		bk->rc = rules_realloc(bk->rc, bk->caprc * sizeof *bk->rc);
	}
	bk->rc[bk->nrc].op = op;
	bk->rc[bk->nrc].a = a;
	bk->rc[bk->nrc].b = b;
	bk->rc[bk->nrc].ex = ex;
	bk->rc[bk->nrc].cost_l = cost_l;
	bk->rc[bk->nrc].cost_r = bk->cost[ex];
	bk->nrc++;
}

static void try_term(struct ctil_rbank *bk, uint8_t op, uint32_t a, uint32_t b, uint8_t cost)
{
	int64_t sc[CTIL_RULES_P];
	int64_t ex;
	int ar = rop_arity(op);

	/* Skip pure constant folding (all leaves constants) */
	if (ar == 1 && bk->op[a] == ROP_CONST)
		return;
	if (ar == 2 && bk->op[a] == ROP_CONST && bk->op[b] == ROP_CONST)
		return;
	if (!eval_col(bk, op, a, b, sc))
		return;
	ex = rbank_lookup(bk, sc);
	if (ex >= 0) {
		if (bk->cost[ex] < cost)
			record_cand(bk, op, a, b, (uint32_t)ex, cost);
		return;
	}
	rbank_insert(bk, op, a, b, cost, sc, NULL);
}

void ctil_rbank_enumerate(struct ctil_rbank *bk, int max_cost)
{
	static const uint8_t base_ops[] = {
		ROP_ADD, ROP_SUB, ROP_MUL, ROP_AND, ROP_OR, ROP_XOR,
		ROP_SHL, ROP_SHR, ROP_NEG, ROP_NOT
	};
	static const uint8_t bmi_ops[] = {
		ROP_ANDN, ROP_BLSR, ROP_BLSI, ROP_BLSMSK
	};
	uint8_t ops[16];
	int nops = 0, c, oi;

	for (oi = 0; oi < (int)(sizeof base_ops / sizeof base_ops[0]); oi++)
		ops[nops++] = base_ops[oi];
	if (bk->bmi1)
		for (oi = 0; oi < (int)(sizeof bmi_ops / sizeof bmi_ops[0]); oi++)
			ops[nops++] = bmi_ops[oi];

	if (max_cost > CTIL_RULES_MAXLV - 1)
		max_cost = CTIL_RULES_MAXLV - 1;

	for (c = bk->nlv; c <= max_cost; c++) {
		int rem = c - 1;
		for (oi = 0; oi < nops; oi++) {
			uint8_t op = ops[oi];
			int ar = rop_arity(op);
			if (ar == 1) {
				uint32_t a;
				for (a = bk->lvl[rem]; a < bk->lvl[rem + 1]; a++)
					try_term(bk, op, a, 0, (uint8_t)c);
			} else {
				int ca;
				for (ca = 0; ca <= rem; ca++) {
					int cb = rem - ca;
					uint32_t a, b;
					if (rop_comm(op) && ca > cb)
						continue;
					for (a = bk->lvl[ca]; a < bk->lvl[ca + 1]; a++) {
						uint32_t b0 = (rop_comm(op) && ca == cb) ? a : bk->lvl[cb];
						for (b = b0; b < bk->lvl[cb + 1]; b++)
							try_term(bk, op, a, b, (uint8_t)c);
					}
				}
			}
		}
		bk->lvl[c + 1] = bk->n;
		bk->nlv = c + 1;
	}
}

/* ---- materialize bank terms into FEG expressions ---- */

static int32_t expr_push(struct ctil_feg_expr *e, uint8_t op, int32_t a, int32_t b, int64_t ki)
{
	if (e->n == e->cap) {
		e->cap = e->cap ? e->cap * 2 : 16;
		e->op = rules_realloc(e->op, (size_t)e->cap * sizeof *e->op);
		e->a = rules_realloc(e->a, (size_t)e->cap * sizeof *e->a);
		e->b = rules_realloc(e->b, (size_t)e->cap * sizeof *e->b);
		e->ki = rules_realloc(e->ki, (size_t)e->cap * sizeof *e->ki);
	}
	e->op[e->n] = op;
	e->a[e->n] = a;
	e->b[e->n] = b;
	e->ki[e->n] = ki;
	return e->n++;
}

static uint8_t rop_to_feg(uint8_t op)
{
	switch (op) {
	case ROP_ADD:  return FEG_ADD;
	case ROP_SUB:  return FEG_SUB;
	case ROP_MUL:  return FEG_MUL;
	case ROP_AND:  return FEG_AND;
	case ROP_OR:   return FEG_OR;
	case ROP_XOR:  return FEG_XOR;
	case ROP_SHL:  return FEG_SHL;
	case ROP_SHR:  return FEG_SHR;
	case ROP_NEG:  return FEG_NEG;
	case ROP_NOT:  return FEG_NOT;
	case ROP_ANDN: return FEG_ANDN;
	default:       return FEG_NONE;
	}
}

static int32_t build_op_expr(uint8_t op, int32_t ea, int32_t eb, struct ctil_feg_expr *out)
{
	if (op == ROP_BLSR) {
		int32_t k1 = expr_push(out, FEG_CONST, 0, 0, 1);
		int32_t sub = expr_push(out, FEG_SUB, ea, k1, 0);
		return expr_push(out, FEG_AND, ea, sub, 0);
	}
	if (op == ROP_BLSI) {
		int32_t ng = expr_push(out, FEG_NEG, ea, -1, 0);
		return expr_push(out, FEG_AND, ea, ng, 0);
	}
	if (op == ROP_BLSMSK) {
		int32_t k1 = expr_push(out, FEG_CONST, 0, 0, 1);
		int32_t sub = expr_push(out, FEG_SUB, ea, k1, 0);
		return expr_push(out, FEG_XOR, ea, sub, 0);
	}
	return expr_push(out, rop_to_feg(op), ea, rop_arity(op) > 1 ? eb : -1, 0);
}

static int32_t build_entry(const struct ctil_rbank *bk, uint32_t t, struct ctil_feg_expr *out)
{
	uint8_t op = bk->op[t];
	if (op == ROP_VAR)
		return expr_push(out, FEG_VAR, (int32_t)bk->a[t], 0, 0);
	if (op == ROP_CONST)
		return expr_push(out, FEG_CONST, 0, 0, bk->col[(size_t)t * CTIL_RULES_P]);
	{
		int32_t ea = build_entry(bk, bk->a[t], out);
		int32_t eb = rop_arity(op) > 1 ? build_entry(bk, bk->b[t], out) : -1;
		return build_op_expr(op, ea, eb, out);
	}
}

void ctil_rbank_expr(const struct ctil_rbank *bk, uint32_t t, struct ctil_feg_expr *out)
{
	memset(out, 0, sizeof *out);
	out->root = build_entry(bk, t, out);
	out->cost = bk->cost[t];
}

void ctil_rbank_cand_lhs(const struct ctil_rbank *bk, const struct ctil_rcand *c,
                         struct ctil_feg_expr *out)
{
	int32_t ea, eb;
	memset(out, 0, sizeof *out);
	ea = build_entry(bk, c->a, out);
	eb = rop_arity(c->op) > 1 ? build_entry(bk, c->b, out) : -1;
	out->root = build_op_expr(c->op, ea, eb, out);
	out->cost = c->cost_l;
}

static int32_t add_feg_expr(struct ctil_feg *g, const struct ctil_feg_expr *e, int32_t i)
{
	uint8_t op = e->op[i];
	if (op == FEG_CONST)
		return ctil_feg_add_const(g, e->ki[i]);
	if (op == FEG_VAR)
		return ctil_feg_add_var(g, e->a[i]);
	if (op == FEG_NEG || op == FEG_NOT) {
		int32_t a = add_feg_expr(g, e, e->a[i]);
		return a < 0 ? -1 : ctil_feg_add_node(g, op, a, -1, 0);
	}
	if (op == FEG_WRAP || op == FEG_SEXT) {
		int32_t b = add_feg_expr(g, e, e->b[i]);
		return b < 0 ? -1 : ctil_feg_add_node(g, op, e->a[i], b, 0);
	}
	{
		int32_t a = add_feg_expr(g, e, e->a[i]);
		int32_t b = add_feg_expr(g, e, e->b[i]);
		return (a < 0 || b < 0) ? -1 : ctil_feg_add_node(g, op, a, b, 0);
	}
}

int ctil_rules_derived(const struct ctil_feg_expr *lhs, const struct ctil_feg_expr *rhs,
                       const struct ctil_feg_rule *rules, int nrules, int width)
{
	struct ctil_feg g;
	int32_t cl, cr;
	int eq;

	ctil_feg_init(&g, width, 4096);
	cl = add_feg_expr(&g, lhs, lhs->root);
	cr = add_feg_expr(&g, rhs, rhs->root);
	ctil_feg_saturate(&g, rules, nrules, 2);
	eq = (cl >= 0 && cr >= 0 && ctil_feg_find(&g, cl) == ctil_feg_find(&g, cr));
	ctil_feg_free(&g);
	return eq;
}

/* ---- ctil Lisp primitives ------------------------------------------------------------ */

#ifndef CTIL_RULES_STANDALONE

static L feg_op_kw(uint8_t op)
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
	case FEG_NEG:  return intern(":NEG");
	case FEG_NOT:  return intern(":NOT");
	case FEG_ANDN: return intern(":ANDN");
	default:       return intern(":NONE");
	}
}

static L rules_expr_to_pat_lisp(const struct ctil_feg_expr *e, int32_t i)
{
	uint8_t op = e->op[i];
	if (op == FEG_CONST)
		return mk_int64(e->ki[i]);
	if (op == FEG_VAR)
		return list2(intern(":PVAR"), mk_int64(e->a[i]));
	if (op == FEG_NEG || op == FEG_NOT)
		return list2(feg_op_kw(op), rules_expr_to_pat_lisp(e, e->a[i]));
	return list3(feg_op_kw(op),
	             rules_expr_to_pat_lisp(e, e->a[i]),
	             rules_expr_to_pat_lisp(e, e->b[i]));
}

static int64_t rules_i64(L x, const char *what, L form)
{
	if (!INTP(x))
		ctil_error(form, "%%rules: %s must be integer, got %s", what, print_to_string(x, 1));
	return (int64_t)iv_lo(x->u.i);
}

static int rules_flag(L x)
{
	if (!truthy(x)) return 0;
	if (INTP(x) && iv_sign(x->u.i) == 0) return 0;
	return 1;
}

/* (%rules-infer-candidates nin width max-cost max-cands bmi1-p)
 * -> list of (lhs-feg-pat rhs-feg-pat cost-l cost-r) */
DEF(p_rules_infer_candidates)
{
	int nin = (int)rules_i64(A0, "nin", form);
	int width = (int)rules_i64(A1, "width", form);
	int max_cost = (int)rules_i64(A2, "max-cost", form);
	uint32_t max_cands = (uint32_t)rules_i64(A3, "max-cands", form);
	int bmi1 = rules_flag(A4);
	struct ctil_rbank bk;
	L out = NIL;
	uint32_t i;

	if (nin < 1 || nin > 3)
		ctil_error(form, "%%rules-infer-candidates: nin must be 1..3");
	if (max_cost < 1 || max_cost > 4)
		ctil_error(form, "%%rules-infer-candidates: max-cost must be 1..4");

	ctil_rbank_init(&bk, nin, width, bmi1, max_cands);
	ctil_rbank_enumerate(&bk, max_cost);

	for (i = bk.nrc; i > 0; i--) {
		const struct ctil_rcand *c = &bk.rc[i - 1];
		struct ctil_feg_expr lhs, rhs;
		L ll, lr, entry;
		ctil_rbank_cand_lhs(&bk, c, &lhs);
		ctil_rbank_expr(&bk, c->ex, &rhs);
		ll = rules_expr_to_pat_lisp(&lhs, lhs.root);
		lr = rules_expr_to_pat_lisp(&rhs, rhs.root);
		entry = cons(mk_int64(c->cost_r), NIL);
		entry = cons(mk_int64(c->cost_l), entry);
		entry = cons(lr, entry);
		entry = cons(ll, entry);
		out = cons(entry, out);
		ctil_feg_expr_free(&lhs);
		ctil_feg_expr_free(&rhs);
	}

	ctil_rbank_free(&bk);
	return out;
}

void rules_init(void)
{
	defprim("%RULES-INFER-CANDIDATES", p_rules_infer_candidates, 5, 5);
}

#endif /* !CTIL_RULES_STANDALONE */
