/* synth.c - a C version of src/isel/synth.lisp's SYNTH-ENUMERATE, which the evaluator runs instead of its Lisp
 * definition (builtin.c's natives; synth.lisp names it with %NATIVE-EVAL).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * It enumerates the same candidates in the same order, prunes them by the same bound at the same points, and
 * returns the same plans in the same order: level 1, every tile over the starting values and immediates; level 2,
 * one more tile over at least one level-1 value, tested on the first sample before the others. The tiles'
 * functions, their costs, the leaves' costs and which immediates fit are asked of Lisp, as the definition asks
 * them; they are functions of their arguments, so each is asked once here. A call of another shape than the
 * search makes runs the Lisp definition. */
#include "lisp.h"

#include <stdlib.h>
#include <string.h>

static L s_mem = ABSENT, s_tile_cost = ABSENT, s_leaf_cost = ABSENT, s_leaf_p = ABSENT, s_tile_fn = ABSENT,
    s_addr = ABSENT, s_val = ABSENT;
static L k_op, k_params, k_okinds, k_i64, k_imm, k_sext, k_leaf;

static L pkg_sym_of(L fn, const char *name)
{
	int st = 0;
	L p = FN_PKG(fn);
	L s = p != ABSENT && KIND(p) == K_PKG ? pkg_find_symbol(PKG_P(p), name, strlen(name), &st) : ABSENT;
	return s != ABSENT && st ? s : ABSENT;
}

static int symbols(L fn)
{
	if (s_val != ABSENT)
		return 1;
	k_op = intern(":OP");
	k_params = intern(":PARAMS");
	k_okinds = intern(":OKINDS");
	k_i64 = intern(":I64");
	k_imm = intern(":IMM");
	k_sext = intern(":SEXT");
	k_leaf = intern(":LEAF");
	s_mem = pkg_sym_of(fn, "*SYNTH-MEM*");
	s_tile_cost = pkg_sym_of(fn, "*TILE-COST*");
	s_leaf_cost = pkg_sym_of(fn, "*LEAF-COST*");
	s_leaf_p = pkg_sym_of(fn, "*LEAF-P*");
	s_tile_fn = pkg_sym_of(fn, "SYNTH-TILE-FN");
	s_addr = pkg_sym_of(fn, "ADDR");
	s_val = pkg_sym_of(fn, "VAL");
	return s_mem != ABSENT && s_tile_cost != ABSENT && s_leaf_cost != ABSENT && s_leaf_p != ABSENT && s_tile_fn != ABSENT && s_addr != ABSENT && s_val != ABSENT;
}

/* the index of slot NAME in structure type T (DEFSTRUCT keeps the slots, in order, under %STRUCT-SLOTS), or -1 */
static int slot_of(L t, const char *name)
{
	L pl, s;
	int n;
	if (!SYMBOLP(t))
		return -1;
	for (pl = SYM_PLIST(t); CONSP(pl) && CONSP(CDR(pl)); pl = CDR(CDR(pl)))
		if (SYMBOLP(CAR(pl)) && !strcmp(SYM_NAME(CAR(pl)), "%STRUCT-SLOTS"))
			break;
	if (!CONSP(pl) || !CONSP(CDR(pl)))
		return -1;
	for (s = CAR(CDR(pl)), n = 0; CONSP(s); s = CDR(s), n++)
		if (CONSP(CAR(s)) && SYMBOLP(CAR(CAR(s))) && !strcmp(SYM_NAME(CAR(CAR(s))), name))
			return n;
	return -1;
}

static int v_cost, v_plan, v_sig, v_addr, v_n, s_memslot;

static int slot_count(L t)
{
	L pl;
	for (pl = SYM_PLIST(t); CONSP(pl) && CONSP(CDR(pl)); pl = CDR(CDR(pl)))
		if (SYMBOLP(CAR(pl)) && !strcmp(SYM_NAME(CAR(pl)), "%STRUCT-SLOTS"))
			return list_length(CAR(CDR(pl)));
	return -1;
}

