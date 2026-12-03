/* Bit-precise proofs at transpile time: an and-inverter graph and a CDCL solver.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The isel prover (src/isel/prove.lisp) bit-blasts core-vocabulary
 * expressions into one AIG (two-input AND gates with optionally negated
 * edges, structurally hashed, constants folded) and asks whether a literal
 * can be true: CDCL on the Tseitin clauses of its cone, with first-UIP
 * learning, two watched literals, VSIDS on a binary heap, phase saving and
 * Luby restarts, under a conflict budget.
 *
 * The algorithms follow ucas 7677671a src/sat.c (the AIG, the solver and
 * the cone encoding), reimplemented here without its certificate code;
 * CDCL itself is [GRASP99] and [CHAFF01] (docs/refs.md).
 *
 * A literal is 2 * node + negated; node 0 is the constant false, so literal
 * 0 is false and 1 is true. There is one graph, reset by %AIG-RESET.
 *
 *   (%aig-reset)          -> t
 *   (%aig-input)          -> a fresh input's literal
 *   (%aig-and a b)        -> literal of a AND b (also %aig-or, %aig-xor, %aig-mux s t e)
 *   (%aig-sat l budget)   -> :unsat, :sat (a model is kept) or :unknown
 *                            (BUDGET conflicts spent; 0 means no limit)
 *   (%aig-value l)        -> 0 or 1: L in the last model
 *   (%aig-stats)          -> (nodes conflicts decisions) of the graph and the last call
 *   (%aig-node n)         -> (a b): node N's operands, nil past the graph (for tests)
 *
 * GET-INTERNAL-REAL-TIME (CL) is here too: microseconds of a monotonic clock,
 * for build-time reports of proof and synthesis times.
 */
#define _DEFAULT_SOURCE /* glibc: clock_gettime under -std=c99 */
#include "lisp.h"

#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef uint32_t lit;
#define L_FALSE 0u
#define L_TRUE 1u
#define L_NOT(l) ((l) ^ 1u)
#define VAR(l) ((l) >> 1)
#define NEG(l) ((l) & 1u)

static void *xmalloc(size_t n)
{
	void *p = malloc(n ? n : 1);
	if (!p) {
		fprintf(stderr, "ctil: out of memory (aig)\n");
		exit(1);
	}
	return p;
}
static void *xcalloc(size_t n, size_t k)
{
	void *p = calloc(n ? n : 1, k ? k : 1);
	if (!p) {
		fprintf(stderr, "ctil: out of memory (aig)\n");
		exit(1);
	}
	return p;
}
static void *xrealloc(void *p, size_t n)
{
	p = realloc(p, n ? n : 1);
	if (!p) {
		fprintf(stderr, "ctil: out of memory (aig)\n");
		exit(1);
	}
	return p;
}

/* ---- the graph ---- */

static struct {
	lit *f0, *f1;
	int n, cap;
	uint32_t *ht, hcap;
	signed char *val;	/* the last model, per node */
	int nval;		/* nodes it covers */
} G;

static long last_conflicts, last_decisions;

static void aig_reset(void)
{
	G.nval = 0;
	free(G.f0);
	free(G.f1);
	free(G.ht);
	free(G.val);
	memset(&G, 0, sizeof G);
	G.cap = 1024;
	G.f0 = xmalloc((size_t)G.cap * sizeof *G.f0);
	G.f1 = xmalloc((size_t)G.cap * sizeof *G.f1);
	G.f0[0] = G.f1[0] = 0;
	G.n = 1;
	G.hcap = 4096;
	G.ht = xcalloc(G.hcap, sizeof *G.ht);
}

static uint32_t node_new(lit a, lit b)
{
	if (G.n == G.cap) {
		G.cap *= 2;
		G.f0 = xrealloc(G.f0, (size_t)G.cap * sizeof *G.f0);
		G.f1 = xrealloc(G.f1, (size_t)G.cap * sizeof *G.f1);
	}
	G.f0[G.n] = a;
	G.f1[G.n] = b;
	return (uint32_t)G.n++;
}

static uint32_t hslot(lit a, lit b)
{
	return (uint32_t)(((uint64_t)a * 0x9e3779b1u + (uint64_t)b * 0x85ebca6bu) & (G.hcap - 1));
}

