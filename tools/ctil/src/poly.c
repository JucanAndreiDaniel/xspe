/* poly.c - exact modular polynomial identity prover mod 2^w
 * (port of ucas src/stoch.c: ppoly_norm, ppoly_mul, ff_zero, poly_identity).
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include "poly.h"

#include <stdlib.h>
#include <string.h>

#ifndef CTIL_POLY_STANDALONE
#include "lisp.h"
#endif

static void *pi_calloc(size_t n, size_t sz)
{
	void *p = calloc(n ? n : 1, sz ? sz : 1);
	if (!p) {
#ifndef CTIL_POLY_STANDALONE
		ctil_error(NULL, "poly: out of memory");
#else
		abort();
#endif
	}
	return p;
}

static void *pi_realloc(void *ptr, size_t sz)
{
	void *p = realloc(ptr, sz ? sz : 1);
	if (!p) {
#ifndef CTIL_POLY_STANDALONE
		ctil_error(NULL, "poly: out of memory");
#else
		abort();
#endif
	}
	return p;
}

struct pmono {
	uint64_t c;
	uint8_t e[CTIL_PI_MAXV];
};

struct ppoly {
	struct pmono *m;
	int n;
};

struct pi_ctx {
	int32_t atom[CTIL_PI_MAXV];
	int na, w, fail;
	uint64_t mask;
};

static int pmono_cmp(const void *a, const void *b)
{
	return memcmp(((const struct pmono *)a)->e,
	              ((const struct pmono *)b)->e, CTIL_PI_MAXV);
}

static void ppoly_norm(struct pi_ctx *pi, struct ppoly *p)
{
	int i, n = 0;

	if (p->n > 1)
		qsort(p->m, (size_t)p->n, sizeof *p->m, pmono_cmp);
	for (i = 0; i < p->n; i++) {
		if (n && !memcmp(p->m[n - 1].e, p->m[i].e, CTIL_PI_MAXV))
			p->m[n - 1].c = (p->m[n - 1].c + p->m[i].c) & pi->mask;
		else
			p->m[n++] = p->m[i];
	}
	p->n = 0;
	for (i = 0; i < n; i++)
		if (p->m[i].c & pi->mask)
			p->m[p->n++] = p->m[i];
	if (p->n > CTIL_PI_MAXT)
		pi->fail = 1;
}

static void ppoly_const(const struct pi_ctx *pi, struct ppoly *p, uint64_t c)
{
	p->m = pi_calloc(1, sizeof *p->m);
	p->n = (c & pi->mask) != 0;
	p->m[0].c = c & pi->mask;
}

/* p += s * q (mod 2^w) */
static void ppoly_addto(struct pi_ctx *pi, struct ppoly *p, const struct ppoly *q, uint64_t s)
{
	int i;

	p->m = pi_realloc(p->m, (size_t)(p->n + q->n + 1) * sizeof *p->m);
	for (i = 0; i < q->n; i++) {
		p->m[p->n] = q->m[i];
		p->m[p->n++].c = (q->m[i].c * s) & pi->mask;
	}
	ppoly_norm(pi, p);
}

static void ppoly_mul(struct pi_ctx *pi, struct ppoly *r,
                      const struct ppoly *a, const struct ppoly *b)
{
	int i, j, k;

	r->n = 0;
	if ((int64_t)a->n * (int64_t)b->n > (1 << 20)) {
		pi->fail = 1;
		ppoly_const(pi, r, 0);
		return;
	}
	r->m = pi_calloc((size_t)a->n * (size_t)b->n + 1, sizeof *r->m);
	for (i = 0; i < a->n; i++) {
		for (j = 0; j < b->n; j++) {
			struct pmono *t = &r->m[r->n++];
			t->c = (a->m[i].c * b->m[j].c) & pi->mask;
			for (k = 0; k < CTIL_PI_MAXV; k++) {
				int e = a->m[i].e[k] + b->m[j].e[k];
				if (e > CTIL_PI_MAXE)
					pi->fail = 1;
				t->e[k] = (uint8_t)(e > CTIL_PI_MAXE ? CTIL_PI_MAXE : e);
			}
		}
	}
	ppoly_norm(pi, r);
}

