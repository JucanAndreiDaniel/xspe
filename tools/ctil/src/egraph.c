/* egraph.c - C versions of the busiest functions of src/isel/egraph.lisp, which the evaluator runs instead of
 * their Lisp definitions (builtin.c's natives; egraph.lisp names them with %NATIVE-EVAL).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * They work on the same Lisp data as those definitions: the EGRAPH structure, its hash tables (through
 * hash_get, hash_put and hash_rem, which GETHASH, (SETF GETHASH) and REMHASH call) and its lists. Each makes
 * the same calls on each table, in the same order, as the definition it stands for, so that every table keeps
 * the same keys in the same slots, and builds every list with the same elements in the same order: what
 * depends on a table's order, as EG-CLASSES does on MAPHASH's, comes out the same. What they leave to Lisp
 * they call there: a node's analyses (EG-ANALYSE-NODE), a leaf's staticness (LEAF-STATIC-P), the unify hook.
 * A call of another shape than the search makes runs the Lisp definition. */
#include "lisp.h"

#include <stdlib.h>
#include <string.h>

/* ---- the structure and the symbols it needs -------------------------------------------- */

enum { G_MEMO, G_PARENT, G_NODES, G_USES, G_OPS, G_KONST, G_STATIC, G_UW, G_DIRTY, G_TERMS, G_NEXT, G_COUNT, G_NSLOTS };
static const char *const slot_names[G_NSLOTS] = {"MEMO", "PARENT", "NODES", "USES",  "OPS",  "KONST",
						 "STATIC", "UW",     "DIRTY", "TERMS", "NEXT", "COUNT"};
static int slot_ix[G_NSLOTS];
static L eg_type;					    /* the structure type SLOT_IX was read from */
static L k_leaf, k_class, k_term, k_none, k_fail;	    /* keywords */
static L s_analyse = ABSENT, s_leaf_static_p = ABSENT, s_never = ABSENT, s_pure = ABSENT,
    s_hook = ABSENT; /* EGRAPH.LISP's package's */

#define SLOT(g, s) (STRUCT_SLOTS(g)[slot_ix[s]])

static L find_in(L fn, const char *name)
{
	int st = 0;
	L p = FN_PKG(fn);
	L s = p != ABSENT && KIND(p) == K_PKG ? pkg_find_symbol(PKG_P(p), name, strlen(name), &st) : ABSENT;
	return s != ABSENT && st ? s : ABSENT;
}

/* the symbols, from the package of the definition FN stands for: 0 when one is missing */
static int eg_symbols(L fn)
{
	if (s_hook != ABSENT)
		return 1;
	k_leaf = intern(":LEAF");
	k_class = intern(":CLASS");
	k_term = intern(":TERM");
	k_none = intern(":NONE");
	k_fail = intern(":FAIL");
	s_analyse = find_in(fn, "EG-ANALYSE-NODE");
	s_leaf_static_p = find_in(fn, "LEAF-STATIC-P");
	s_never = find_in(fn, "*NEVER-STATIC*");
	s_pure = find_in(fn, "*PURE-FNS*");
	s_hook = find_in(fn, "*UNIFY-HOOK*");
	return s_analyse != ABSENT && s_leaf_static_p != ABSENT && s_never != ABSENT && s_pure != ABSENT && s_hook != ABSENT;
}