static void rehash(void)
{
	uint32_t i, k;
	free(G.ht);
	G.hcap *= 2;
	G.ht = xcalloc(G.hcap, sizeof *G.ht);
	for (i = 1; i < (uint32_t)G.n; i++)
		if (G.f0[i] || G.f1[i]) {
			k = hslot(G.f0[i], G.f1[i]);
			while (G.ht[k])
				k = (k + 1) & (G.hcap - 1);
			G.ht[k] = i + 1;
		}
}

static lit aig_and(lit a, lit b)
{
	uint32_t k, nd;
	if (a > b) {
		lit t = a;
		a = b;
		b = t;
	}
	if (a == L_FALSE || a == L_NOT(b))
		return L_FALSE;
	if (a == L_TRUE || a == b)
		return b;
	if ((uint32_t)G.n * 2 >= G.hcap)
		rehash();
	k = hslot(a, b);
	while (G.ht[k]) {
		nd = G.ht[k] - 1;
		if (G.f0[nd] == a && G.f1[nd] == b)
			return nd << 1;
		k = (k + 1) & (G.hcap - 1);
	}
	nd = node_new(a, b);
	G.ht[k] = nd + 1;
	return nd << 1;
}

static lit aig_or(lit a, lit b) { return L_NOT(aig_and(L_NOT(a), L_NOT(b))); }

static lit aig_xor(lit a, lit b)
{
	lit x, y;
	if (a == L_FALSE)
		return b;
	if (b == L_FALSE)
		return a;
	if (a == L_TRUE)
		return L_NOT(b);
	if (b == L_TRUE)
		return L_NOT(a);
	if (a == b)
		return L_FALSE;
	if (a == L_NOT(b))
		return L_TRUE;
	x = aig_and(a, L_NOT(b));
	y = aig_and(L_NOT(a), b);
	return aig_or(x, y);
}

static lit aig_mux(lit s, lit t, lit e)
{
	lit x, y;
	if (s == L_TRUE || t == e)
		return t;
	if (s == L_FALSE)
		return e;
	x = aig_and(s, t);
	y = aig_and(L_NOT(s), e);
	return aig_or(x, y);
}

/* ---- the graph for blast.c (src/isel/prove.lisp's bit vectors in C) ----
 * A literal %AIG-AND and the others take: below 2^32 and a node of the graph, which exists */
int sat_lit_ok(int64_t v) { return v >= 0 && v <= (int64_t)UINT32_MAX && G.f0 && VAR((lit)v) < (uint32_t)G.n; }
uint32_t sat_input(void)
{
	if (!G.f0)
		aig_reset();
	return node_new(0, 0) << 1;
}
uint32_t sat_and(uint32_t a, uint32_t b) { return aig_and(a, b); }
uint32_t sat_or(uint32_t a, uint32_t b) { return aig_or(a, b); }
uint32_t sat_xor(uint32_t a, uint32_t b) { return aig_xor(a, b); }
uint32_t sat_mux(uint32_t s, uint32_t t, uint32_t e) { return aig_mux(s, t, e); }

/* ---- the solver ---- */

struct solver {
	int nv;
	signed char *as;	/* per variable: -1 unassigned, 0, 1 */
	int *lev, *rsn;		/* level; reason clause or -1 */
	signed char *phase;
	double *act, inc;
	int *heap, *hpos, nheap;
	lit *trail;
	int ntrail, qhead;
	int *tlim, nlev;
	lit *ar;		/* clause literals, one arena */
	int nar, arcap;
	int *cst, *clen, ncl, clcap;
	int **w, *wn, *wcap;	/* per literal: the clauses watching its negation */
	char *seen;
	int unsat;
};

static int lval(const struct solver *s, lit l)
{
	int a = s->as[VAR(l)];
	return a < 0 ? -1 : a ^ (int)NEG(l);
}

static void watch(struct solver *s, lit l, int c)
{
	if (s->wn[l] == s->wcap[l]) {
		s->wcap[l] = s->wcap[l] ? s->wcap[l] * 2 : 4;
		s->w[l] = xrealloc(s->w[l], (size_t)s->wcap[l] * sizeof **s->w);
	}
	s->w[l][s->wn[l]++] = c;
}

