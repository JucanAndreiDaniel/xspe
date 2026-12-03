/* blast.c - C versions of src/isel/prove.lisp's bit vectors and AIG gates, which the evaluator runs instead of
 * their Lisp definitions (builtin.c's natives; prove.lisp names them with %NATIVE-EVAL).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * A bit vector is a simple-vector of literals, least significant first, sign-extended past its end. Each function
 * here asks sat.c's graph for the same gates, with the same operands, in the same order as its Lisp definition,
 * so the graph, its node numbers and every literal it returns are the same, and so are the clauses and the
 * solver's answers. The circuits are the ones ucas's src/sat.c builds (a ripple-carry adder, a shift-and-add
 * multiplier, a barrel shifter of muxes), kept in the shape prove.lisp gives them: vectors of any width, the
 * width a caller needs (NEED: nil for the exact value). A call of another shape, or an element that is not a
 * literal of the graph, runs the Lisp definition, which signals or computes as before. */
#include "lisp.h"

#include <stdlib.h>
#include <string.h>

typedef uint32_t lit;

/* a vector in C: its literals and its length (>= 1) */
struct bv {
	lit *b;
	size_t n;
};

static void *xalloc(size_t n)
{
	void *p = malloc(n ? n : 1);
	if (!p) {
		fprintf(stderr, "ctil: out of memory (blast)\n");
		exit(1);
	}
	return p;
}

static struct bv bv_new(size_t n)
{
	struct bv v;
	v.n = n;
	v.b = xalloc(n * sizeof *v.b);
	memset(v.b, 0, n * sizeof *v.b);
	return v;
}

static lit bit(const struct bv *v, size_t i) { return v->b[i < v->n ? i : v->n - 1]; }

/* BV-WIDTH: NEED's width of a value of LEN bits */
static size_t width(size_t len, int has, int64_t need)
{
	if (!has)
		return len;
	if (need < (int64_t)len)
		return need < 1 ? 1 : (size_t)need;
	return len;
}

/* ---- arguments ---- */

static int nargs(L args, L *a, int n)
{
	int i;
	for (i = 0; i < n; i++, args = CDR(args)) {
		if (!CONSP(args))
			return 0;
		a[i] = CAR(args);
	}
	return args == NIL;
}

static int int_of(L x, int64_t *v)
{
	if (!INTP(x) || !iv_fits_i64(x->u.i))
		return 0;
	*v = iv_to_i64(x->u.i);
	return 1;
}

/* NEED: nil, or a whole number */
static int need_of(L x, int *has, int64_t *need)
{
	*has = x != NIL;
	*need = 0;
	return x == NIL || int_of(x, need);
}

static int lit_of(L x, lit *l)
{
	int64_t v;
	if (!int_of(x, &v) || !sat_lit_ok(v))
		return 0;
	*l = (lit)v;
	return 1;
}

static int vec_of(L x) { return x->kind == K_VEC && x->u.vec.n >= 1; }

/* V's literals: 0 when V is not a vector of literals of the graph */
static int lits_of(L v, struct bv *out)
{
	size_t i;
	out->b = NULL;
	if (!vec_of(v))
		return 0;
	*out = bv_new(v->u.vec.n);
	for (i = 0; i < out->n; i++)
		if (!lit_of(v->u.vec.p[i], &out->b[i])) {
			free(out->b);
			out->b = NULL;
			return 0;
		}
	return 1;
}

/* the simple-vector of V's literals; V is freed */
static L vec_from(struct bv v)
{
	L o = mk_vec(v.n, mk_int64(0));
	size_t i;
	for (i = 0; i < v.n; i++)
		o->u.vec.p[i] = mk_int64((int64_t)v.b[i]);
	free(v.b);
	return o;
}

/* ---- the circuits, gate for gate as prove.lisp's definitions ---- */

static struct bv c_const(iv k)
{
	struct bv v = bv_new((size_t)iv_length(k) + 1);
	size_t i;
	for (i = 0; i < v.n; i++)
		v.b[i] = (lit)iv_bit(k, (int)i);
	return v;
}

static struct bv c_not(const struct bv *a)
{
	struct bv v = bv_new(a->n);
	size_t i;
	for (i = 0; i < a->n; i++)
		v.b[i] = a->b[i] ^ 1u;
	return v;
}