/* is G an EGRAPH (DEFSTRUCT keeps its slots, in order, under %STRUCT-SLOTS)? */
static int egraph_p(L g)
{
	L t, pl, s;
	int i, n;
	if (KIND(g) != K_STRUCT)
		return 0;
	t = STRUCT_TYPE(g);
	if (t != eg_type) {
		if (!SYMBOLP(t) || strcmp(SYM_NAME(t), "EGRAPH"))
			return 0;
		for (pl = SYM_PLIST(t); CONSP(pl) && CONSP(CDR(pl)); pl = CDR(CDR(pl)))
			if (SYMBOLP(CAR(pl)) && !strcmp(SYM_NAME(CAR(pl)), "%STRUCT-SLOTS"))
				break;
		if (!CONSP(pl) || !CONSP(CDR(pl)))
			return 0;
		for (i = 0; i < G_NSLOTS; i++) {
			slot_ix[i] = -1;
			for (s = CAR(CDR(pl)), n = 0; CONSP(s); s = CDR(s), n++)
				if (CONSP(CAR(s)) && SYMBOLP(CAR(CAR(s))) && !strcmp(SYM_NAME(CAR(CAR(s))), slot_names[i])) {
					slot_ix[i] = n;
					break;
				}
			if (slot_ix[i] < 0 || (size_t)slot_ix[i] >= STRUCT_N(g))
				return 0;
		}
		eg_type = t;
	}
	for (i = G_MEMO; i <= G_UW; i++)
		if (KIND(SLOT(g, i)) != K_HASH)
			return 0;
	return KIND(SLOT(g, G_TERMS)) == K_HASH && INTP(SLOT(g, G_NEXT)) && INTP(SLOT(g, G_COUNT));
}

/* ---- small helpers ---------------------------------------------------------------------- */

static int num_eq(L a, L b) { return INTP(a) && INTP(b) && iv_eq(INT_IV(a), INT_IV(b)); }
static int num_lt(L a, L b) { return INTP(a) && INTP(b) && iv_cmp(INT_IV(a), INT_IV(b)) < 0; }
static L inc(L x) { return mk_int64(iv_to_i64(INT_IV(x)) + 1); }

static L get(L g, int slot, L key)
{
	int found;
	return hash_get(SLOT(g, slot), key, &found);
}

static int memq(L x, L l)
{
	for (; CONSP(l); l = CDR(l))
		if (eql(CAR(l), x))
			return 1;
	return 0;
}

static L assq(L x, L l)
{
	for (; CONSP(l); l = CDR(l))
		if (CONSP(CAR(l)) && eql(CAR(CAR(l)), x))
			return CAR(l);
	return NIL;
}

/* (remove-duplicates L [:test #'equal]): a fresh list of L's elements, each but its last occurrence left out */
static L remove_dups(L l, int by_equal)
{
	L head = NIL, tail = NIL, p, q;
	for (p = l; CONSP(p); p = CDR(p)) {
		int dup = 0;
		for (q = CDR(p); CONSP(q) && !dup; q = CDR(q))
			dup = by_equal ? equal(CAR(p), CAR(q)) : eql(CAR(p), CAR(q));
		if (!dup) {
			L c = cons(CAR(p), NIL);
			if (tail == NIL)
				head = c;
			else
				CDR(tail) = c;
			tail = c;
		}
	}
	return head;
}

/* FN of the arguments, from Lisp */
static L call2(L fn, L a, L b)
{
	L m = estk_top, r = apply_fn(fn, estk_cons(a, estk_cons(b, NIL)));
	estk_release(m);
	return r;
}

static L call3(L fn, L a, L b, L c)
{
	L m = estk_top, r = apply_fn(fn, estk_cons(a, estk_cons(b, estk_cons(c, NIL))));
	estk_release(m);
	return r;
}

static L call4(L fn, L a, L b, L c, L d)
{
	L m = estk_top, r = apply_fn(fn, estk_cons(a, estk_cons(b, estk_cons(c, estk_cons(d, NIL)))));
	estk_release(m);
	return r;
}

/* ---- the graph ---------------------------------------------------------------------------- */

/* EG-FIND: the root of C's class; every class on the way gets it as its parent, the one nearest the root
 * first, as the recursion sets them */
static L eg_find(L g, L c)
{
	L par = SLOT(g, G_PARENT), buf[64], *path = buf, x = c, p;
	size_t n = 0, cap = 64;
	int found;
	for (;;) {
		p = hash_get(par, x, &found);
		if (p == NIL || num_eq(p, x))
			break;
		if (n == cap) {
			L *np = malloc(2 * cap * sizeof *np);
			if (!np)
				ctil_error(ABSENT, "out of memory");
			memcpy(np, path, n * sizeof *np);
			if (path != buf)
				free(path);
			path = np;
			cap *= 2;
		}
		path[n++] = x;
		x = p;
	}
	while (n > 0)
		hash_put(par, path[--n], x);
	if (path != buf)
		free(path);
	return x;
}