static void hup(struct solver *s, int i)
{
	int v = s->heap[i];
	while (i > 0 && s->act[s->heap[(i - 1) / 2]] < s->act[v]) {
		s->heap[i] = s->heap[(i - 1) / 2];
		s->hpos[s->heap[i]] = i;
		i = (i - 1) / 2;
	}
	s->heap[i] = v;
	s->hpos[v] = i;
}

static void hdown(struct solver *s, int i)
{
	int v = s->heap[i];
	for (;;) {
		int c = 2 * i + 1;
		if (c >= s->nheap)
			break;
		if (c + 1 < s->nheap && s->act[s->heap[c + 1]] > s->act[s->heap[c]])
			c++;
		if (s->act[s->heap[c]] <= s->act[v])
			break;
		s->heap[i] = s->heap[c];
		s->hpos[s->heap[i]] = i;
		i = c;
	}
	s->heap[i] = v;
	s->hpos[v] = i;
}

static void hpush(struct solver *s, int v)
{
	if (s->hpos[v] >= 0)
		return;
	s->heap[s->nheap] = v;
	s->hpos[v] = s->nheap++;
	hup(s, s->nheap - 1);
}

static int hpop(struct solver *s)
{
	int v = s->heap[0];
	s->hpos[v] = -1;
	if (--s->nheap > 0) {
		s->heap[0] = s->heap[s->nheap];
		s->hpos[s->heap[0]] = 0;
		hdown(s, 0);
	}
	return v;
}

static void bump(struct solver *s, int v)
{
	if ((s->act[v] += s->inc) > 1e100) {
		int i;
		for (i = 0; i < s->nv; i++)
			s->act[i] *= 1e-100;
		s->inc *= 1e-100;
	}
	if (s->hpos[v] >= 0)
		hup(s, s->hpos[v]);
}

static void assign(struct solver *s, lit l, int reason)
{
	int v = (int)VAR(l);
	s->as[v] = (signed char)!NEG(l);
	s->lev[v] = s->nlev;
	s->rsn[v] = reason;
	s->trail[s->ntrail++] = l;
}

static void clause(struct solver *s, const lit *c, int n)
{
	int k;
	if (s->unsat)
		return;
	if (n == 1) {
		int v = lval(s, c[0]);
		if (v == 0)
			s->unsat = 1;
		else if (v < 0)
			assign(s, c[0], -1);
		return;
	}
	if (s->ncl == s->clcap) {
		s->clcap = s->clcap ? s->clcap * 2 : 1024;
		s->cst = xrealloc(s->cst, (size_t)s->clcap * sizeof *s->cst);
		s->clen = xrealloc(s->clen, (size_t)s->clcap * sizeof *s->clen);
	}
	while (s->nar + n > s->arcap) {
		s->arcap = s->arcap ? s->arcap * 2 : 4096;
		s->ar = xrealloc(s->ar, (size_t)s->arcap * sizeof *s->ar);
	}
	s->cst[s->ncl] = s->nar;
	s->clen[s->ncl] = n;
	for (k = 0; k < n; k++)
		s->ar[s->nar++] = c[k];
	watch(s, L_NOT(c[0]), s->ncl);
	watch(s, L_NOT(c[1]), s->ncl);
	s->ncl++;
}

static int propagate(struct solver *s)
{
	while (s->qhead < s->ntrail) {
		lit p = s->trail[s->qhead++];
		int *ws = s->w[p], n = s->wn[p], i, j;
		for (i = j = 0; i < n; i++) {
			int c = ws[i], len = s->clen[c], k;
			lit *cl = s->ar + s->cst[c], fl = L_NOT(p);
			if (cl[0] == fl) {
				cl[0] = cl[1];
				cl[1] = fl;
			}
			if (lval(s, cl[0]) == 1) {
				ws[j++] = c;
				continue;
			}
			for (k = 2; k < len; k++)
				if (lval(s, cl[k]) != 0) {
					cl[1] = cl[k];
					cl[k] = fl;
					watch(s, L_NOT(cl[1]), c);
					break;
				}
			if (k < len)
				continue;
			ws[j++] = c;
			if (lval(s, cl[0]) == 0) {
				for (i++; i < n; i++)
					ws[j++] = ws[i];
				s->wn[p] = j;
				return c;
			}
			assign(s, cl[0], c);
		}
		s->wn[p] = j;
	}
	return -1;
}