static struct bv c_add(const struct bv *a, const struct bv *b, lit c, int has, int64_t need)
{
	struct bv v = bv_new(width((a->n > b->n ? a->n : b->n) + 1, has, need));
	size_t i;
	for (i = 0; i < v.n; i++) {
		lit x = bit(a, i), y = bit(b, i), xy = sat_xor(x, y), p, q;
		v.b[i] = sat_xor(xy, c);
		p = sat_and(x, y);
		q = sat_and(xy, c);
		c = sat_or(p, q);
	}
	return v;
}

static struct bv c_sub(const struct bv *a, const struct bv *b, int has, int64_t need)
{
	struct bv nb = c_not(b), v = c_add(a, &nb, 1, has, need);
	free(nb.b);
	return v;
}

static struct bv c_mul(const struct bv *a, const struct bv *b, int has, int64_t need)
{
	size_t n = width(a->n + b->n, has, need), i, j;
	struct bv acc = bv_new(n), pp = bv_new(n);
	for (j = 0; j < n; j++) {
		lit bj = bit(b, j);
		struct bv sum;
		if (bj == 0)
			continue;
		for (i = 0; i < n; i++)
			pp.b[i] = i < j ? 0 : sat_and(bj, bit(a, i - j));
		sum = c_add(&acc, &pp, 0, 1, (int64_t)n);
		free(acc.b);
		acc = sum;
	}
	free(pp.b);
	return acc;
}

static struct bv c_mux(lit s, const struct bv *a, const struct bv *b, int has, int64_t need)
{
	struct bv v = bv_new(width(a->n > b->n ? a->n : b->n, has, need));
	size_t i;
	for (i = 0; i < v.n; i++)
		v.b[i] = sat_mux(s, bit(a, i), bit(b, i));
	return v;
}

/* ---- the natives ---- */

#define NATIVE(name) L name(L fn, L args, L form)

static L aig_gate(L fn, L args, int op)
{
	L a[3];
	lit l[3];
	int i, n = op == 3 ? 3 : 2;
	if (!nargs(args, a, n))
		return apply_lisp(fn, args);
	for (i = 0; i < n; i++)
		if (!lit_of(a[i], &l[i]))
			return apply_lisp(fn, args);
	return mk_int64(op == 0   ? sat_and(l[0], l[1])
			: op == 1 ? sat_or(l[0], l[1])
			: op == 2 ? sat_xor(l[0], l[1])
				  : sat_mux(l[0], l[1], l[2]));
}

NATIVE(blast_native_aig_and)
{
	(void)form;
	return aig_gate(fn, args, 0);
}
NATIVE(blast_native_aig_or)
{
	(void)form;
	return aig_gate(fn, args, 1);
}
NATIVE(blast_native_aig_xor)
{
	(void)form;
	return aig_gate(fn, args, 2);
}
NATIVE(blast_native_aig_mux)
{
	(void)form;
	return aig_gate(fn, args, 3);
}

/* (bv-bit v i) */
NATIVE(blast_native_bit)
{
	L a[2];
	int64_t i;
	(void)form;
	if (!nargs(args, a, 2) || !vec_of(a[0]) || !int_of(a[1], &i) || i < 0)
		return apply_lisp(fn, args);
	return a[0]->u.vec.p[(uint64_t)i < a[0]->u.vec.n ? (size_t)i : a[0]->u.vec.n - 1];
}

/* (bv-const k) */
NATIVE(blast_native_const)
{
	L a[1];
	(void)form;
	if (!nargs(args, a, 1) || !INTP(a[0]))
		return apply_lisp(fn, args);
	return vec_from(c_const(a[0]->u.i));
}

/* (bv-trim v): V itself when no top bit repeats the one below it */
NATIVE(blast_native_trim)
{
	L a[1], v, o;
	size_t n, i;
	(void)form;
	if (!nargs(args, a, 1) || !vec_of(a[0]))
		return apply_lisp(fn, args);
	v = a[0];
	n = v->u.vec.n;
	while (n > 1 && eql(v->u.vec.p[n - 1], v->u.vec.p[n - 2]))
		n--;
	if (n == v->u.vec.n)
		return v;
	o = mk_vec(n, mk_int64(0));
	for (i = 0; i < n; i++)
		o->u.vec.p[i] = v->u.vec.p[i];
	return o;
}