static L eg_canon(L g, L node)
{
	L head, tail, a;
	if (CAR(node) == k_leaf)
		return node;
	head = tail = cons(CAR(node), NIL);
	for (a = CDR(node); CONSP(a); a = CDR(a)) {
		L f = eg_find(g, CAR(a)), c = cons(f, NIL);
		CDR(tail) = c;
		tail = c;
	}
	return head;
}

static L eg_classes(L g)
{
	L h = SLOT(g, G_NODES), out = NIL;
	size_t i;
	/* MAPHASH visits the slots upwards and EG-CLASSES pushes each key */
	for (i = 0; i < HASH_CAP(h); i++)
		if (HASH_KEYS(h)[i] != ABSENT && HASH_KEYS(h)[i] != hash_tomb())
			out = cons(HASH_KEYS(h)[i], out);
	return out;
}

static L class_nodes(L g, L c) { return get(g, G_NODES, eg_find(g, c)); }
static L class_const(L g, L c) { return get(g, G_KONST, eg_find(g, c)); }
static L class_static(L g, L c) { return get(g, G_STATIC, eg_find(g, c)); }

static L node_static_p(L g, L node)
{
	L a;
	if (CAR(node) == k_leaf)
		return call2(s_leaf_static_p, g, CDR(node));
	if (memq(CAR(node), SYM_VALUE(s_never)) || memq(CAR(node), SYM_VALUE(s_pure)))
		return NIL;
	for (a = CDR(node); CONSP(a); a = CDR(a))
		if (class_static(g, CAR(a)) == NIL)
			return NIL;
	return T;
}

static L eg_add_node(L g, L node)
{
	L hit, c, a;
	node = eg_canon(g, node);
	hit = get(g, G_MEMO, node);
	if (hit != NIL)
		return eg_find(g, hit);
	c = SLOT(g, G_NEXT);
	SLOT(g, G_NEXT) = inc(c);
	SLOT(g, G_COUNT) = inc(SLOT(g, G_COUNT));
	hash_put(SLOT(g, G_MEMO), node, c);
	hash_put(SLOT(g, G_PARENT), c, c);
	hash_put(SLOT(g, G_NODES), c, cons(node, NIL));
	hash_put(SLOT(g, G_OPS), CAR(node), cons(c, get(g, G_OPS, CAR(node))));
	if (CAR(node) != k_leaf)
		for (a = CDR(node); CONSP(a); a = CDR(a))
			hash_put(SLOT(g, G_USES), CAR(a), cons(cons(node, c), get(g, G_USES, CAR(a))));
	call3(s_analyse, g, c, node);
	return c;
}

static L eg_add(L g, L x)
{
	L head = NIL, tail = NIL, a;
	if (CONSP(x) && CAR(x) == k_class)
		return eg_find(g, car(CDR(x)));
	if (!CONSP(x) || is_keyword(CAR(x)) || CAR(x) == S_QUOTE || !SYMBOLP(CAR(x)))
		return eg_add_node(g, cons(k_leaf, x));
	for (a = CDR(x); CONSP(a); a = CDR(a)) {
		L c = cons(eg_add(g, CAR(a)), NIL);
		if (tail == NIL)
			head = c;
		else
			CDR(tail) = c;
		tail = c;
	}
	return eg_add_node(g, cons(CAR(x), head));
}

static L eg_union(L g, L a, L b)
{
	L ka, kb, wa, wb;
	a = eg_find(g, a);
	b = eg_find(g, b);
	if (num_eq(a, b))
		return NIL;
	if (num_lt(b, a)) {
		L t = a;
		a = b;
		b = t;
	}
	hash_put(SLOT(g, G_PARENT), b, a);
	hash_put(SLOT(g, G_NODES), a, append2(get(g, G_NODES, a), get(g, G_NODES, b)));
	hash_put(SLOT(g, G_USES), a, append2(get(g, G_USES, a), get(g, G_USES, b)));
	hash_rem(SLOT(g, G_NODES), b);
	hash_rem(SLOT(g, G_USES), b);
	SLOT(g, G_DIRTY) = cons(a, SLOT(g, G_DIRTY));
	ka = get(g, G_KONST, a);
	kb = get(g, G_KONST, b);
	if (kb != NIL && ka == NIL)
		hash_put(SLOT(g, G_KONST), a, kb);
	if (get(g, G_STATIC, b) != NIL)
		hash_put(SLOT(g, G_STATIC), a, T);
	wa = get(g, G_UW, a);
	wb = get(g, G_UW, b);
	if (wb != NIL && (wa == NIL || num_lt(wb, wa)))
		hash_put(SLOT(g, G_UW), a, wb);
	return T;
}