static void backtrack(struct solver *s, int lev)
{
	if (s->nlev <= lev)
		return;
	while (s->ntrail > s->tlim[lev]) {
		lit l = s->trail[--s->ntrail];
		int v = (int)VAR(l);
		s->phase[v] = s->as[v];
		s->as[v] = -1;
		hpush(s, v);
	}
	s->qhead = s->ntrail;
	s->nlev = lev;
}

/* first-UIP learning: the clause in OUT, its asserting literal first */
static int analyze(struct solver *s, int confl, lit *out, int *bt)
{
	int path = 0, n = 1, idx = s->ntrail - 1, k;
	lit p = 0;
	do {
		lit *cl = s->ar + s->cst[confl];
		int len = s->clen[confl];
		for (k = p ? 1 : 0; k < len; k++) {
			int v = (int)VAR(cl[k]);
			if (s->seen[v] || s->lev[v] == 0)
				continue;
			s->seen[v] = 1;
			bump(s, v);
			if (s->lev[v] >= s->nlev)
				path++;
			else
				out[n++] = cl[k];
		}
		while (!s->seen[VAR(s->trail[idx])])
			idx--;
		p = s->trail[idx--];
		confl = s->rsn[VAR(p)];
		s->seen[VAR(p)] = 0;
		path--;
		if (path > 0 && confl >= 0) {
			lit *rc = s->ar + s->cst[confl];
			if (rc[0] != p)
				for (k = 1; k < s->clen[confl]; k++)
					if (rc[k] == p) {
						rc[k] = rc[0];
						rc[0] = p;
						break;
					}
		}
	} while (path > 0);
	out[0] = L_NOT(p);
	*bt = 0;
	for (k = 1; k < n; k++) {
		s->seen[VAR(out[k])] = 0;
		if (s->lev[VAR(out[k])] > *bt) {
			lit t;
			*bt = s->lev[VAR(out[k])];
			t = out[1];
			out[1] = out[k];
			out[k] = t;
		}
	}
	return n;
}

static int luby(int x)
{
	int size, seq;
	for (size = 1, seq = 0; size < x + 1; seq++, size = 2 * size + 1)
		;
	while (size - 1 != x) {
		size = (size - 1) >> 1;
		seq--;
		x = x % size;
	}
	return 1 << (seq < 20 ? seq : 20);
}

/* 1 sat, 0 unsat, -1 budget spent */
static int solve(struct solver *s, long budget)
{
	long confl = 0, dec = 0;
	int restarts = 0, limit = 100 * luby(0), since = 0;
	lit *learnt = xmalloc((size_t)(s->nv + 1) * sizeof *learnt);
	int r = -1;
	if (s->unsat) {
		free(learnt);
		return 0;
	}
	for (;;) {
		int c = propagate(s);
		if (c >= 0) {
			int n, bt;
			confl++;
			since++;
			if (s->nlev == 0) {
				r = 0;
				break;
			}
			n = analyze(s, c, learnt, &bt);
			backtrack(s, bt);
			if (n == 1)
				assign(s, learnt[0], -1);
			else {
				clause(s, learnt, n);
				assign(s, learnt[0], s->ncl - 1);
			}
			s->inc *= 1.05;
			if (budget > 0 && confl >= budget)
				break;
			continue;
		}
		if (since >= limit) {
			since = 0;
			limit = 100 * luby(++restarts);
			backtrack(s, 0);
			continue;
		}
		{
			int v = -1;
			while (s->nheap > 0) {
				v = hpop(s);
				if (s->as[v] < 0)
					break;
				v = -1;
			}
			if (v < 0) {
				r = 1;
				break;
			}
			dec++;
			s->tlim[s->nlev++] = s->ntrail;
			assign(s, (lit)(2 * v) | (lit)(s->phase[v] == 1 ? 0 : 1), -1);
		}
	}
	free(learnt);
	last_conflicts = confl;
	last_decisions = dec;
	return r;
}