/* (bv-before a b): shorter first, then by literals from bit 0 */
NATIVE(blast_native_before)
{
	L a[2];
	size_t i;
	(void)form;
	if (!nargs(args, a, 2) || a[0]->kind != K_VEC || a[1]->kind != K_VEC)
		return apply_lisp(fn, args);
	if (a[0]->u.vec.n != a[1]->u.vec.n)
		return BOOL(a[0]->u.vec.n < a[1]->u.vec.n);
	for (i = 0; i < a[0]->u.vec.n; i++) {
		L x = a[0]->u.vec.p[i], y = a[1]->u.vec.p[i];
		if (eql(x, y))
			continue;
		if (!INTP(x) || !INTP(y))
			return apply_lisp(fn, args);
		return BOOL(iv_cmp(x->u.i, y->u.i) < 0);
	}
	return NIL;
}

/* (bv-unsigned bits): BITS and a 0 sign bit */
NATIVE(blast_native_unsigned)
{
	L a[1], o;
	size_t i;
	(void)form;
	if (!nargs(args, a, 1) || a[0]->kind != K_VEC)
		return apply_lisp(fn, args);
	o = mk_vec(a[0]->u.vec.n + 1, mk_int64(0));
	for (i = 0; i < a[0]->u.vec.n; i++)
		o->u.vec.p[i] = a[0]->u.vec.p[i];
	return o;
}

/* (bv-input n): N fresh inputs, bit 0 first, and a 0 sign bit */
NATIVE(blast_native_input)
{
	L a[1];
	int64_t n, i;
	struct bv v;
	(void)form;
	if (!nargs(args, a, 1) || !int_of(a[0], &n) || n < 0 || n > 1 << 20)
		return apply_lisp(fn, args);
	v = bv_new((size_t)n + 1);
	for (i = 0; i < n; i++)
		v.b[i] = sat_input();
	return vec_from(v);
}

/* (bv-low v n): the low N bits of V, unsigned */
NATIVE(blast_native_low)
{
	L a[2], o;
	int64_t n, i;
	(void)form;
	if (!nargs(args, a, 2) || !vec_of(a[0]) || !int_of(a[1], &n) || n < 0 || n > 1 << 20)
		return apply_lisp(fn, args);
	o = mk_vec((size_t)n + 1, mk_int64(0));
	for (i = 0; i < n; i++)
		o->u.vec.p[i] = a[0]->u.vec.p[(uint64_t)i < a[0]->u.vec.n ? (size_t)i : a[0]->u.vec.n - 1];
	return o;
}

/* (bv-sext v n): the low N bits of V, two's complement */
NATIVE(blast_native_sext)
{
	L a[2], o;
	int64_t n, i;
	(void)form;
	if (!nargs(args, a, 2) || !vec_of(a[0]) || !int_of(a[1], &n) || n < 1 || n > 1 << 20)
		return apply_lisp(fn, args);
	o = mk_vec((size_t)n, mk_int64(0));
	for (i = 0; i < n; i++)
		o->u.vec.p[i] = a[0]->u.vec.p[(uint64_t)i < a[0]->u.vec.n ? (size_t)i : a[0]->u.vec.n - 1];
	return o;
}

/* (bv-not v) */
NATIVE(blast_native_not)
{
	L a[1];
	struct bv v, r;
	(void)form;
	if (!nargs(args, a, 1) || !lits_of(a[0], &v))
		return apply_lisp(fn, args);
	r = c_not(&v);
	free(v.b);
	return vec_from(r);
}