static int pi_intern_atom(struct pi_ctx *pi, int32_t atom_id)
{
	int i;
	for (i = 0; i < pi->na; i++)
		if (pi->atom[i] == atom_id)
			return i;
	if (pi->na >= CTIL_PI_MAXV) {
		pi->fail = 1;
		return -1;
	}
	pi->atom[pi->na] = atom_id;
	return pi->na++;
}

static void pi_expand(struct pi_ctx *pi, const struct ctil_pnode *nodes, int nn,
                      int idx, struct ppoly *p, int depth)
{
	struct ppoly a, b;
	const struct ctil_pnode *nd;

	if (pi->fail || depth > 400 || idx < 0 || idx >= nn) {
		pi->fail = 1;
		ppoly_const(pi, p, 0);
		return;
	}
	nd = &nodes[idx];
	switch (nd->op) {
	case POP_CONST:
		ppoly_const(pi, p, (uint64_t)nd->ki);
		return;
	case POP_VAR: {
		int v = pi_intern_atom(pi, nd->a);
		ppoly_const(pi, p, v >= 0 ? 1ULL : 0ULL);
		if (v >= 0)
			p->m[0].e[v] = 1;
		return;
	}
	case POP_NEG:
		pi_expand(pi, nodes, nn, nd->a, &a, depth + 1);
		ppoly_const(pi, p, 0);
		ppoly_addto(pi, p, &a, pi->mask);
		free(a.m);
		return;
	case POP_NOT:
		/* ~x == -1 - x (mod 2^w) */
		pi_expand(pi, nodes, nn, nd->a, &a, depth + 1);
		ppoly_const(pi, p, pi->mask);
		ppoly_addto(pi, p, &a, pi->mask);
		free(a.m);
		return;
	case POP_ADD:
	case POP_SUB:
		pi_expand(pi, nodes, nn, nd->a, p, depth + 1);
		pi_expand(pi, nodes, nn, nd->b, &b, depth + 1);
		ppoly_addto(pi, p, &b, nd->op == POP_ADD ? 1ULL : pi->mask);
		free(b.m);
		return;
	case POP_MUL:
		pi_expand(pi, nodes, nn, nd->a, &a, depth + 1);
		pi_expand(pi, nodes, nn, nd->b, &b, depth + 1);
		ppoly_mul(pi, p, &a, &b);
		free(a.m);
		free(b.m);
		return;
	case POP_SHL:
		if (nd->ki < 0 || nd->ki >= 64) {
			pi->fail = 1;
			ppoly_const(pi, p, 0);
			return;
		}
		pi_expand(pi, nodes, nn, nd->a, &a, depth + 1);
		ppoly_const(pi, &b, nd->ki >= pi->w ? 0ULL : (1ULL << (unsigned)nd->ki));
		ppoly_mul(pi, p, &a, &b);
		free(a.m);
		free(b.m);
		return;
	case POP_WRAP:
	case POP_SEXT:
		/* Reduction/sign-ext of width >= pi->w preserves all low pi->w bits. */
		if (nd->b >= pi->w) {
			pi_expand(pi, nodes, nn, nd->a, p, depth + 1);
			return;
		}
		pi->fail = 1;
		ppoly_const(pi, p, 0);
		return;
	default:
		pi->fail = 1;
		ppoly_const(pi, p, 0);
		return;
	}
}

static int ppoly_deg(const struct ppoly *p)
{
	int i, k, d = 0;

	for (i = 0; i < p->n; i++) {
		int s = 0;
		for (k = 0; k < CTIL_PI_MAXV; k++)
			s += p->m[i].e[k];
		if (s > d)
			d = s;
	}
	return d;
}

/* Exact port of ucas/src/stoch.c:ff_zero:
 * Express difference polynomial d in falling factorials x^(j) = j! * C(x, j)
 * via Stirling numbers of the second kind S(k, j).
 * Every term c * prod x_k^(j_k) vanishes mod 2^w at every integer point iff
 * 2^w divides c * prod j_k! (exact characterization over Z / 2^w Z!). */