static int layouts(L sample_type)
{
	static L done_sample;
	if (v_n == 0) {
		v_cost = slot_of(s_val, "COST");
		v_plan = slot_of(s_val, "PLAN");
		v_sig = slot_of(s_val, "SIG");
		v_addr = slot_of(s_val, "ADDR");
		if (v_cost < 0 || v_plan < 0 || v_sig < 0 || v_addr < 0)
			return 0;
		v_n = slot_count(s_val);
		if (v_n < 4)
			return v_n = 0, 0;
	}
	if (sample_type != done_sample) {
		s_memslot = slot_of(sample_type, "MEM");
		if (s_memslot < 0)
			return 0;
		done_sample = sample_type;
	}
	return 1;
}

/* objects only the C arrays below hold (operand values, plans, the values level 1 makes): the collector reaches
 * them through this root while the search runs */
static L keep;
static int keep_rooted;

static L kept(L x)
{
	keep = cons(x, keep);
	return x;
}

/* ---- numbers ---------------------------------------------------------------------- */

/* (ldb (byte W 0) X), or LDB's own error when X is no integer */
static L ldb_low(L x, int w)
{
	int ovf = 0;
	if (!INTP(x))
		return apply_fn(intern("LDB"), list2(cons(mk_int64(w), mk_int64(0)), x));
	return mk_int(iv_and(INT_IV(x), iv_sub(iv_shl(iv_from_i64(1), w, &ovf), iv_from_i64(1), &ovf)));
}

static int ldb_eq(L x, int w, L y)
{
	L v = ldb_low(x, w);
	return INTP(y) && iv_eq(INT_IV(v), INT_IV(y));
}

/* OPERAND-NUMBER: V as a host operand of KIND holds it */
static L operand_number(L kind, L v)
{
	if (kind == k_i64)
		return ldb_low(v, 64);
	if (CONSP(kind) && CAR(kind) == k_imm && CONSP(CDR(kind)) && INTP(CAR(CDR(kind)))) {
		int w = (int)iv_to_i64(INT_IV(CAR(CDR(kind)))), ovf = 0;
		L u = ldb_low(v, w);
		if (car(cdr(CDR(kind))) == k_sext && iv_bit(INT_IV(u), w - 1))
			return mk_int(iv_sub(INT_IV(u), iv_shl(iv_from_i64(1), w, &ovf), &ovf));
		return u;
	}
	return v;
}

static int64_t int_of(L x, int *ok)
{
	if (!INTP(x) || !iv_fits_i64(INT_IV(x))) {
		*ok = 0;
		return 0;
	}
	return iv_to_i64(INT_IV(x));
}

static L plist_get(L pl, L key)
{
	for (; CONSP(pl) && CONSP(CDR(pl)); pl = CDR(CDR(pl)))
		if (CAR(pl) == key)
			return CAR(CDR(pl));
	return NIL;
}

/* ---- the search's data --------------------------------------------------------------- */

typedef struct {
	int64_t cost;
	L plan, sig, n1;
	L *nums; /* per sample, as an operand of its kind */
	int loaded;
} choice;

typedef struct {
	L tile, op, params, kinds, fn;
	int64_t tc;
	int np;
} tileinfo;

typedef struct {
	int ns;		/* samples */
	L *mems, *target;
	int width;
	int64_t best;
	L found;
	L seen;
} search;

static void *xmalloc(size_t n)
{
	void *p = calloc(1, n ? n : 1);
	if (!p)
		ctil_error(ABSENT, "out of memory");
	return p;
}

/* FN on the operands' values at sample S, with *SYNTH-MEM* that sample's memory */
static L call_tile(search *st, L fn, choice **args, int na, int s)
{
	L m = estk_top, a = NIL, r;
	size_t mark = special_mark();
	int i;
	for (i = na; i-- > 0;)
		a = estk_cons(args[i]->nums[s], a);
	special_bind(s_mem, st->mems[s]);
	r = apply_fn(fn, a);
	special_unbind_to(mark);
	estk_release(m);
	return r;
}

/* level 2's first test: FN on the operands' first values, the hole's being HOLE_VAL, under the first sample's
 * memory, which level 2 has bound */
static L call_first(L fn, choice **args, int na, int hole, L hole_val)
{
	L m = estk_top, a = NIL, r;
	int i;
	for (i = na; i-- > 0;)
		a = estk_cons(i == hole ? hole_val : args[i]->n1, a);
	r = apply_fn(fn, a);
	estk_release(m);
	return r;
}