/* (bv-logic fn a b need), FN one of AIG-AND, AIG-OR and AIG-XOR */
NATIVE(blast_native_logic)
{
	L a[4];
	struct bv x, y, r;
	int has, op = -1;
	int64_t need;
	size_t i;
	static const char *const gates[] = {"AIG-AND", "AIG-OR", "AIG-XOR"};
	static L syms[3]; /* the gates' names, in BV-LOGIC's package */
	(void)form;
	if (!nargs(args, a, 4) || !need_of(a[3], &has, &need))
		return apply_lisp(fn, args);
	for (i = 0; i < 3; i++) {
		if (!syms[i]) {
			int st = 0;
			L p = fn->u.fn.pkg;
			L s = p && p->kind == K_PKG ? pkg_find_symbol(p->u.pk.p, gates[i], strlen(gates[i]), &st) : NULL;
			if (!s || !st)
				return apply_lisp(fn, args);
			syms[i] = s;
		}
		if ((syms[i]->u.s.flags & SF_FBOUND) && syms[i]->u.s.fn == a[0])
			op = (int)i;
	}
	if (op < 0 || !lits_of(a[1], &x))
		return apply_lisp(fn, args);
	if (!lits_of(a[2], &y)) {
		free(x.b);
		return apply_lisp(fn, args);
	}
	r = bv_new(width(x.n > y.n ? x.n : y.n, has, need));
	for (i = 0; i < r.n; i++)
		r.b[i] = op == 0 ? sat_and(bit(&x, i), bit(&y, i)) : op == 1 ? sat_or(bit(&x, i), bit(&y, i))
									   : sat_xor(bit(&x, i), bit(&y, i));
	free(x.b);
	free(y.b);
	return vec_from(r);
}

/* two vectors of literals and NEED from ARGS at A[I], A[I + 1] and A[J] (J < 0: none) */
static int two_lits(L *a, int i, int j, struct bv *x, struct bv *y, int *has, int64_t *need)
{
	*has = 0;
	*need = 0;
	if (j >= 0 && !need_of(a[j], has, need))
		return 0;
	if (!lits_of(a[i], x))
		return 0;
	if (!lits_of(a[i + 1], y)) {
		free(x->b);
		return 0;
	}
	return 1;
}

/* (bv-add a b cin need) */
NATIVE(blast_native_add)
{
	L a[4];
	struct bv x, y, r;
	int has;
	int64_t need;
	lit c;
	(void)form;
	if (!nargs(args, a, 4) || !lit_of(a[2], &c) || !two_lits(a, 0, 3, &x, &y, &has, &need))
		return apply_lisp(fn, args);
	r = c_add(&x, &y, c, has, need);
	free(x.b);
	free(y.b);
	return vec_from(r);
}

/* (bv-neg a need): (bv-add (bv-not a) (bv-const 0) 1 need) */
NATIVE(blast_native_neg)
{
	L a[2];
	struct bv x, nx, z, r;
	int has;
	int64_t need;
	(void)form;
	if (!nargs(args, a, 2) || !need_of(a[1], &has, &need) || !lits_of(a[0], &x))
		return apply_lisp(fn, args);
	nx = c_not(&x);
	z = bv_new(1);
	r = c_add(&nx, &z, 1, has, need);
	free(x.b);
	free(nx.b);
	free(z.b);
	return vec_from(r);
}

/* (bv-sub a b need): (bv-add a (bv-not b) 1 need) */
NATIVE(blast_native_sub)
{
	L a[3];
	struct bv x, y, r;
	int has;
	int64_t need;
	(void)form;
	if (!nargs(args, a, 3) || !two_lits(a, 0, 2, &x, &y, &has, &need))
		return apply_lisp(fn, args);
	r = c_sub(&x, &y, has, need);
	free(x.b);
	free(y.b);
	return vec_from(r);
}

/* (bv-mul a b need) */
NATIVE(blast_native_mul)
{
	L a[3];
	struct bv x, y, r;
	int has;
	int64_t need;
	(void)form;
	if (!nargs(args, a, 3) || !two_lits(a, 0, 2, &x, &y, &has, &need))
		return apply_lisp(fn, args);
	r = c_mul(&x, &y, has, need);
	free(x.b);
	free(y.b);
	return vec_from(r);
}

/* (bv-mux s a b need) */
NATIVE(blast_native_mux)
{
	L a[4];
	struct bv x, y, r;
	int has;
	int64_t need;
	lit s;
	(void)form;
	if (!nargs(args, a, 4) || !lit_of(a[0], &s) || !two_lits(a, 1, 3, &x, &y, &has, &need))
		return apply_lisp(fn, args);
	r = c_mux(s, &x, &y, has, need);
	free(x.b);
	free(y.b);
	return vec_from(r);
}