static L eg_best_terms(L g)
{
	L best = mk_hash(1), classes = eg_classes(g), cl, nl;
	int changed = 1;
	while (changed) {
		changed = 0;
		for (cl = classes; CONSP(cl); cl = CDR(cl)) {
			L c = CAR(cl), st = class_static(g, c);
			for (nl = get(g, G_NODES, c); CONSP(nl); nl = CDR(nl)) {
				L n = CAR(nl), s = NIL, old;
				int found;
				if (st != NIL && node_static_p(g, n) == NIL)
					continue;
				if (CAR(n) == k_leaf)
					s = cons(mk_int64(1), CDR(n));
				else {
					L kids = NIL, kt = NIL, a, k, terms = NIL, tt = NIL;
					int64_t size = 0;
					int all = 1;
					for (a = CDR(n); CONSP(a); a = CDR(a)) {
						L cell = cons(hash_get(best, eg_find(g, CAR(a)), &found), NIL);
						if (kt == NIL)
							kids = cell;
						else
							CDR(kt) = cell;
						kt = cell;
					}
					for (k = kids; CONSP(k) && all; k = CDR(k))
						all = CAR(k) != NIL;
					if (all) {
						for (k = kids; CONSP(k); k = CDR(k)) {
							L cell = cons(CDR(CAR(k)), NIL);
							size += iv_to_i64(INT_IV(CAR(CAR(k))));
							if (tt == NIL)
								terms = cell;
							else
								CDR(tt) = cell;
							tt = cell;
						}
						s = cons(mk_int64(size + 1), cons(CAR(n), terms));
					}
				}
				if (s == NIL)
					continue;
				old = hash_get(best, c, &found);
				if (old == NIL || num_lt(CAR(s), CAR(old))) {
					hash_put(best, c, s);
					changed = 1;
				}
			}
		}
	}
	SLOT(g, G_TERMS) = best;
	return best;
}

static L eg_rebuild(L g)
{
	L cl;
	while (SLOT(g, G_DIRTY) != NIL) {
		L found_list = NIL, ft = NIL, d, todo;
		for (d = SLOT(g, G_DIRTY); CONSP(d); d = CDR(d)) {
			L cell = cons(eg_find(g, CAR(d)), NIL);
			if (ft == NIL)
				found_list = cell;
			else
				CDR(ft) = cell;
			ft = cell;
		}
		todo = remove_dups(found_list, 0);
		SLOT(g, G_DIRTY) = NIL;
		for (; CONSP(todo); todo = CDR(todo)) {
			L c = eg_find(g, CAR(todo)), seen = NIL, u;
			for (u = get(g, G_USES, c); CONSP(u); u = CDR(u)) {
				L n = CAR(CAR(u)), cn = eg_canon(g, n), pc = eg_find(g, CDR(CAR(u))), other, s;
				int dup = 0;
				hash_rem(SLOT(g, G_MEMO), n);
				other = get(g, G_MEMO, cn);
				if (other != NIL && !num_eq(eg_find(g, other), pc))
					eg_union(g, other, pc);
				hash_put(SLOT(g, G_MEMO), cn, eg_find(g, pc));
				for (s = seen; CONSP(s) && !dup; s = CDR(s))
					dup = equal(CAR(CAR(s)), cn);
				if (!dup)
					seen = cons(cons(cn, eg_find(g, pc)), seen);
			}
			hash_put(SLOT(g, G_USES), eg_find(g, c), seen);
		}
	}
	/* canonical, distinct node lists; analyses again on the merged classes */
	for (cl = eg_classes(g); CONSP(cl); cl = CDR(cl)) {
		L c = CAR(cl), canon = NIL, ct = NIL, n, ns;
		for (n = get(g, G_NODES, c); CONSP(n); n = CDR(n)) {
			L cell = cons(eg_canon(g, CAR(n)), NIL);
			if (ct == NIL)
				canon = cell;
			else
				CDR(ct) = cell;
			ct = cell;
		}
		ns = remove_dups(canon, 1);
		hash_put(SLOT(g, G_NODES), c, ns);
		for (; CONSP(ns); ns = CDR(ns))
			call3(s_analyse, g, c, CAR(ns));
	}
	eg_best_terms(g);
	return g;
}