/* can GOAL be true? Tseitin clauses of its cone, then CDCL */
static int aig_sat(lit goal, long budget)
{
	struct solver s;
	int i, r, top = 0, *stack;
	char *in;
	last_conflicts = last_decisions = 0;
	if (goal == L_FALSE)
		return 0;
	memset(&s, 0, sizeof s);
	s.nv = G.n;
	s.as = xmalloc((size_t)s.nv);
	memset(s.as, -1, (size_t)s.nv);
	s.lev = xcalloc((size_t)s.nv, sizeof *s.lev);
	s.rsn = xcalloc((size_t)s.nv, sizeof *s.rsn);
	s.phase = xcalloc((size_t)s.nv, 1);
	s.act = xcalloc((size_t)s.nv, sizeof *s.act);
	s.inc = 1;
	s.heap = xmalloc((size_t)s.nv * sizeof *s.heap);
	s.hpos = xmalloc((size_t)s.nv * sizeof *s.hpos);
	for (i = 0; i < s.nv; i++)
		s.hpos[i] = -1;
	s.trail = xmalloc((size_t)s.nv * sizeof *s.trail);
	s.tlim = xmalloc((size_t)(s.nv + 1) * sizeof *s.tlim);
	s.w = xcalloc((size_t)s.nv * 2, sizeof *s.w);
	s.wn = xcalloc((size_t)s.nv * 2, sizeof *s.wn);
	s.wcap = xcalloc((size_t)s.nv * 2, sizeof *s.wcap);
	s.seen = xcalloc((size_t)s.nv, 1);
	{
		lit u = L_TRUE; /* variable 0 is false */
		clause(&s, &u, 1);
	}
	in = xcalloc((size_t)s.nv, 1);
	stack = xmalloc((size_t)s.nv * sizeof *stack);
	stack[top++] = (int)VAR(goal);
	in[VAR(goal)] = 1;
	while (top > 0) {
		int v = stack[--top];
		lit a = G.f0[v], b = G.f1[v];
		if (v == 0)
			continue;
		hpush(&s, v);
		if (a == 0 && b == 0)
			continue; /* an input */
		{
			lit o = (lit)(2 * v), c1[2], c2[2], c3[3];
			c1[0] = L_NOT(o), c1[1] = a;
			c2[0] = L_NOT(o), c2[1] = b;
			c3[0] = o, c3[1] = L_NOT(a), c3[2] = L_NOT(b);
			clause(&s, c1, 2);
			clause(&s, c2, 2);
			clause(&s, c3, 3);
		}
		if (!in[VAR(a)]) {
			in[VAR(a)] = 1;
			stack[top++] = (int)VAR(a);
		}
		if (!in[VAR(b)]) {
			in[VAR(b)] = 1;
			stack[top++] = (int)VAR(b);
		}
	}
	clause(&s, &goal, 1);
	r = solve(&s, budget);
	if (r == 1) {
		/* inputs from the model, gates evaluated (nodes are in
		 * topological order); the model is checked against the goal */
		free(G.val);
		G.val = xmalloc((size_t)s.nv);
		G.nval = s.nv;
		for (i = 0; i < s.nv; i++) {
			if (i == 0)
				G.val[i] = 0;
			else if (G.f0[i] == 0 && G.f1[i] == 0)
				G.val[i] = (signed char)(s.as[i] == 1);
			else
				G.val[i] = (signed char)((G.val[VAR(G.f0[i])] ^ (int)NEG(G.f0[i])) &
							 (G.val[VAR(G.f1[i])] ^ (int)NEG(G.f1[i])));
		}
		if ((G.val[VAR(goal)] ^ (int)NEG(goal)) != 1) {
			fprintf(stderr, "ctil: %%aig-sat: model does not satisfy the goal\n");
			abort();
		}
	}
	free(in);
	free(stack);
	for (i = 0; i < s.nv * 2; i++)
		free(s.w[i]);
	free(s.w);
	free(s.wn);
	free(s.wcap);
	free(s.as);
	free(s.lev);
	free(s.rsn);
	free(s.phase);
	free(s.act);
	free(s.heap);
	free(s.hpos);
	free(s.trail);
	free(s.tlim);
	free(s.seen);
	free(s.ar);
	free(s.cst);
	free(s.clen);
	return r;
}