/* APPLY-TILE: the result's signature, (ldb (byte 64 0) ...) on each sample */
static L apply_tile(search *st, L fn, choice **args, int na)
{
	L head = NIL, tail = NIL;
	int s;
	for (s = 0; s < st->ns; s++) {
		L c = cons(ldb_low(call_tile(st, fn, args, na, s), 64), NIL);
		if (tail == NIL)
			head = c;
		else
			CDR(tail) = c;
		tail = c;
	}
	return head;
}

static int goal_p(search *st, L sig)
{
	int s = 0;
	for (; CONSP(sig) && s < st->ns; sig = CDR(sig), s++)
		if (!ldb_eq(CAR(sig), st->width, st->target[s]))
			return 0;
	return 1;
}

/* REST-P: the target on every sample after the first; stops at the first that differs */
static int rest_p(search *st, L fn, choice **args, int na)
{
	int s;
	for (s = 1; s < st->ns; s++)
		if (!ldb_eq(call_tile(st, fn, args, na, s), st->width, st->target[s]))
			return 0;
	return 1;
}

static L plan_of(tileinfo *t, choice **args, int na)
{
	L plans = NIL;
	int i;
	for (i = na; i-- > 0;)
		plans = cons(args[i]->plan, plans);
	return cons(intern(":OP"), cons(t->op, cons(k_i64, cons(t->kinds, plans))));
}

static void note(search *st, tileinfo *t, choice **args, int na, int64_t cost, L sig)
{
	if (goal_p(st, sig)) {
		st->found = cons(cons(mk_int64(cost), plan_of(t, args, na)), st->found);
		if (cost + 1 < st->best)
			st->best = cost + 1;
	}
}

static void make_choice(search *st, choice *c, L kind, int64_t cost, L plan, L sig, int loaded)
{
	int s;
	L x = sig;
	c->cost = cost;
	c->plan = plan;
	c->sig = sig;
	c->loaded = loaded;
	c->nums = xmalloc((size_t)st->ns * sizeof(L));
	kept(plan);
	kept(sig);
	for (s = 0; s < st->ns; s++, x = cdr(x))
		c->nums[s] = kept(operand_number(kind, car(x)));
	c->n1 = c->nums[0];
}

typedef struct {
	choice *c;
	int n;
} pool;

/* the immediates' answers, asked once each: which fit each kind (*LEAF-P*), and their cost in a register */
typedef struct {
	L term, sig;
	int64_t cost_i64;
	int fits_i64;
	L kinds;  /* ((kind . fits) ...) asked so far */
} immi;

static int imm_fits(immi *im, L kind)
{
	L k;
	for (k = im->kinds; CONSP(k); k = CDR(k))
		if (equal(CAR(CAR(k)), kind))
			return CDR(CAR(k)) != NIL;
	{
		L m = estk_top;
		L r = apply_fn(SYM_VALUE(s_leaf_p), estk_cons(im->term, estk_cons(kind, estk_cons(NIL, NIL))));
		estk_release(m);
		im->kinds = kept(cons(cons(kind, BOOL(r != NIL)), im->kinds));
		return r != NIL;
	}
}