static L eg_term(L g, L c)
{
	L hit = get(g, G_TERMS, eg_find(g, c)), n, head = NIL, tail = NIL, a;
	if (hit != NIL)
		return CDR(hit);
	n = car(class_nodes(g, c));
	if (car(n) == k_leaf)
		return cdr(n);
	for (a = cdr(n); CONSP(a); a = CDR(a)) {
		L cell = cons(eg_term(g, CAR(a)), NIL);
		if (tail == NIL)
			head = cell;
		else
			CDR(tail) = cell;
		tail = cell;
	}
	return cons(car(n), head);
}

static L eg_op_classes(L g, L op)
{
	L found_list = NIL, ft = NIL, c;
	for (c = get(g, G_OPS, op); CONSP(c); c = CDR(c)) {
		L cell = cons(eg_find(g, CAR(c)), NIL);
		if (ft == NIL)
			found_list = cell;
		else
			CDR(ft) = cell;
		ft = cell;
	}
	return remove_dups(found_list, 0);
}

/* ---- matching ----------------------------------------------------------------------------- */

/* EMATCH, and TMATCH (TM) with its unify hook: the binding lists under which PAT matches class C */
static L ematch(L g, L pat, L c, L vars, L b, int tm)
{
	L out = NIL, nl;
	if (memq(pat, vars)) {
		L x = assq(pat, b);
		if (x == NIL)
			return cons(cons(cons(pat, eg_find(g, c)), b), NIL);
		if (INTP(CDR(x))) {
			L fx = eg_find(g, CDR(x));
			if (num_eq(fx, eg_find(g, c)))
				return cons(b, NIL);
		}
		return NIL;
	}
	if (INTP(pat))
		return eql(class_const(g, c), pat) ? cons(b, NIL) : NIL;
	if (!CONSP(pat) || is_keyword(CAR(pat))) {
		L leaf = cons(k_leaf, pat);
		for (nl = class_nodes(g, c); CONSP(nl); nl = CDR(nl))
			if (equal(leaf, CAR(nl)))
				return cons(b, NIL);
		return NIL;
	}
	for (nl = class_nodes(g, c); CONSP(nl); nl = CDR(nl)) {
		L n = CAR(nl), bs, p, a;
		if (CAR(n) != CAR(pat) || list_length(n) != list_length(pat))
			continue;
		bs = cons(b, NIL);
		for (p = CDR(pat), a = CDR(n); CONSP(p) && CONSP(a) && bs != NIL; p = CDR(p), a = CDR(a)) {
			L next = NIL, nt = NIL, bb;
			for (bb = bs; CONSP(bb); bb = CDR(bb)) {
				L r;
				for (r = ematch(g, CAR(p), CAR(a), vars, CAR(bb), tm); CONSP(r); r = CDR(r)) {
					L cell = cons(CAR(r), NIL);
					if (nt == NIL)
						next = cell;
					else
						CDR(nt) = cell;
					nt = cell;
				}
			}
			bs = next;
		}
		out = append2(bs, out);
	}
	if (tm && out == NIL && SYM_VALUE(s_hook) != NIL && class_static(g, c) != NIL) {
		L tb = NIL, tt = NIL, x, h;
		for (x = b; CONSP(x); x = CDR(x)) {
			L v = INTP(CDR(CAR(x))) ? eg_term(g, CDR(CAR(x))) : car(cdr(CDR(CAR(x))));
			L cell = cons(cons(CAR(CAR(x)), v), NIL);
			if (tt == NIL)
				tb = cell;
			else
				CDR(tt) = cell;
			tt = cell;
		}
		h = call4(SYM_VALUE(s_hook), pat, eg_term(g, c), vars, tb);
		if (!eql(h, k_none) && !eql(h, k_fail)) {
			for (x = h; CONSP(x); x = CDR(x))
				if (assq(car(CAR(x)), b) == NIL)
					break;
			if (CONSP(x) && CAR(x) != NIL)
				out = cons(cons(cons(car(CAR(x)), cons(k_term, cons(cdr(CAR(x)), NIL))), b), out);
		}
	}
	return out;
}