static int ff_zero(struct pi_ctx *pi, const struct ppoly *d)
{
	static uint64_t S[CTIL_PI_MAXE + 1][CTIL_PI_MAXE + 1];
	static uint64_t fact[CTIL_PI_MAXE + 1];
	struct ppoly ff = { NULL, 0 };
	int i, k, j, ok = 1;

	if (!fact[0]) {
		S[0][0] = 1;
		for (k = 1; k <= CTIL_PI_MAXE; k++)
			for (j = 1; j <= k; j++)
				S[k][j] = (uint64_t)j * S[k - 1][j] + S[k - 1][j - 1];
		fact[0] = 1;
		for (j = 1; j <= CTIL_PI_MAXE; j++)
			fact[j] = fact[j - 1] * (uint64_t)j;
	}

	for (i = 0; i < d->n && !pi->fail; i++) {
		const struct pmono *m = &d->m[i];
		int jv[CTIL_PI_MAXV];
		for (k = 0; k < CTIL_PI_MAXV; k++)
			jv[k] = m->e[k] ? 1 : 0;
		for (;;) {
			struct pmono t;
			t.c = m->c;
			for (k = 0; k < CTIL_PI_MAXV; k++) {
				t.e[k] = (uint8_t)jv[k];
				t.c *= S[m->e[k]][jv[k]];
			}
			t.c &= pi->mask;
			if (t.c) {
				if (ff.n % 256 == 0)
					ff.m = pi_realloc(ff.m, (size_t)(ff.n + 256) * sizeof *ff.m);
				ff.m[ff.n++] = t;
				if (ff.n > 64 * CTIL_PI_MAXT)
					pi->fail = 1;
			}
			for (k = 0; k < CTIL_PI_MAXV; k++) {
				if (!m->e[k])
					continue;
				if (jv[k] < m->e[k]) {
					jv[k]++;
					break;
				}
				jv[k] = 1;
			}
			if (k == CTIL_PI_MAXV || pi->fail)
				break;
		}
	}
	if (!pi->fail)
		ppoly_norm(pi, &ff);
	for (i = 0; i < ff.n && ok && !pi->fail; i++) {
		uint64_t c = ff.m[i].c;
		for (k = 0; k < CTIL_PI_MAXV; k++)
			c *= fact[ff.m[i].e[k]];
		ok = (c & pi->mask) == 0;
	}
	free(ff.m);
	return ok && !pi->fail;
}

int ctil_poly_identity(const struct ctil_pnode *a, int na, int root_a,
                       const struct ctil_pnode *b, int nb, int root_b,
                       int width, struct ctil_poly_result *out)
{
	struct pi_ctx pi;
	struct ppoly pa = { NULL, 0 }, pb = { NULL, 0 };
	int da, db, kind = CTIL_POLY_UNKNOWN;

	if (out) {
		out->kind = CTIL_POLY_UNKNOWN;
		out->deg = 0;
		out->natoms = 0;
	}
	if (width < 1 || width > 64)
		return CTIL_POLY_UNKNOWN;

	memset(&pi, 0, sizeof pi);
	pi.w = width;
	pi.mask = width >= 64 ? ~0ULL : (1ULL << (unsigned)width) - 1ULL;

	pi_expand(&pi, a, na, root_a, &pa, 0);
	pi_expand(&pi, b, nb, root_b, &pb, 0);
	if (pi.fail) {
		free(pa.m);
		free(pb.m);
		return CTIL_POLY_UNKNOWN;
	}

	da = ppoly_deg(&pa);
	db = ppoly_deg(&pb);
	if (out) {
		out->deg = da > db ? da : db;
		out->natoms = pi.na;
	}

	/* diff = pa - pb (mod 2^w) */
	ppoly_addto(&pi, &pa, &pb, pi.mask);
	if (!pi.fail) {
		if (pa.n == 0)
			kind = CTIL_POLY_IDENTICAL;
		else if (ff_zero(&pi, &pa))
			kind = CTIL_POLY_FALLING_ZERO;
	}
	if (out)
		out->kind = kind;

	free(pa.m);
	free(pb.m);
	return kind;
}

/* ---- ctil Lisp primitives ---- */
#ifndef CTIL_POLY_STANDALONE

#define A0 car(args)
#define A1 car(cdr(args))
#define A2 car(cdr(cdr(args)))
#define DEF(name) static L name(L args, L form)

struct pbuf {
	struct ctil_pnode *v;
	int n, cap;
};

static int pbuf_push(struct pbuf *b, uint8_t op, int32_t a, int32_t c, int64_t ki)
{
	if (b->n == b->cap) {
		b->cap = b->cap ? b->cap * 2 : 32;
		b->v = pi_realloc(b->v, (size_t)b->cap * sizeof *b->v);
	}
	b->v[b->n].op = op;
	b->v[b->n].a = a;
	b->v[b->n].b = c;
	b->v[b->n].ki = ki;
	return b->n++;
}