/* ---- the primitives ---- */

#define A0 car(args)
#define A1 car(cdr(args))
#define A2 car(cdr(cdr(args)))
#define DEF(name) static L name(L args, L form)

static lit lit_arg(L x, L form)
{
	int64_t v;
	if (!INTP(x) || !iv_fits_i64(x->u.i))
		ctil_error(form, "%s is not an AIG literal", print_to_string(x, 1));
	v = iv_to_i64(x->u.i);
	if (v < 0 || G.f0 == NULL || VAR((lit)v) >= (uint32_t)G.n)
		ctil_error(form, "%s is not an AIG literal", print_to_string(x, 1));
	return (lit)v;
}

static L lit_obj(lit l) { return mk_int64((int64_t)l); }

DEF(p_aig_reset)
{
	aig_reset();
	return T;
}
DEF(p_aig_input)
{
	if (!G.f0)
		aig_reset();
	return lit_obj(node_new(0, 0) << 1);
}
DEF(p_aig_and) { return lit_obj(aig_and(lit_arg(A0, form), lit_arg(A1, form))); }
DEF(p_aig_or) { return lit_obj(aig_or(lit_arg(A0, form), lit_arg(A1, form))); }
DEF(p_aig_xor) { return lit_obj(aig_xor(lit_arg(A0, form), lit_arg(A1, form))); }
DEF(p_aig_mux) { return lit_obj(aig_mux(lit_arg(A0, form), lit_arg(A1, form), lit_arg(A2, form))); }
DEF(p_aig_sat)
{
	lit g = lit_arg(A0, form);
	long budget = 0;
	int r;
	if (INTP(A1) && iv_fits_i64(A1->u.i))
		budget = (long)iv_to_i64(A1->u.i);
	r = aig_sat(g, budget);
	return intern(r == 1 ? ":SAT" : r == 0 ? ":UNSAT" : ":UNKNOWN");
}
DEF(p_aig_value)
{
	lit l = lit_arg(A0, form);
	if (!G.val)
		return mk_int64(0);
	if (VAR(l) >= (uint32_t)G.nval) {
		/* nodes made after the model: evaluated now, new inputs 0 */
		int i;
		G.val = xrealloc(G.val, (size_t)G.n);
		for (i = G.nval; i < G.n; i++)
			G.val[i] = (G.f0[i] == 0 && G.f1[i] == 0)
				? 0
				: (signed char)((G.val[VAR(G.f0[i])] ^ (int)NEG(G.f0[i])) &
						(G.val[VAR(G.f1[i])] ^ (int)NEG(G.f1[i])));
		G.nval = G.n;
	}
	return mk_int64((G.val[VAR(l)] ^ (int)NEG(l)) & 1);
}
/* (%aig-node n) -> (a b): node N's operands (an input's are 0 and 0), nil past the graph; tests compare graphs
 * node by node with it (tests/isel/blastnative.lisp) */
DEF(p_aig_node)
{
	int64_t n;
	if (!INTP(A0) || !iv_fits_i64(A0->u.i))
		ctil_error(form, "%s is not a node number", print_to_string(A0, 1));
	n = iv_to_i64(A0->u.i);
	if (n < 0 || !G.f0 || n >= G.n)
		return NIL;
	return list2(lit_obj(G.f0[n]), lit_obj(G.f1[n]));
}
DEF(p_aig_stats)
{
	return list3(mk_int64(G.n), mk_int64(last_conflicts), mk_int64(last_decisions));
}

/* (%aig-udivrem a-vec b-vec) -> (q-vec . rem-vec), unsigned LSB-first vectors.
 * Restoring division bit-blaster (port of ucas/src/sat.c:w_udivrem). */
static void aig_read_vec(L seq, lit **out, int *len, L form)
{
	int n, i;
	lit *v;
	if (seq->kind == K_VEC) {
		n = (int)seq->u.vec.n;
		v = xmalloc((size_t)(n ? n : 1) * sizeof *v);
		for (i = 0; i < n; i++)
			v[i] = lit_arg(seq->u.vec.p[i], form);
	} else {
		L cur = seq;
		n = list_length(seq);
		if (n < 0)
			ctil_error(form, "%%aig-udivrem: operand must be vector or list");
		v = xmalloc((size_t)(n ? n : 1) * sizeof *v);
		for (i = 0; i < n; i++, cur = CDR(cur))
			v[i] = lit_arg(CAR(cur), form);
	}
	*out = v;
	*len = n;
}