/* ---- the natives ---------------------------------------------------------------------------- */

/* the arguments as an array of N, G an egraph: 0 when they are not (the Lisp definition runs) */
static int eg_args(L fn, L args, L *v, int n)
{
	int i;
	for (i = 0; i < n; i++, args = CDR(args)) {
		if (!CONSP(args))
			return 0;
		v[i] = CAR(args);
	}
	return args == NIL && eg_symbols(fn) && egraph_p(v[0]);
}

#define NATIVE(name, n, body)                                                                                       \
	L name(L fn, L args, L form)                                                                                \
	{                                                                                                           \
		L v[n];                                                                                             \
		(void)form;                                                                                         \
		if (!eg_args(fn, args, v, n))                                                                       \
			return apply_lisp(fn, args);                                                                \
		body;                                                                                               \
	}

/* the classes and nodes as the search keeps them: integers, and lists that start with an operation */
static int class_p(L c) { return INTP(c); }
static int node_p(L n) { return CONSP(n) && list_length(n) >= 1; }

NATIVE(eg_native_find, 2, if (!class_p(v[1])) return apply_lisp(fn, args); return eg_find(v[0], v[1]))
NATIVE(eg_native_canon, 2, if (!node_p(v[1])) return apply_lisp(fn, args); return eg_canon(v[0], v[1]))
NATIVE(eg_native_classes, 1, return eg_classes(v[0]))
NATIVE(eg_native_node_static_p, 2, if (!node_p(v[1])) return apply_lisp(fn, args); mv_set = 0;
       return node_static_p(v[0], v[1]))
NATIVE(eg_native_add_node, 2, if (!node_p(v[1])) return apply_lisp(fn, args); return eg_add_node(v[0], v[1]))
NATIVE(eg_native_add, 2, return eg_add(v[0], v[1]))
NATIVE(eg_native_union, 3, if (!class_p(v[1]) || !class_p(v[2])) return apply_lisp(fn, args);
       return eg_union(v[0], v[1], v[2]))
NATIVE(eg_native_rebuild, 1, return eg_rebuild(v[0]))
NATIVE(eg_native_best_terms, 1, return eg_best_terms(v[0]))
NATIVE(eg_native_term, 2, if (!class_p(v[1])) return apply_lisp(fn, args); return eg_term(v[0], v[1]))
NATIVE(eg_native_op_classes, 2, return eg_op_classes(v[0], v[1]))
NATIVE(eg_native_ematch, 5, if (!class_p(v[2])) return apply_lisp(fn, args); return ematch(v[0], v[1], v[2], v[3], v[4], 0))
NATIVE(eg_native_tmatch, 5, if (!class_p(v[2])) return apply_lisp(fn, args); return ematch(v[0], v[1], v[2], v[3], v[4], 1))

/* the accessors return GETHASH's two values, as their definitions do */
static L gethash2(L g, int slot, L c)
{
	int found;
	L v = hash_get(SLOT(g, slot), eg_find(g, c), &found);
	return call_values(list2(v, BOOL(found)));
}
NATIVE(eg_native_class_nodes, 2, if (!class_p(v[1])) return apply_lisp(fn, args); return gethash2(v[0], G_NODES, v[1]))
NATIVE(eg_native_const, 2, if (!class_p(v[1])) return apply_lisp(fn, args); return gethash2(v[0], G_KONST, v[1]))
NATIVE(eg_native_static_p, 2, if (!class_p(v[1])) return apply_lisp(fn, args); return gethash2(v[0], G_STATIC, v[1]))
NATIVE(eg_native_uwidth, 2, if (!class_p(v[1])) return apply_lisp(fn, args); return gethash2(v[0], G_UW, v[1]))