/* CHOICES: the operand choices for parameter P of kind K */
static pool choices(search *st, L k, L p, L vals, immi *imms, int nimm)
{
	pool pl = {0, 0};
	int cap = 16, i;
	L v;
	pl.c = xmalloc((size_t)cap * sizeof(choice));
#define PUSH_CHOICE(...)                                                                                                \
	do {                                                                                                            \
		if (pl.n == cap) {                                                                                      \
			choice *nc = xmalloc((size_t)cap * 2 * sizeof(choice));                                       \
			memcpy(nc, pl.c, (size_t)pl.n * sizeof(choice));                                               \
			free(pl.c);                                                                                     \
			pl.c = nc;                                                                                      \
			cap *= 2;                                                                                       \
		}                                                                                                       \
		make_choice(st, &pl.c[pl.n++], __VA_ARGS__);                                                            \
	} while (0)
	if (CONSP(k)) {
		for (i = 0; i < nimm; i++)
			if (imm_fits(&imms[i], k))
				PUSH_CHOICE(k, 0, list2(k_leaf, imms[i].term), imms[i].sig, 0);
	} else if (p == s_addr) {
		for (v = vals; CONSP(v); v = CDR(v))
			if (STRUCT_SLOTS(CAR(v))[v_addr] != NIL) {
				int ok = 1;
				PUSH_CHOICE(k, int_of(STRUCT_SLOTS(CAR(v))[v_cost], &ok), STRUCT_SLOTS(CAR(v))[v_plan],
					    STRUCT_SLOTS(CAR(v))[v_sig], 0);
			}
	} else {
		for (v = vals; CONSP(v); v = CDR(v)) {
			int ok = 1;
			PUSH_CHOICE(k, int_of(STRUCT_SLOTS(CAR(v))[v_cost], &ok), STRUCT_SLOTS(CAR(v))[v_plan], STRUCT_SLOTS(CAR(v))[v_sig],
				    0);
		}
		for (i = 0; i < nimm; i++)
			if (imms[i].fits_i64)
				PUSH_CHOICE(k, imms[i].cost_i64, list2(k_leaf, imms[i].term), imms[i].sig, 1);
	}
#undef PUSH_CHOICE
	return pl;
}

static void free_pool(pool *p)
{
	int i;
	for (i = 0; i < p->n; i++)
		free(p->c[i].nums);
	free(p->c);
}

/* ---- level 1 ---------------------------------------------------------------------------- */

typedef struct {
	L *v;
	int n, cap;
} vec;

static void vec_push(vec *v, L x)
{
	if (v->n == v->cap) {
		L *nv = xmalloc((size_t)(v->cap ? v->cap * 2 : 64) * sizeof(L));
		if (v->n)
			memcpy(nv, v->v, (size_t)v->n * sizeof(L));
		free(v->v);
		v->v = nv;
		v->cap = v->cap ? v->cap * 2 : 64;
	}
	v->v[v->n++] = x;
}

static L make_val(int64_t cost, L plan, L sig)
{
	L o = kept(obj_new(K_STRUCT));
	int i;
	STRUCT_TYPE(o) = s_val;
	STRUCT_N(o) = (size_t)v_n;
	STRUCT_SLOTS(o) = xmalloc((size_t)v_n * sizeof(L));
	for (i = 0; i < v_n; i++)
		STRUCT_SLOTS(o)[i] = NIL;
	STRUCT_SLOTS(o)[v_cost] = mk_int64(cost);
	STRUCT_SLOTS(o)[v_plan] = plan;
	STRUCT_SLOTS(o)[v_sig] = sig;
	return o;
}

/* EACH's REC for level 1: every assignment of the operands, cheapest pruned at the current bound */
static void level1_rec(search *st, tileinfo *t, pool *pools, int np, int i, choice **acc, int64_t cost, int loaded,
		       vec *level1)
{
	int j;
	if (cost >= st->best || loaded > 1)
		return;
	if (i == np) {
		L sig = apply_tile(st, t->fn, acc, np), old;
		int found;
		note(st, t, acc, np, cost, sig);
		old = hash_get(st->seen, sig, &found);
		if (old == NIL || cost < iv_to_i64(INT_IV(STRUCT_SLOTS(old)[v_cost]))) {
			L v = make_val(cost, plan_of(t, acc, np), sig);
			hash_put(st->seen, sig, v);
			vec_push(level1, v);
		}
		return;
	}
	for (j = 0; j < pools[i].n; j++) {
		choice *c = &pools[i].c[j];
		acc[i] = c;
		level1_rec(st, t, pools, np, i + 1, acc, cost + c->cost, c->loaded ? loaded + 1 : loaded, level1);
	}
}

/* ---- level 2 ---------------------------------------------------------------------------- */

typedef struct {
	int64_t cost;
	choice **c; /* one per operand */
} combo;

typedef struct {
	combo *v;
	int n, cap, np;
} combos;