/* (bv-eq a b): the literal a = b */
NATIVE(blast_native_eq)
{
	L a[2];
	struct bv x, y;
	int has;
	int64_t need;
	lit r = 1;
	size_t i, n;
	(void)form;
	if (!nargs(args, a, 2) || !two_lits(a, 0, -1, &x, &y, &has, &need))
		return apply_lisp(fn, args);
	n = x.n > y.n ? x.n : y.n;
	for (i = 0; i < n; i++)
		r = sat_and(r, 1u ^ sat_xor(bit(&x, i), bit(&y, i)));
	free(x.b);
	free(y.b);
	return mk_int64((int64_t)r);
}

/* (bv-lt a b): the literal a < b, the sign of a - b */
NATIVE(blast_native_lt)
{
	L a[2];
	struct bv x, y, d;
	int has;
	int64_t need;
	lit r;
	(void)form;
	if (!nargs(args, a, 2) || !two_lits(a, 0, -1, &x, &y, &has, &need))
		return apply_lisp(fn, args);
	d = c_sub(&x, &y, 0, 0);
	r = bit(&d, x.n > y.n ? x.n : y.n);
	free(x.b);
	free(y.b);
	free(d.b);
	return mk_int64((int64_t)r);
}

/* (bv-zerop a) */
NATIVE(blast_native_zerop)
{
	L a[1];
	struct bv x;
	lit r = 1;
	size_t i;
	(void)form;
	if (!nargs(args, a, 1) || !lits_of(a[0], &x))
		return apply_lisp(fn, args);
	for (i = 0; i < x.n; i++)
		r = sat_and(r, x.b[i] ^ 1u);
	free(x.b);
	return mk_int64((int64_t)r);
}

/* (bv-shl-const v k need) */
NATIVE(blast_native_shl_const)
{
	L a[3], o, v;
	int has;
	int64_t k, need;
	size_t n, i;
	(void)form;
	if (!nargs(args, a, 3) || !vec_of(a[0]) || !int_of(a[1], &k) || k < 0 || k > 1 << 20 ||
	    !need_of(a[2], &has, &need))
		return apply_lisp(fn, args);
	if (has && k >= need)
		return mk_vec(1, mk_int64(0));
	v = a[0];
	n = width(v->u.vec.n + (size_t)k, has, need);
	o = mk_vec(n, mk_int64(0));
	for (i = (size_t)k; i < n; i++)
		o->u.vec.p[i] = v->u.vec.p[i - (size_t)k < v->u.vec.n ? i - (size_t)k : v->u.vec.n - 1];
	return o;
}

/* (bv-shr-const v k) */
NATIVE(blast_native_shr_const)
{
	L a[2], o, v;
	int64_t k;
	size_t n, i;
	(void)form;
	if (!nargs(args, a, 2) || !vec_of(a[0]) || !int_of(a[1], &k) || k < 0 || k > 1 << 20)
		return apply_lisp(fn, args);
	v = a[0];
	n = v->u.vec.n > (size_t)k + 1 ? v->u.vec.n - (size_t)k : 1;
	o = mk_vec(n, mk_int64(0));
	for (i = 0; i < n; i++)
		o->u.vec.p[i] = v->u.vec.p[i + (size_t)k < v->u.vec.n ? i + (size_t)k : v->u.vec.n - 1];
	return o;
}

/* (bv-shl-var v c need): V shifted left by C, an unsigned vector (sign 0); a count of more than 8 bits in an exact
 * context is the Lisp's to refuse */