DEF(p_aig_udivrem)
{
	lit *raw_a, *raw_b, *av, *bv, *r, *bb, *d, *qq;
	int wa, wb, w, i, j;
	lit bz;
	L vq, vr;

	if (!G.f0)
		aig_reset();
	aig_read_vec(A0, &raw_a, &wa, form);
	aig_read_vec(A1, &raw_b, &wb, form);
	w = wa > wb ? wa : wb;
	if (w < 1)
		w = 1;

	av = xcalloc((size_t)w, sizeof *av);
	bv = xcalloc((size_t)w, sizeof *bv);
	r = xcalloc((size_t)(w + 1), sizeof *r);
	bb = xcalloc((size_t)(w + 1), sizeof *bb);
	d = xcalloc((size_t)(w + 1), sizeof *d);
	qq = xcalloc((size_t)w, sizeof *qq);

	for (i = 0; i < wa; i++)
		av[i] = raw_a[i];
	for (i = 0; i < wb; i++) {
		bv[i] = raw_b[i];
		bb[i] = raw_b[i];
	}
	/* restoring division, one quotient bit per step, in w+1 bits */
	for (i = w - 1; i >= 0; i--) {
		lit lt = L_FALSE, ge, c = L_TRUE;
		for (j = w; j > 0; j--)
			r[j] = r[j - 1];
		r[0] = av[i];
		for (j = 0; j <= w; j++) {
			lit eq = L_NOT(aig_xor(r[j], bb[j]));
			lit here = aig_and(L_NOT(r[j]), bb[j]);
			lt = aig_or(here, aig_and(eq, lt));
		}
		ge = L_NOT(lt);
		for (j = 0; j <= w; j++) {
			lit nb = L_NOT(bb[j]);
			lit x = aig_xor(r[j], nb);
			lit p = aig_and(r[j], nb);
			lit q = aig_and(x, c);
			d[j] = aig_xor(x, c);
			c = aig_or(p, q);
		}
		for (j = 0; j <= w; j++)
			r[j] = aig_mux(ge, d[j], r[j]);
		qq[i] = ge;
	}
	/* x / 0 and x % 0 are 0 here, matching ucas */
	bz = L_TRUE;
	for (i = 0; i < w; i++)
		bz = aig_and(bz, L_NOT(bv[i]));
	vq = mk_vec((size_t)w, NIL);
	vr = mk_vec((size_t)w, NIL);
	for (i = 0; i < w; i++) {
		vq->u.vec.p[i] = lit_obj(aig_mux(bz, L_FALSE, qq[i]));
		vr->u.vec.p[i] = lit_obj(aig_mux(bz, L_FALSE, r[i]));
	}

	free(raw_a);
	free(raw_b);
	free(av);
	free(bv);
	free(r);
	free(bb);
	free(d);
	free(qq);
	return cons(vq, vr);
}

DEF(p_get_internal_real_time)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return mk_int64((int64_t)ts.tv_sec * 1000000 + ts.tv_nsec / 1000);
}

void sat_init(void)
{
	defprim("GET-INTERNAL-REAL-TIME", p_get_internal_real_time, 0, 0);
	defprim("%AIG-RESET", p_aig_reset, 0, 0);
	defprim("%AIG-INPUT", p_aig_input, 0, 0);
	defprim("%AIG-AND", p_aig_and, 2, 2);
	defprim("%AIG-OR", p_aig_or, 2, 2);
	defprim("%AIG-XOR", p_aig_xor, 2, 2);
	defprim("%AIG-MUX", p_aig_mux, 3, 3);
	defprim("%AIG-SAT", p_aig_sat, 2, 2);
	defprim("%AIG-VALUE", p_aig_value, 1, 1);
	defprim("%AIG-STATS", p_aig_stats, 0, 0);
	defprim("%AIG-NODE", p_aig_node, 1, 1);
	defprim("%AIG-UDIVREM", p_aig_udivrem, 2, 2);
}