static void combos_push(combos *cs, int64_t cost, choice **c)
{
	if (cs->n == cs->cap) {
		combo *nv = xmalloc((size_t)(cs->cap ? cs->cap * 2 : 64) * sizeof(combo));
		if (cs->n)
			memcpy(nv, cs->v, (size_t)cs->n * sizeof(combo));
		free(cs->v);
		cs->v = nv;
		cs->cap = cs->cap ? cs->cap * 2 : 64;
	}
	cs->v[cs->n].cost = cost;
	cs->v[cs->n].c = xmalloc((size_t)cs->np * sizeof(choice *));
	memcpy(cs->v[cs->n].c, c, (size_t)cs->np * sizeof(choice *));
	cs->n++;
}

/* COMBOS: the product of the lists, in their order, at most one loaded constant; the cost is the sum */
static void combos_rec(combos *cs, pool *lists, int np, int i, choice **acc, int64_t cost, int loaded)
{
	int j;
	if (i == np) {
		combos_push(cs, cost, acc);
		return;
	}
	for (j = 0; j < lists[i].n; j++) {
		choice *c = &lists[i].c[j];
		int n = c->loaded ? loaded + 1 : loaded;
		if (n <= 1) {
			acc[i] = c;
			combos_rec(cs, lists, np, i + 1, acc, cost + c->cost, n);
		}
	}
}

/* a stable sort of L[0..N) by KEY (merge sort) */
static void stable_sort(L *a, int64_t *key, int n)
{
	L *t;
	int64_t *tk;
	int w;
	if (n < 2)
		return;
	t = xmalloc((size_t)n * sizeof(L));
	tk = xmalloc((size_t)n * sizeof(int64_t));
	for (w = 1; w < n; w *= 2) {
		int lo;
		for (lo = 0; lo < n; lo += 2 * w) {
			int mid = lo + w < n ? lo + w : n, hi = lo + 2 * w < n ? lo + 2 * w : n, i = lo, j = mid, k = lo;
			while (i < mid && j < hi)
				if (key[j] < key[i]) {
					t[k] = a[j];
					tk[k++] = key[j++];
				} else {
					t[k] = a[i];
					tk[k++] = key[i++];
				}
			while (i < mid) {
				t[k] = a[i];
				tk[k++] = key[i++];
			}
			while (j < hi) {
				t[k] = a[j];
				tk[k++] = key[j++];
			}
		}
		memcpy(a, t, (size_t)n * sizeof(L));
		memcpy(key, tk, (size_t)n * sizeof(int64_t));
	}
	free(t);
	free(tk);
}

/* ---- the native -------------------------------------------------------------------------- */