static int parse_pexpr(struct pbuf *b, L x, L form)
{
	L hd;
	const char *s;

	if (INTP(x))
		return pbuf_push(b, POP_CONST, -1, -1, (int64_t)iv_lo(x->u.i));
	if (!CONSP(x) || !SYMBOLP(CAR(x)))
		return -1;
	hd = CAR(x);
	/* a keyword's name keeps its colon (obj.c's pkg_intern): the op is the name after it */
	s = hd->u.s.name[0] == ':' ? hd->u.s.name + 1 : hd->u.s.name;
	if (!strcmp(s, "VAR")) {
		L id = car(CDR(x));
		if (!INTP(id))
			return -1;
		return pbuf_push(b, POP_VAR, (int32_t)iv_to_i64(id->u.i), -1, 0);
	}
	if (!strcmp(s, "NEG")) {
		int a = parse_pexpr(b, car(CDR(x)), form);
		return a < 0 ? -1 : pbuf_push(b, POP_NEG, a, -1, 0);
	}
	if (!strcmp(s, "NOT")) {
		int a = parse_pexpr(b, car(CDR(x)), form);
		return a < 0 ? -1 : pbuf_push(b, POP_NOT, a, -1, 0);
	}
	if (!strcmp(s, "ADD") || !strcmp(s, "SUB") || !strcmp(s, "MUL")) {
		uint8_t op = !strcmp(s, "ADD") ? POP_ADD : !strcmp(s, "SUB") ? POP_SUB : POP_MUL;
		int a = parse_pexpr(b, car(CDR(x)), form);
		int c = parse_pexpr(b, car(cdr(CDR(x))), form);
		return (a < 0 || c < 0) ? -1 : pbuf_push(b, op, a, c, 0);
	}
	if (!strcmp(s, "SHL")) {
		L k = car(cdr(CDR(x)));
		int a = parse_pexpr(b, car(CDR(x)), form);
		if (a < 0 || !INTP(k))
			return -1;
		return pbuf_push(b, POP_SHL, a, -1, iv_to_i64(k->u.i));
	}
	if (!strcmp(s, "WRAP") || !strcmp(s, "SEXT")) {
		L w = car(CDR(x));
		int a = parse_pexpr(b, car(cdr(CDR(x))), form);
		if (a < 0 || !INTP(w))
			return -1;
		return pbuf_push(b, !strcmp(s, "WRAP") ? POP_WRAP : POP_SEXT,
		                 a, (int32_t)iv_to_i64(w->u.i), 0);
	}
	return -1;
}

static L poly_run_prim(L ea, L eb, L ew, L form, int detailed)
{
	struct pbuf ba = { NULL, 0, 0 }, bb = { NULL, 0, 0 };
	struct ctil_poly_result res;
	int ra, rb, w, kind;

	if (!INTP(ew))
		ctil_error(form, "%%poly-identity: width must be integer");
	w = (int)iv_to_i64(ew->u.i);
	ra = parse_pexpr(&ba, ea, form);
	rb = parse_pexpr(&bb, eb, form);
	if (ra < 0 || rb < 0) {
		free(ba.v);
		free(bb.v);
		return NIL;
	}
	kind = ctil_poly_identity(ba.v, ba.n, ra, bb.v, bb.n, rb, w, &res);
	free(ba.v);
	free(bb.v);
	if (kind == CTIL_POLY_UNKNOWN)
		return NIL;
	if (!detailed)
		return T;
	return list3(intern(kind == CTIL_POLY_IDENTICAL ? ":IDENTICAL" : ":FALLING-FACTORIAL"),
	             mk_int64(res.deg), mk_int64(res.natoms));
}

/* (%poly-identity expr-a expr-b width) -> T or NIL */
DEF(p_poly_identity)
{
	return poly_run_prim(A0, A1, A2, form, 0);
}

/* (%poly-identity-info expr-a expr-b width) -> (:identical/:falling-factorial deg natoms) or NIL */
DEF(p_poly_identity_info)
{
	return poly_run_prim(A0, A1, A2, form, 1);
}

void poly_init(void)
{
	defprim("%POLY-IDENTITY", p_poly_identity, 3, 3);
	defprim("%POLY-IDENTITY-INFO", p_poly_identity_info, 3, 3);
}

#endif /* !CTIL_POLY_STANDALONE */