NATIVE(blast_native_shl_var)
{
	L a[3];
	struct bv v, c, x, y, r;
	int has;
	int64_t need;
	size_t cbits, w, i, j;
	lit big = 0;
	(void)form;
	if (!nargs(args, a, 3) || !two_lits(a, 0, 2, &v, &c, &has, &need))
		return apply_lisp(fn, args);
	cbits = c.n - 1;
	if ((!has && cbits > 8) || (has && (need < 1 || need > 1 << 20))) {
		free(v.b);
		free(c.b);
		return apply_lisp(fn, args);
	}
	w = has ? (size_t)need : v.n + ((size_t)1 << cbits) - 1;
	x = bv_new(w);
	for (i = 0; i < w; i++)
		x.b[i] = bit(&v, i);
	for (j = 0; j < cbits; j++) {
		if (j < 63 && ((uint64_t)1 << j) < (uint64_t)w) {
			size_t k = (size_t)1 << j;
			lit s = c.b[j];
			y = x;
			x = bv_new(w);
			for (i = 0; i < w; i++)
				x.b[i] = sat_mux(s, i < k ? 0 : y.b[i - k], y.b[i]);
			free(y.b);
		} else
			big = sat_or(big, c.b[j]);
	}
	r = bv_new(w);
	for (i = 0; i < w; i++)
		r.b[i] = sat_and(big ^ 1u, x.b[i]);
	free(x.b);
	free(v.b);
	free(c.b);
	return vec_from(r);
}

/* (bv-shr-var v c): V shifted right, arithmetically, by C, an unsigned vector */
NATIVE(blast_native_shr_var)
{
	L a[2];
	struct bv v, c, x, y, r;
	int has;
	int64_t need;
	size_t cbits, w, i, j;
	lit big = 0, sign;
	(void)form;
	if (!nargs(args, a, 2) || !two_lits(a, 0, -1, &v, &c, &has, &need))
		return apply_lisp(fn, args);
	cbits = c.n - 1;
	w = v.n;
	sign = v.b[w - 1];
	x = bv_new(w);
	memcpy(x.b, v.b, w * sizeof *x.b);
	for (j = 0; j < cbits; j++) {
		if (j < 63 && ((uint64_t)1 << j) < (uint64_t)w) {
			size_t k = (size_t)1 << j;
			lit s = c.b[j];
			y = x;
			x = bv_new(w);
			for (i = 0; i < w; i++)
				x.b[i] = sat_mux(s, bit(&y, i + k), y.b[i]);
			free(y.b);
		} else
			big = sat_or(big, c.b[j]);
	}
	r = bv_new(w);
	for (i = 0; i < w; i++)
		r.b[i] = sat_mux(big, sign, x.b[i]);
	free(x.b);
	free(v.b);
	free(c.b);
	return vec_from(r);
}

/* (bv-integer-length v): a mux chain over the bits unlike the sign */
NATIVE(blast_native_integer_length)
{
	L a[1];
	struct bv v, r, k, m;
	lit sign;
	size_t i;
	(void)form;
	if (!nargs(args, a, 1) || !lits_of(a[0], &v))
		return apply_lisp(fn, args);
	sign = v.b[v.n - 1];
	r = bv_new(1);
	for (i = 0; i + 1 < v.n; i++) {
		lit s = sat_xor(v.b[i], sign);
		k = c_const(iv_from_u64((uint64_t)i + 1));
		m = c_mux(s, &k, &r, 0, 0);
		free(k.b);
		free(r.b);
		r = m;
	}
	free(v.b);
	return vec_from(r);
}

/* (bv-logcount v): the bits unlike the sign, summed by an adder chain */
NATIVE(blast_native_logcount)
{
	L a[1];
	struct bv v, r, u, s;
	lit sign;
	size_t i;
	(void)form;
	if (!nargs(args, a, 1) || !lits_of(a[0], &v))
		return apply_lisp(fn, args);
	sign = v.b[v.n - 1];
	r = bv_new(1);
	u = bv_new(2);
	for (i = 0; i + 1 < v.n; i++) {
		u.b[0] = sat_xor(v.b[i], sign);
		s = c_add(&r, &u, 0, 0, 0);
		free(r.b);
		r = s;
	}
	free(u.b);
	free(v.b);
	return vec_from(r);
}

/* (lits-equal a b): T when A and B hold the same elements */
NATIVE(blast_native_lits_equal)
{
	L a[2];
	size_t i;
	(void)form;
	if (!nargs(args, a, 2) || a[0]->kind != K_VEC || a[1]->kind != K_VEC)
		return apply_lisp(fn, args);
	if (a[0]->u.vec.n != a[1]->u.vec.n)
		return NIL;
	for (i = 0; i < a[0]->u.vec.n; i++)
		if (!eql(a[0]->u.vec.p[i], a[1]->u.vec.p[i]))
			return NIL;
	return T;
}