L synth_native_enumerate(L fn, L args, L form)
{
	L v[7], a = args, x;
	int i, nt = 0, nimm = 0, ok = 1;
	search st;
	tileinfo *tiles;
	immi *imms;
	vec level1 = {0, 0, 0};
	size_t mark;
	L saved_keep;
	(void)form;
	for (i = 0; i < 7; i++, a = CDR(a)) {
		if (!CONSP(a))
			return apply_lisp(fn, args);
		v[i] = CAR(a);
	}
	if (a != NIL || !symbols(fn) || !INTP(v[5]) || !INTP(v[6]) || !iv_fits_i64(INT_IV(v[6])) ||
	    !CONSP(v[3]) || KIND(CAR(v[3])) != K_STRUCT || !layouts(STRUCT_TYPE(CAR(v[3]))))
		return apply_lisp(fn, args);
	/* TILES, VALS, IMMS, SAMPLES, TARGET: lists of what the search makes */
	for (x = v[0]; CONSP(x); x = CDR(x), nt++)
		if (!CONSP(CAR(x)))
			return apply_lisp(fn, args);
	for (x = v[1]; CONSP(x); x = CDR(x))
		if (KIND(CAR(x)) != K_STRUCT || STRUCT_TYPE(CAR(x)) != s_val || (int)STRUCT_N(CAR(x)) < v_n ||
		    !INTP(STRUCT_SLOTS(CAR(x))[v_cost]) || !iv_fits_i64(INT_IV(STRUCT_SLOTS(CAR(x))[v_cost])))
			return apply_lisp(fn, args);
	for (x = v[2]; CONSP(x); x = CDR(x), nimm++)
		if (!CONSP(CAR(x)))
			return apply_lisp(fn, args);
	st.ns = list_length(v[3]);
	if (st.ns < 1 || list_length(v[4]) != st.ns)
		return apply_lisp(fn, args);
	st.width = (int)iv_to_i64(INT_IV(v[5]));
	if (st.width < 0 || st.width > 510)
		return apply_lisp(fn, args);
	st.best = iv_to_i64(INT_IV(v[6]));
	st.mems = xmalloc((size_t)st.ns * sizeof(L));
	st.target = xmalloc((size_t)st.ns * sizeof(L));
	for (x = v[3], i = 0; CONSP(x); x = CDR(x), i++) {
		if (KIND(CAR(x)) != K_STRUCT || (int)STRUCT_N(CAR(x)) <= s_memslot) {
			free(st.mems);
			free(st.target);
			return apply_lisp(fn, args);
		}
		st.mems[i] = STRUCT_SLOTS(CAR(x))[s_memslot];
	}
	for (x = v[4], i = 0; CONSP(x); x = CDR(x), i++)
		st.target[i] = CAR(x);
	st.found = NIL;
	st.seen = mk_hash(2);
	for (x = v[1]; CONSP(x); x = CDR(x))
		hash_put(st.seen, STRUCT_SLOTS(CAR(x))[v_sig], CAR(x));

	/* what is asked of Lisp, once each: the tiles' functions and costs, the immediates' costs and fits */
	tiles = xmalloc((size_t)(nt ? nt : 1) * sizeof(tileinfo));
	for (x = v[0], i = 0; CONSP(x); x = CDR(x), i++) {
		L m = estk_top;
		tiles[i].tile = CAR(x);
		tiles[i].op = plist_get(CAR(x), k_op);
		tiles[i].params = plist_get(CAR(x), k_params);
		tiles[i].kinds = plist_get(CAR(x), k_okinds);
		tiles[i].np = list_length(tiles[i].params);
		tiles[i].fn = apply_fn(s_tile_fn, estk_cons(CAR(x), NIL));
		tiles[i].tc = int_of(apply_fn(SYM_VALUE(s_tile_cost), estk_cons(tiles[i].op, estk_cons(k_i64, NIL))), &ok);
		estk_release(m);
		if (tiles[i].np < 0 || list_length(tiles[i].kinds) < tiles[i].np)
			ok = 0;
	}
	imms = xmalloc((size_t)(nimm ? nimm : 1) * sizeof(immi));
	for (x = v[2], i = 0; CONSP(x); x = CDR(x), i++) {
		imms[i].term = CAR(CAR(x));
		imms[i].sig = CDR(CAR(x));
		imms[i].kinds = NIL;
		imms[i].fits_i64 = imm_fits(&imms[i], k_i64);
		imms[i].cost_i64 = 0;
		if (imms[i].fits_i64) {
			L m = estk_top;
			imms[i].cost_i64 = int_of(apply_fn(SYM_VALUE(s_leaf_cost), estk_cons(imms[i].term, estk_cons(k_i64, NIL))), &ok);
			estk_release(m);
		}
	}
	if (!ok) {
		free(st.mems);
		free(st.target);
		free(tiles);
		free(imms);
		return apply_lisp(fn, args);
	}

	mark = special_mark();
	/* level 1: components over the starting values */
	if (!keep_rooted) {
		gc_root(&keep);
		keep_rooted = 1;
	}
	saved_keep = keep;
	keep = NIL;
	for (i = 0; i < nt; i++) {
		tileinfo *t = &tiles[i];
		pool *pools = xmalloc((size_t)(t->np ? t->np : 1) * sizeof(pool));
		choice **acc = xmalloc((size_t)(t->np ? t->np : 1) * sizeof(choice *));
		L p = t->params, k = t->kinds;
		int j;
		for (j = 0; j < t->np; j++, p = CDR(p), k = CDR(k))
			pools[j] = choices(&st, CAR(k), CAR(p), v[1], imms, nimm);
		level1_rec(&st, t, pools, t->np, 0, acc, t->tc, 0, &level1);
		for (j = 0; j < t->np; j++)
			free_pool(&pools[j]);
		free(pools);
		free(acc);
	}

	/* level 2: one more component, over at least one level-1 value */
	{
		L *l1 = xmalloc((size_t)(level1.n ? level1.n : 1) * sizeof(L));
		int64_t *key = xmalloc((size_t)(level1.n ? level1.n : 1) * sizeof(int64_t));
		int n1 = 0;
		pool l1c;
		choice hole;
		/* LEVEL1 is pushed onto in Lisp: newest first */
		for (i = level1.n; i-- > 0;) {
			int found;
			L vv = level1.v[i];
			if (hash_get(st.seen, STRUCT_SLOTS(vv)[v_sig], &found) == vv) {
				l1[n1] = vv;
				key[n1++] = iv_to_i64(INT_IV(STRUCT_SLOTS(vv)[v_cost]));
			}
		}
		stable_sort(l1, key, n1);
		if (n1 > 400)
			n1 = 400;
		l1c.n = n1;
		l1c.c = xmalloc((size_t)(n1 ? n1 : 1) * sizeof(choice));
		for (i = 0; i < n1; i++)
			make_choice(&st, &l1c.c[i], k_i64, key[i], STRUCT_SLOTS(l1[i])[v_plan], STRUCT_SLOTS(l1[i])[v_sig], 0);
		memset(&hole, 0, sizeof hole);
		hole.plan = hole.sig = hole.n1 = NIL;
		special_bind(s_mem, st.mems[0]);
		for (i = 0; i < nt; i++) {
			tileinfo *t = &tiles[i];
			int ip;
			L kk;
			for (ip = 0, kk = t->kinds; ip < t->np; ip++, kk = CDR(kk)) {
				pool *lists;
				combos cs = {0, 0, 0, t->np};
				choice **acc, **args2;
				L p = t->params, k = t->kinds;
				int j, ci;
				if (CAR(kk) != k_i64)
					continue;
				lists = xmalloc((size_t)t->np * sizeof(pool));
				acc = xmalloc((size_t)t->np * sizeof(choice *));
				args2 = xmalloc((size_t)t->np * sizeof(choice *));
				for (j = 0; j < t->np; j++, p = CDR(p), k = CDR(k))
					if (j == ip) {
						lists[j].c = &hole;
						lists[j].n = 1;
					} else
						lists[j] = choices(&st, CAR(k), CAR(p), v[1], imms, nimm);
				combos_rec(&cs, lists, t->np, 0, acc, 0, 0);
				for (ci = 0; ci < cs.n; ci++) {
					combo *o = &cs.v[ci];
					int64_t base = t->tc + o->cost;
					int vi;
					for (vi = 0; vi < l1c.n; vi++) {
						choice *vc = &l1c.c[vi];
						L r;
						if (base + vc->cost >= st.best)
							break;
						r = call_first(t->fn, o->c, t->np, ip, vc->n1);
						if (ldb_eq(r, st.width, st.target[0])) {
							memcpy(args2, o->c, (size_t)t->np * sizeof(choice *));
							args2[ip] = vc;
							if (rest_p(&st, t->fn, args2, t->np))
								note(&st, t, args2, t->np, base + vc->cost, apply_tile(&st, t->fn, args2, t->np));
						}
					}
				}
				for (ci = 0; ci < cs.n; ci++)
					free(cs.v[ci].c);
				free(cs.v);
				for (j = 0; j < t->np; j++)
					if (j != ip)
						free_pool(&lists[j]);
				free(lists);
				free(acc);
				free(args2);
			}
		}
		special_unbind_to(mark);
		for (i = 0; i < l1c.n; i++)
			free(l1c.c[i].nums);
		free(l1c.c);
		free(l1);
		free(key);
	}
	free(level1.v);
	free(tiles);
	free(imms);
	free(st.mems);
	free(st.target);

	/* (stable-sort found #'< :key #'car) */
	{
		int n = list_length(st.found), j;
		L *a2 = xmalloc((size_t)(n ? n : 1) * sizeof(L)), out = NIL;
		int64_t *k2 = xmalloc((size_t)(n ? n : 1) * sizeof(int64_t));
		for (x = st.found, j = 0; CONSP(x); x = CDR(x), j++) {
			a2[j] = CAR(x);
			k2[j] = iv_to_i64(INT_IV(CAR(CAR(x))));
		}
		stable_sort(a2, k2, n);
		for (j = n; j-- > 0;)
			out = cons(a2[j], out);
		free(a2);
		free(k2);
		keep = saved_keep;
		return out;
	}
}
