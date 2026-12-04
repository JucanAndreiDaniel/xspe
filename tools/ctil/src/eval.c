/* The transpile-time evaluator: macros, eval-when and helper functions of the
 * machine description run here with full Common Lisp semantics.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include "lisp.h"

#include <stdlib.h>
#include <string.h>

/* ---- special operators ---------------------------------------------------- */

static L S_IF, S_PROGN, S_LET, S_LETX, S_SETQ, S_FLET, S_LABELS, S_MACROLET,
    S_BLOCK, S_RETURN_FROM, S_TAGBODY, S_GO, S_CATCH, S_THROW, S_UNWIND_PROTECT,
    S_THE, S_LOCALLY, S_EVAL_WHEN, S_MVB, S_MVL, S_MVPROG1, S_MVCALL,
    S_LOAD_TIME_VALUE, S_DEFUN_, S_DEFMACRO_, S_SYMBOL_MACROLET, S_SETF,
    S_BLOCK_MARK, S_TAG_MARK, S_MACRO_MARK, S_SPECIAL, S_FRAME_MARK, S_FRAME_FWD;

int mv_set;
L mv_list;
static L exp_cache = ABSENT; /* form -> (macro key . expansion) */
static L macro_env_arg; /* the lexical environment a macro is expanded in (&environment) */

static void exp_cache_clear(void) { exp_cache = ABSENT; }

int truthy(L x) { return x != NIL; }

L call_values(L list)
{
	mv_set = 1;
	mv_list = list;
	return list == NIL ? NIL : CAR(list);
}

/* ---- dynamic bindings ------------------------------------------------------ */

typedef struct {
	L sym, old;
	unsigned oldflags;
} spbind;

static spbind *spstack;
static size_t sp, spcap;

static void bind_special(L sym, L val)
{
	if (sp == spcap) {
		spcap = spcap ? spcap * 2 : 256;
		spstack = realloc(spstack, spcap * sizeof *spstack);
	}
	spstack[sp].sym = sym;
	spstack[sp].old = SYM_VALUE(sym);
	spstack[sp].oldflags = SYM_FLAGS(sym);
	sp++;
	SYM_VALUE(sym) = val;
	SYM_FLAGS(sym) |= SF_BOUND;
}

static void unbind_to(size_t to)
{
	while (sp > to) {
		sp--;
		SYM_VALUE(spstack[sp].sym) = spstack[sp].old;
		SYM_FLAGS(spstack[sp].sym) = spstack[sp].oldflags;
	}
}

/* the special bindings for C code (natives): bind, and undo back to a mark */
size_t special_mark(void) { return sp; }
void special_bind(L sym, L val) { bind_special(sym, val); }
void special_unbind_to(size_t mark) { unbind_to(mark); }

/* ---- non-local exits -------------------------------------------------------- */

enum { FR_BLOCK, FR_TAGBODY, FR_CATCH, FR_UNWIND };

typedef struct frame {
	jmp_buf jb;
	int kind;
	L tag;          /* catch: catch tag */
	L ents, ents_end; /* block/tagbody: the environment's conses holding its exit entries, newest first,
			   * from ENTS down to ENTS_END (not included) */
	struct frame *prev;
	size_t sp;
	L stk;          /* the evaluator's stack as a non-local exit to this frame leaves it */
	L *err_restore; /* unused */
} frame;

static frame *top_frame;
static frame *pending_target;
static L pending_val;
static int pending_go; /* tagbody: index of tag to go to */

static void throw_to(frame *f, L val)
{
	pending_target = f;
	pending_val = val;
	longjmp(top_frame->jb, 1);
}

static void continue_unwind(void)
{
	if (!top_frame)
		ctil_error(ABSENT, "internal: non-local exit with no frame");
	longjmp(top_frame->jb, 1);
}

/* A BLOCK's or a TAGBODY's exit entries: ((BLOCK-MARK . name) . live) and ((TAG-MARK . tag) . (live .
 * body tail)), where live is T while the form runs and NIL once it is left. A closure that captures one
 * shares it with the stack's environment (closure_env puts the heap copy in the stack's cons), so the
 * form's end clears the flag it sees too. The entries are found through the environment's conses, never
 * copied by hand: no heap object per exit point. */
static L *exit_live(L entry, int kind)
{
	return kind == FR_BLOCK ? &CDR(entry) : &CAR(CDR(entry));
}

static void exits_end(frame *f)
{
	L e;
	for (e = f->ents; e != f->ents_end; e = CDR(e))
		*exit_live(CAR(e), f->kind) = NIL;
}

/* the frame of a live exit entry: from the newest frame down, through the frames a non-local exit to
 * it leaves anyway */
static frame *exit_frame(L entry, int kind, L form)
{
	frame *f;
	L e;
	if (*exit_live(entry, kind) == NIL)
		ctil_error(form, "exit point is no longer active");
	for (f = top_frame; f; f = f->prev)
		if (f->kind == kind)
			for (e = f->ents; e != f->ents_end; e = CDR(e))
				if (CAR(e) == entry)
					return f;
	ctil_error(form, "internal: an exit point marked live has no frame running");
}

/* ---- environment helpers ------------------------------------------------- */

/* Frames. A LET, a LET* or a function's lambda list binds its lexical variables into one frame: a
 * header cons (FRAME-MARK . the last slot bound) followed by one (variable . value) slot per variable,
 * contiguous on the evaluator's stack, so the environment gets one entry per contour rather than one
 * per variable, and a lookup scans the span from its newest slot down. The slots are reserved before
 * any init form runs (whose own conses go above them); a special variable's slot stays (NIL . NIL).
 * A closure takes only the variables its body may reference (closure_env): each of those slots moves to
 * a heap cell (variable . value) the closure lists, and the slot becomes (FRAME-FWD . that cell), so an
 * assignment on either side is seen by both; the frame itself stays on the stack. */

typedef struct {
	L entry; /* the environment's cons holding the header */
	L next;  /* the next slot to bind */
} fbuild;

static L frame_open(int n, L env, fbuild *fb)
{
	L h = estk_cons(S_FRAME_MARK, NIL);
	int i;
	CDR(h) = h; /* none bound */
	for (i = 0; i < n; i++)
		estk_cons(NIL, NIL);
	fb->next = h + 1;
	fb->entry = estk_cons(h, env);
	return fb->entry;
}

static void frame_bind(fbuild *fb, L var, L val)
{
	L h = CAR(fb->entry);
	if (!SYMBOLP(var))
		ctil_error(var, "variable name is not a symbol");
	if (SYM_FLAGS(var) & SF_CONST)
		ctil_error(var, "cannot bind a constant");
	if (SYM_FLAGS(var) & SF_SPECIAL) {
		bind_special(var, val);
		fb->next++;
		return;
	}
	CAR(fb->next) = var;
	CDR(fb->next) = val;
	CDR(h) = fb->next;
	fb->next++;
}

static L env_lookup_cell(L env, L sym)
{
	for (; env != NIL; env = CDR(env)) {
		L b = CAR(env), k = CAR(b);
		if (k == S_FRAME_MARK) {
			L c;
			for (c = CDR(b); c != b; c--)
				if (CAR(c) == sym)
					return c;
				else if (CAR(c) == S_FRAME_FWD && CAR(CDR(c)) == sym)
					return CDR(c);
		} else if (k == sym)
			return b;
	}
	return ABSENT;
}

/* the environment's cons whose entry (MARK . NAME) heads: its CAR is the entry as it is now, a closure
 * made since the lookup having moved it to the heap */
static L marked_lookup(L env, L mark, L name)
{
	for (; env != NIL; env = CDR(env)) {
		L k = CAR(CAR(env));
		if (CONSP(k) && CAR(k) == mark && CDR(k) == name)
			return env;
	}
	return ABSENT;
}

L fn_name_sym(L name)
{
	if (SYMBOLP(name))
		return name;
	if (CONSP(name) && CAR(name) == S_SETF && CONSP(CDR(name)) && SYMBOLP(CAR(CDR(name)))) {
		/* (setf x) names a symbol in x's own package */
		char buf[512];
		L x = CAR(CDR(name));
		snprintf(buf, sizeof buf, "(SETF %s)", SYM_NAME(x));
		return pkg_intern(SYM_HOME(x) ? SYM_HOME(x) : pkg_cl, buf, strlen(buf));
	}
	ctil_error(name, "invalid function name");
}

static L fenv_lookup(L fenv, L name)
{
	L c = env_lookup_cell(fenv, name);
	return c != ABSENT ? CDR(c) : ABSENT;
}

/* ---- closures ------------------------------------------------------------- */

L code_pkg = ABSENT;

/* ---- what a closure captures ---------------------------------------------------------------------- */

/* The symbols a LAMBDA's lambda list and body may reference as a variable, a block or a tag: every symbol
 * they hold once their macros are expanded (as the evaluator expands them, through the same cache), but
 * for quoted data, declarations and type specifiers. A superset of what the body can reach: a symbol
 * there may also name a function or be a binding of the body's own. Kept per lambda form and local
 * macros, as expansions are, and cleared with them at each collection. */

static L fv_cache = ABSENT; /* lambda form -> (macro key . sorted vector of symbols) */
static void fv_cache_clear(void) { fv_cache = ABSENT; }

static L expand_form(L form, L fenv);
static void fv_walk(L x, L fenv, L *acc);
L fenv_add_macrolet(L defs, L fenv);

static void fv_add(L x, L *acc)
{
	if (SYMBOLP(x))
		*acc = cons(x, *acc);
}

static void fv_body(L body, L fenv, L *acc)
{
	for (; CONSP(body); body = CDR(body))
		fv_walk(CAR(body), fenv, acc);
}

/* a lambda list: its variables, and its init forms walked */
static void fv_ll(L ll, L fenv, L *acc)
{
	for (; CONSP(ll); ll = CDR(ll)) {
		L e = CAR(ll);
		if (!CONSP(e)) {
			fv_add(e, acc);
			continue;
		}
		if (CONSP(CAR(e)))
			fv_ll(CAR(e), fenv, acc); /* ((:key var) init) or a destructuring pattern */
		else
			fv_add(CAR(e), acc);
		if (CONSP(CDR(e))) {
			fv_walk(CAR(CDR(e)), fenv, acc);
			if (CONSP(CDR(CDR(e))))
				fv_add(CAR(CDR(CDR(e))), acc);
		}
	}
	fv_add(ll, acc); /* a dotted rest variable */
}

static void fv_lambda(L params, L body, L fenv, L *acc)
{
	fv_ll(params, fenv, acc);
	fv_body(body, fenv, acc);
}

/* a backquote template at DEPTH: only what its unquotes evaluate */
static void fv_qq(L x, int depth, L fenv, L *acc)
{
	while (CONSP(x)) {
		if (CAR(x) == S_UNQUOTE || CAR(x) == S_UNQUOTE_SPLICING) {
			if (depth == 1)
				fv_walk(car(CDR(x)), fenv, acc);
			else
				fv_qq(car(CDR(x)), depth - 1, fenv, acc);
			return;
		}
		if (CAR(x) == S_QUASI) {
			fv_qq(car(CDR(x)), depth + 1, fenv, acc);
			return;
		}
		fv_qq(CAR(x), depth, fenv, acc);
		x = CDR(x);
	}
}

static L macro_fn_of(L op, L fenv);

static void fv_walk(L x, L fenv, L *acc)
{
	L op, p;
	if (!CONSP(x)) {
		if (SYMBOLP(x))
			fv_add(x, acc);
		return;
	}
	op = CAR(x);
	if (op == S_QUOTE || op == S_DECLARE)
		return;
	if (op == S_FUNCTION) {
		L a = car(CDR(x));
		if (CONSP(a) && CAR(a) == S_LAMBDA)
			fv_lambda(car(CDR(a)), CDR(CDR(a)), fenv, acc);
		return;
	}
	if (op == S_LAMBDA) {
		fv_lambda(car(CDR(x)), CDR(CDR(x)), fenv, acc);
		return;
	}
	if (op == S_QUASI) {
		fv_qq(car(CDR(x)), 1, fenv, acc);
		return;
	}
	if (op == S_THE) {
		fv_walk(car(CDR(CDR(x))), fenv, acc);
		return;
	}
	if (op == S_EVAL_WHEN) {
		fv_body(CDR(CDR(x)), fenv, acc);
		return;
	}
	if (op == S_LET || op == S_LETX) {
		for (p = car(CDR(x)); CONSP(p); p = CDR(p))
			if (CONSP(CAR(p))) {
				fv_add(CAR(CAR(p)), acc);
				fv_walk(car(CDR(CAR(p))), fenv, acc);
			} else
				fv_add(CAR(p), acc);
		fv_body(CDR(CDR(x)), fenv, acc);
		return;
	}
	if (op == S_MVB) {
		for (p = car(CDR(x)); CONSP(p); p = CDR(p))
			fv_add(CAR(p), acc);
		fv_body(CDR(CDR(x)), fenv, acc);
		return;
	}
	if (op == S_FLET || op == S_LABELS) {
		L inner = fenv;
		for (p = car(CDR(x)); CONSP(p); p = CDR(p))
			if (CONSP(CAR(p)))
				inner = cons(cons(fn_name_sym(CAR(CAR(p))), T), inner); /* shadows a macro of that name */
		for (p = car(CDR(x)); CONSP(p); p = CDR(p))
			if (CONSP(CAR(p))) {
				fv_add(fn_name_sym(CAR(CAR(p))), acc); /* its implicit block */
				fv_lambda(car(CDR(CAR(p))), CDR(CDR(CAR(p))), op == S_LABELS ? inner : fenv, acc);
			}
		fv_body(CDR(CDR(x)), inner, acc);
		return;
	}
	if (op == S_MACROLET) {
		fv_body(CDR(CDR(x)), fenv_add_macrolet(car(CDR(x)), fenv), acc);
		return;
	}
	if (op == S_DEFUN_ || op == S_DEFMACRO_) {
		L name = car(CDR(x));
		fv_add(SYMBOLP(name) ? name : car(CDR(name)), acc);
		fv_lambda(car(CDR(CDR(x))), CDR(CDR(CDR(x))), fenv, acc);
		return;
	}
	if (CONSP(op) && CAR(op) == S_LAMBDA) {
		fv_lambda(car(CDR(op)), CDR(CDR(op)), fenv, acc);
		fv_body(CDR(x), fenv, acc);
		return;
	}
	if (SYMBOLP(op) && !(SYM_FLAGS(op) & SF_SPECOP) && macro_fn_of(op, fenv) != ABSENT) {
		fv_walk(expand_form(x, fenv), fenv, acc);
		return;
	}
	/* a special form's other parts, or a call's arguments: symbols and forms */
	for (p = CDR(x); CONSP(p); p = CDR(p))
		fv_walk(CAR(p), fenv, acc);
}

static int fv_cmp(const void *a, const void *b)
{
	uintptr_t x = (uintptr_t) * (const L *)a, y = (uintptr_t) * (const L *)b;
	return x < y ? -1 : x > y;
}

/* the sorted symbols LAMBDA (keyed by its form KEY) may reference, under the local macros of FENV and,
 * for LABELS, the functions SHADOWS defines */
static L fv_set(L key, L params, L body, L fenv, L shadows)
{
	L acc = NIL, v, ent, p;
	int found = 0;
	size_t n = 0, i, k;
	if (fv_cache != ABSENT) {
		ent = hash_get(fv_cache, key, &found);
		if (found && macro_key_eq(CAR(ent), fenv))
			return CDR(ent);
	}
	for (p = shadows; CONSP(p); p = CDR(p))
		if (CONSP(CAR(p)))
			fenv = cons(cons(fn_name_sym(CAR(CAR(p))), T), fenv);
	fv_lambda(params, body, fenv, &acc);
	for (p = acc; CONSP(p); p = CDR(p))
		n++;
	v = mk_vec(n, NIL);
	for (p = acc, i = 0; CONSP(p); p = CDR(p))
		VEC_P(v)[i++] = CAR(p);
	qsort(VEC_P(v), n, sizeof(L), fv_cmp);
	for (i = k = 0; i < n; i++)
		if (k == 0 || VEC_P(v)[k - 1] != VEC_P(v)[i])
			VEC_P(v)[k++] = VEC_P(v)[i];
	VEC_N(v) = k;
	/* the entry first: making it may collect, which clears the cache */
	ent = cons(macro_key(fenv), v);
	if (fv_cache == ABSENT)
		fv_cache = mk_hash(0);
	hash_put(fv_cache, key, ent);
	return v;
}

static int fv_has(L set, L x)
{
	size_t lo = 0, hi = VEC_N(set);
	while (lo < hi) {
		size_t m = lo + (hi - lo) / 2;
		if (VEC_P(set)[m] == x)
			return 1;
		if ((uintptr_t)VEC_P(set)[m] < (uintptr_t)x)
			lo = m + 1;
		else
			hi = m;
	}
	return 0;
}

/* stands for a closure over an environment it takes nothing from: still not NIL, which the lowering
 * reads as a function that closes over nothing */
static L closed_env;

/* The environment of a closure made in ENV by the lambda form KEY (PARAMS, BODY; FENV its local macros,
 * SHADOWS the LABELS definitions it is one of): the part of ENV on the evaluator's stack reduced to what
 * the body may reference, each binding moved to the heap where the stack's environment still reaches it
 * (a frame's slot forwards to its cell; a single binding or an exit entry is replaced by its copy), and
 * the part already on the heap shared as it is. */
static L closure_env(L env, L key, L params, L body, L fenv, L shadows)
{
	L head = NIL, tail = NIL, e, set;
	if (!in_estk(env))
		return env;
	set = fv_set(key, params, body, fenv, shadows);
#define CE_PUSH(x)                                                                                         \
	do {                                                                                               \
		L c_ = cons((x), NIL);                                                                     \
		if (tail == NIL)                                                                           \
			head = c_;                                                                         \
		else                                                                                       \
			CDR(tail) = c_;                                                                    \
		tail = c_;                                                                                 \
	} while (0)
	for (e = env; in_estk(e); e = CDR(e)) {
		L b = CAR(e);
		if (in_estk(b) && CAR(b) == S_FRAME_MARK) {
			L s;
			for (s = CDR(b); s != b; s--)
				if (CAR(s) == S_FRAME_FWD) {
					if (fv_has(set, CAR(CDR(s))))
						CE_PUSH(CDR(s));
				} else if (CAR(s) != NIL && fv_has(set, CAR(s))) {
					L cell = cons(CAR(s), CDR(s));
					CAR(s) = S_FRAME_FWD;
					CDR(s) = cell;
					CE_PUSH(cell);
				}
			continue;
		}
		{
			/* a binding (variable . value), or an exit entry ((mark . name) . ...) */
			L k = CAR(b), name = CONSP(k) ? CDR(k) : k;
			if ((CONSP(k) && !SYMBOLP(name)) || fv_has(set, name)) {
				if (in_estk(b))
					CAR(e) = b = estk_copy(b);
				CE_PUSH(b);
			}
		}
	}
#undef CE_PUSH
	if (tail == NIL)
		return e != NIL ? e : closed_env;
	CDR(tail) = e;
	return head;
}

/* ENV: closure_env's, or one on the heap */
static L mk_closure(L name, L params, L body, L env, L fenv)
{
	L o = obj_new(K_FN);
	FN_PKG(o) = code_pkg != ABSENT ? code_pkg : cur_pkg()->obj;
	FN_NAME(o) = name;
	FN_PARAMS(o) = params;
	FN_BODY(o) = body;
	FN_ENV(o) = env;
	FN_FENV(o) = fenv;
	if (ctil_cur_form != ABSENT) {
		OBJ_FILE(o) = OBJ_FILE(ctil_cur_form);
		OBJ_LINE(o) = OBJ_LINE(ctil_cur_form);
	}
	return o;
}

L parse_body(L body, L *decls, L *doc)
{
	L d = NIL;
	if (doc)
		*doc = NIL;
	for (;;) {
		if (CONSP(body) && CONSP(CAR(body)) && CAR(CAR(body)) == S_DECLARE) {
			if (decls)
				d = cons(CAR(body), d);
			body = CDR(body);
			continue;
		}
		if (doc && CONSP(body) && STRP(CAR(body)) && CDR(body) != NIL && *doc == NIL) {
			*doc = CAR(body);
			body = CDR(body);
			continue;
		}
		break;
	}
	if (decls)
		*decls = nreverse(d);
	return body;
}

static L eval_body(L body, L env, L fenv)
{
	L r = NIL;
	mv_set = 0;
	for (; CONSP(body); body = CDR(body))
		r = eval(CAR(body), env, fenv);
	return r;
}

/* ---- lambda lists ----------------------------------------------------------- */

static L bind_var(L var, L val, L env)
{
	if (!SYMBOLP(var))
		ctil_error(var, "variable name is not a symbol");
	if (SYM_FLAGS(var) & SF_CONST)
		ctil_error(var, "cannot bind a constant");
	if (SYM_FLAGS(var) & SF_SPECIAL) {
		bind_special(var, val);
		return env;
	}
	return estk_cons(estk_cons(var, val), env);
}

static L bind_ll(L ll, L args, L env, L fenv, int macro, L whole, L form);

/* destructure a sub-pattern (macro lambda lists only) */
static L bind_pattern(L pat, L val, L env, L fenv, L form)
{
	if (CONSP(pat))
		return bind_ll(pat, val, env, fenv, 1, val, form);
	return bind_var(pat, val, env);
}

static L find_key(L args, L kw, int *found)
{
	for (; CONSP(args) && CONSP(CDR(args)); args = CDR(CDR(args)))
		if (CAR(args) == kw) {
			*found = 1;
			return CAR(CDR(args));
		}
	*found = 0;
	return NIL;
}

static L keyword_of(L sym)
{
	char buf[512];
	snprintf(buf, sizeof buf, ":%s", SYM_NAME(sym));
	return intern(buf);
}

/* the slots an ordinary lambda list's frame needs: one per variable, and one per supplied-p */
static int ll_slots(L ll)
{
	int n = 0;
	L p;
	for (p = ll; CONSP(p); p = CDR(p)) {
		L x = CAR(p);
		if (x == S_OPTIONAL || x == S_REST || x == S_BODY || x == S_KEY || x == S_ALLOW_OTHER_KEYS || x == S_AUX ||
		    x == S_WHOLE || x == S_ENVIRONMENT)
			continue;
		n++;
		if (CONSP(x) && CONSP(CDR(x)) && CONSP(CDR(CDR(x))))
			n++;
	}
	if (p != NIL)
		n++;
	return n;
}

static L bind_ll(L ll, L args, L env, L fenv, int macro, L whole, L form)
{
	enum { REQ, OPT, REST, KEY, AUX } state = REQ;
	L rest_args = NIL;
	int have_key = 0, allow_other = 0, have_rest = 0;
	L keys_seen = NIL;
	L p = ll;
	fbuild fb;
	/* an ordinary lambda list binds into one frame; a macro's, which may destructure, binds as before */
	if (!macro)
		env = frame_open(ll_slots(ll), env, &fb);
#define BIND(var, val) \
	do { \
		if (macro) \
			env = bind_var((var), (val), env); \
		else \
			frame_bind(&fb, (var), (val)); \
	} while (0)
#define BIND_PATTERN(pat, val) \
	do { \
		if (macro) \
			env = bind_pattern((pat), (val), env, fenv, form); \
		else \
			frame_bind(&fb, (pat), (val)); \
	} while (0)
	if (macro && CONSP(p) && CAR(p) == S_WHOLE) {
		BIND(CAR(CDR(p)), whole);
		p = CDR(CDR(p));
	}
	for (; CONSP(p); p = CDR(p)) {
		L x = CAR(p);
		if (x == S_OPTIONAL) {
			state = OPT;
			continue;
		}
		if (x == S_REST || x == S_BODY) {
			p = CDR(p);
			BIND_PATTERN(CAR(p), estk_copy(args));
			rest_args = args;
			have_rest = 1;
			state = REST;
			continue;
		}
		if (x == S_KEY) {
			state = KEY;
			have_key = 1;
			rest_args = args;
			continue;
		}
		if (x == S_ALLOW_OTHER_KEYS) {
			allow_other = 1;
			continue;
		}
		if (x == S_AUX) {
			state = AUX;
			continue;
		}
		if (x == S_ENVIRONMENT) {
			p = CDR(p);
			BIND(CAR(p), macro ? macro_env_arg : fenv);
			continue;
		}
		switch (state) {
		case REQ:
			if (!CONSP(args))
				ctil_error(form, "too few arguments");
			BIND_PATTERN(x, CAR(args));
			args = CDR(args);
			break;
		case OPT: {
			L var = x, init = NIL, svar = ABSENT;
			int supplied = CONSP(args);
			if (CONSP(x)) {
				var = CAR(x);
				init = car(CDR(x));
				if (CONSP(CDR(x)) && CONSP(CDR(CDR(x))))
					svar = CAR(CDR(CDR(x)));
			}
			BIND_PATTERN(var, supplied ? CAR(args) : eval(init, env, fenv));
			if (svar != ABSENT)
				BIND(svar, BOOL(supplied));
			if (supplied)
				args = CDR(args);
			break;
		}
		case REST:
			ctil_error(form, "variable after &rest");
		case KEY: {
			L var = x, kw, init = NIL, svar = ABSENT, v;
			int found;
			if (CONSP(x)) {
				var = CAR(x);
				init = car(CDR(x));
				if (CONSP(CDR(x)) && CONSP(CDR(CDR(x))))
					svar = CAR(CDR(CDR(x)));
			}
			if (CONSP(var)) {
				kw = CAR(var);
				var = car(CDR(var));
			} else
				kw = keyword_of(var);
			keys_seen = estk_cons(kw, keys_seen);
			v = find_key(rest_args, kw, &found);
			BIND_PATTERN(var, found ? v : eval(init, env, fenv));
			if (svar != ABSENT)
				BIND(svar, BOOL(found));
			break;
		}
		case AUX: {
			L var = x, init = NIL;
			if (CONSP(x)) {
				var = CAR(x);
				init = car(CDR(x));
			}
			BIND(var, eval(init, env, fenv));
			break;
		}
		}
	}
	if (p != NIL) { /* dotted lambda list: (a b . rest) */
		BIND(p, estk_copy(args));
		have_rest = 1;
	}
	if (have_key) {
		L a;
		int found;
		if (!allow_other) {
			find_key(rest_args, intern(":ALLOW-OTHER-KEYS"), &found);
			if (!found)
				for (a = rest_args; CONSP(a); a = CDR(cdr(a))) {
					L k = CAR(a), s;
					int ok = 0;
					for (s = keys_seen; CONSP(s); s = CDR(s))
						if (CAR(s) == k)
							ok = 1;
					if (!ok)
						ctil_error(form, "unknown keyword argument %s",
							  SYMBOLP(k) ? SYM_NAME(k) : "?");
				}
		}
		if (list_length(rest_args) % 2)
			ctil_error(form, "odd number of keyword arguments");
	} else if (!have_rest && args != NIL && state != AUX)
		ctil_error(form, "too many arguments");
	else if (!have_rest && args != NIL)
		ctil_error(form, "too many arguments");
	return env;
#undef BIND
#undef BIND_PATTERN
}

/* ---- apply ---------------------------------------------------------------- */

static L cur_call_form = ABSENT;

L apply_fn(L fn, L args)
{
	if (SYMBOLP(fn)) {
		L s = fn;
		if (!(SYM_FLAGS(s) & SF_FBOUND) || (SYM_FLAGS(s) & SF_MACRO))
			ctil_error(s, "undefined function");
		fn = SYM_FN(s);
	}
	if (KIND(fn) == K_FN && FN_NAME(fn) != ABSENT && SYMBOLP(FN_NAME(fn)) && (SYM_FLAGS(FN_NAME(fn)) & SF_NATIVE)) {
		int values;
		native_fn nf = native_of(fn, &values);
		if (nf) {
			L r = nf(fn, args, cur_call_form != ABSENT ? cur_call_form : fn);
			if (!values)
				mv_set = 0; /* one value, as its Lisp definition returns, whatever a function it called left */
			return r;
		}
	}
	return apply_lisp(fn, args);
}

/* FN applied to ARGS as its definition says (a primitive, or a Lisp function's body), never its native */
L apply_lisp(L fn, L args)
{
	if (KIND(fn) == K_PRIM) {
		int n = list_length(args);
		if (n < PRIM_MIN(fn) || (PRIM_MAX(fn) >= 0 && n > PRIM_MAX(fn)))
			ctil_error(cur_call_form, "%s: wrong number of arguments (%d)", PRIM_NAME(fn), n);
		mv_set = 0;
		return PRIM_FN(fn)(args, cur_call_form);
	}
	if (KIND(fn) == K_FN) {
		size_t save_sp = sp;
		L save_pkg = code_pkg, stk = estk_top;
		L env, r;
		int ms;
		L ml;
		code_pkg = FN_PKG(fn);
		env = bind_ll(FN_PARAMS(fn), args, FN_ENV(fn), FN_FENV(fn), 0, NIL,
			      cur_call_form != ABSENT ? cur_call_form : fn);
		r = eval_body(parse_body(FN_BODY(fn), NULL, NULL), env, FN_FENV(fn));
		ms = mv_set;
		ml = mv_list;
		unbind_to(save_sp);
		estk_release(stk);
		code_pkg = save_pkg;
		mv_set = ms;
		mv_list = ml;
		return r;
	}
	ctil_error(fn, "not a function");
}

/* ---- macros -------------------------------------------------------------- */

/* the local macros of FENV, as the list of their bodies (a MACROLET
 * evaluated again makes new closures over the same body): what an
 * expansion may depend on besides the form */
L macro_key(L fenv)
{
	L k = NIL, tail = NIL, l;
	for (l = fenv; CONSP(l); l = CDR(l)) {
		L c = CAR(l);
		if (CONSP(c) && CONSP(CDR(c)) && CAR(CDR(c)) == S_MACRO_MARK) {
			L cell = cons(FN_BODY(CDR(CDR(c))), NIL);
			if (tail == NIL)
				k = cell;
			else
				CDR(tail) = cell;
			tail = cell;
		}
	}
	return k;
}

/* does KEY (from MACRO_KEY) list the local macros of FENV? */
int macro_key_eq(L key, L fenv)
{
	L l;
	for (l = fenv; CONSP(l); l = CDR(l)) {
		L c = CAR(l);
		if (CONSP(c) && CONSP(CDR(c)) && CAR(CDR(c)) == S_MACRO_MARK) {
			if (!CONSP(key) || CAR(key) != FN_BODY(CDR(CDR(c))))
				return 0;
			key = CDR(key);
		}
	}
	return key == NIL;
}

static L macro_fn_of(L op, L fenv)
{
	L local;
	if (!SYMBOLP(op))
		return ABSENT;
	local = fenv_lookup(fenv, op);
	if (local != ABSENT) {
		if (CONSP(local) && CAR(local) == S_MACRO_MARK)
			return CDR(local);
		return ABSENT; /* local function shadows a global macro */
	}
	if (SYM_FLAGS(op) & SF_MACRO)
		return SYM_FN(op);
	return ABSENT;
}

static L call_macro(L mfn, L form, L fenv)
{
	/* a macro function is a closure over a macro lambda list */
	size_t save_sp = sp;
	L save_menv = macro_env_arg, stk = estk_top;
	L env, r;
	/* &environment is the call site's: its local macros (MACROLET) */
	macro_env_arg = fenv;
	env = bind_ll(FN_PARAMS(mfn), CDR(form), FN_ENV(mfn), FN_FENV(mfn), 1, form, form);
	macro_env_arg = save_menv;
	r = eval_body(parse_body(FN_BODY(mfn), NULL, NULL), env, FN_FENV(mfn));
	unbind_to(save_sp);
	estk_release(stk);
	return r;
}

L macroexpand_1(L form, L fenv, int *expanded)
{
	L m;
	*expanded = 0;
	if (!CONSP(form))
		return form;
	m = macro_fn_of(CAR(form), fenv);
	if (m == ABSENT)
		return form;
	*expanded = 1;
	{
		L save = ctil_cur_form;
		L r;
		L pk = intern("*PACKAGE*"), save_pk = SYM_VALUE(pk);
		if (OBJ_LINE(form))
			ctil_cur_form = form;
		/* expand in the package of the code the form belongs to */
		if (code_pkg != ABSENT)
			SYM_VALUE(pk) = code_pkg;
		r = call_macro(m, form, fenv);
		SYM_VALUE(pk) = save_pk;
		/* keep the source position on the expansion */
		if (CONSP(r) && !OBJ_LINE(r)) {
			OBJ_FILE(r) = OBJ_FILE(form);
			OBJ_LINE(r) = OBJ_LINE(form);
		}
		ctil_cur_form = save;
		return r;
	}
}

/* FORM, a macro call, expanded once: expansions are cached per form (cleared at each collection, since
 * freed cells are reused), with the local macros they were expanded under: one form (a body shared by
 * two definitions) may expand under two MACROLETs (WITH-ISA) */
static L expand_form(L form, L fenv)
{
	int e, found = 0;
	L exp = ABSENT, ent;
	if (exp_cache != ABSENT)
		exp = hash_get(exp_cache, form, &found);
	if (found && macro_key_eq(CAR(exp), fenv))
		return CDR(exp);
	exp = macroexpand_1(form, fenv, &e);
	/* the entry first: making it may collect, and a collection clears the cache (a C compiler may read
	 * exp_cache before or after the entry's cons in one call's arguments) */
	ent = cons(macro_key(fenv), exp);
	if (exp_cache == ABSENT)
		exp_cache = mk_hash(0);
	hash_put(exp_cache, form, ent);
	return exp;
}

L macroexpand(L form, L fenv)
{
	int e;
	do
		form = macroexpand_1(form, fenv, &e);
	while (e);
	return form;
}

/* ---- backquote ------------------------------------------------------------- */

L qq_expand_eval(L x, L env, L fenv, int depth)
{
	if (KIND(x) == K_VEC) {
		L l = NIL, r;
		size_t i;
		for (i = VEC_N(x); i-- > 0;)
			l = cons(VEC_P(x)[i], l);
		l = qq_expand_eval(l, env, fenv, depth);
		r = mk_vec((size_t)list_length(l), NIL);
		for (i = 0; CONSP(l); l = CDR(l), i++)
			VEC_P(r)[i] = CAR(l);
		return r;
	}
	if (!CONSP(x))
		return x;
	if (CAR(x) == S_UNQUOTE) {
		if (depth == 1)
			return eval(car(CDR(x)), env, fenv);
		return list2(S_UNQUOTE, qq_expand_eval(car(CDR(x)), env, fenv, depth - 1));
	}
	if (CAR(x) == S_QUASI)
		return list2(S_QUASI, qq_expand_eval(car(CDR(x)), env, fenv, depth + 1));
	{
		L head = NIL, tail = NIL;
		while (CONSP(x)) {
			L e = CAR(x), piece;
			if (CAR(x) == S_UNQUOTE || CAR(x) == S_QUASI) {
				/* dotted tail: `(a . ,b) */
				piece = qq_expand_eval(x, env, fenv, depth);
				if (tail == NIL)
					return piece;
				CDR(tail) = piece;
				return head;
			}
			if (CONSP(e) && CAR(e) == S_UNQUOTE_SPLICING && depth == 1) {
				L spl = eval(car(CDR(e)), env, fenv);
				for (; CONSP(spl); spl = CDR(spl)) {
					L c = cons(CAR(spl), NIL);
					if (tail == NIL)
						head = c;
					else
						CDR(tail) = c;
					tail = c;
				}
			} else {
				L c;
				if (CONSP(e) && CAR(e) == S_UNQUOTE_SPLICING)
					piece = list2(S_UNQUOTE_SPLICING,
						      qq_expand_eval(car(CDR(e)), env, fenv, depth - 1));
				else
					piece = qq_expand_eval(e, env, fenv, depth);
				c = cons(piece, NIL);
				if (tail == NIL)
					head = c;
				else
					CDR(tail) = c;
				tail = c;
			}
			x = CDR(x);
		}
		if (x != NIL) {
			if (tail == NIL)
				return x;
			CDR(tail) = qq_expand_eval(x, env, fenv, depth);
		}
		return head;
	}
}

/* ---- eval ------------------------------------------------------------------ */

static L eval_args(L args, L env, L fenv)
{
	L head = NIL, tail = NIL;
	for (; CONSP(args); args = CDR(args)) {
		L c = estk_cons(eval(CAR(args), env, fenv), NIL);
		if (tail == NIL)
			head = c;
		else
			CDR(tail) = c;
		tail = c;
	}
	return head;
}

static L function_of(L name, L env, L fenv, L form)
{
	if (CONSP(name) && CAR(name) == S_LAMBDA)
		return mk_closure(NIL, car(CDR(name)), CDR(CDR(name)),
				  closure_env(env, name, car(CDR(name)), CDR(CDR(name)), fenv, NIL), fenv);
	{
		L sym = fn_name_sym(name), local = fenv_lookup(fenv, sym);
		if (local != ABSENT && !(CONSP(local) && CAR(local) == S_MACRO_MARK))
			return local;
		if ((SYM_FLAGS(sym) & SF_FBOUND) && !(SYM_FLAGS(sym) & SF_MACRO))
			return SYM_FN(sym);
		ctil_error(form, "undefined function %s", SYM_NAME(sym));
	}
}

static void set_var(L sym, L val, L env, L form)
{
	L c;
	if (!SYMBOLP(sym))
		ctil_error(sym, "SETQ of non-symbol");
	c = env_lookup_cell(env, sym);
	if (c != ABSENT) {
		CDR(c) = val;
		return;
	}
	if (SYM_FLAGS(sym) & SF_CONST)
		ctil_error(form, "cannot set constant %s", SYM_NAME(sym));
	SYM_VALUE(sym) = val;
	SYM_FLAGS(sym) |= SF_BOUND;
}

static L eval_let(L form, L env, L fenv, int seq)
{
	L bindings = car(CDR(form)), body = CDR(CDR(form));
	L newenv, stk = estk_top;
	size_t save_sp = sp;
	L r;
	L b;
	int n = 0;
	fbuild fb;
	body = parse_body(body, NULL, NULL);
	for (b = bindings; CONSP(b); b = CDR(b))
		n++;
	newenv = frame_open(n, env, &fb);
	if (seq) {
		for (b = bindings; CONSP(b); b = CDR(b)) {
			L x = CAR(b);
			if (CONSP(x))
				frame_bind(&fb, CAR(x), CONSP(CDR(x)) ? eval(CAR(CDR(x)), newenv, fenv) : NIL);
			else
				frame_bind(&fb, x, NIL);
		}
	} else {
		/* every init form first, in the outer environment, its value kept in its slot's CDR; then the
		   variables, in order (a special's binding made then, as before) */
		L s = fb.next;
		for (b = bindings; CONSP(b); b = CDR(b), s++) {
			L x = CAR(b);
			CDR(s) = CONSP(x) && CONSP(CDR(x)) ? eval(CAR(CDR(x)), env, fenv) : NIL;
		}
		for (b = bindings; CONSP(b); b = CDR(b)) {
			L x = CAR(b);
			frame_bind(&fb, CONSP(x) ? CAR(x) : x, CDR(fb.next));
		}
	}
	r = eval_body(body, newenv, fenv);
	{
		int ms = mv_set;
		L ml = mv_list;
		unbind_to(save_sp);
		estk_release(stk);
		mv_set = ms;
		mv_list = ml;
	}
	return r;
}

static L eval_block(L form, L env, L fenv)
{
	frame fr;
	L name = car(CDR(form));
	volatile L r = NIL;
	fr.kind = FR_BLOCK;
	fr.prev = top_frame;
	fr.sp = sp;
	fr.stk = estk_top;
	fr.tag = NIL;
	fr.ents_end = env;
	fr.ents = estk_cons(estk_cons(estk_cons(S_BLOCK_MARK, name), T), env);
	top_frame = &fr;
	if (setjmp(fr.jb)) {
		top_frame = fr.prev;
		unbind_to(fr.sp);
		exits_end(&fr);
		estk_release(fr.stk);
		if (pending_target != &fr)
			continue_unwind();
		return pending_val;
	}
	r = eval_body(CDR(CDR(form)), fr.ents, fenv);
	top_frame = fr.prev;
	exits_end(&fr);
	estk_release(fr.stk);
	return r;
}

static L eval_tagbody(L form, L env, L fenv)
{
	frame fr;
	L body = CDR(form), p;
	L newenv = env, stk = estk_top;
	volatile L start;
	int idx = 0;
	fr.kind = FR_TAGBODY;
	fr.prev = top_frame;
	fr.sp = sp;
	fr.tag = NIL;
	for (p = body; CONSP(p); p = CDR(p), idx++)
		if (!CONSP(CAR(p)))
			newenv = estk_cons(estk_cons(estk_cons(S_TAG_MARK, CAR(p)), estk_cons(T, p)), newenv);
	fr.ents = newenv;
	fr.ents_end = env;
	fr.stk = estk_top;
	start = body;
	top_frame = &fr;
	if (setjmp(fr.jb)) {
		top_frame = fr.prev;
		unbind_to(fr.sp);
		estk_release(fr.stk);
		if (pending_target != &fr) {
			exits_end(&fr);
			continue_unwind();
		}
		start = CDR(pending_val); /* the body tail after the tag */
		top_frame = &fr;
	}
	for (p = start; CONSP(p); p = CDR(p))
		if (CONSP(CAR(p)))
			eval(CAR(p), newenv, fenv);
	top_frame = fr.prev;
	exits_end(&fr);
	estk_release(stk);
	(void)pending_go;
	mv_set = 0;
	return NIL;
}

static L eval_catch(L form, L env, L fenv)
{
	frame fr;
	volatile L r;
	fr.kind = FR_CATCH;
	fr.prev = top_frame;
	fr.sp = sp;
	fr.ents = fr.ents_end = NIL;
	fr.tag = eval(car(CDR(form)), env, fenv);
	fr.stk = estk_top;
	top_frame = &fr;
	if (setjmp(fr.jb)) {
		top_frame = fr.prev;
		unbind_to(fr.sp);
		estk_release(fr.stk);
		if (pending_target != &fr)
			continue_unwind();
		return pending_val;
	}
	r = eval_body(CDR(CDR(form)), env, fenv);
	top_frame = fr.prev;
	return r;
}

static L eval_throw(L form, L env, L fenv)
{
	L tag = eval(car(CDR(form)), env, fenv);
	L val = eval(car(CDR(CDR(form))), env, fenv);
	frame *f;
	for (f = top_frame; f; f = f->prev)
		if (f->kind == FR_CATCH && eql(f->tag, tag))
			throw_to(f, val);
	ctil_error(form, "THROW to a tag with no CATCH");
}

static L eval_unwind_protect(L form, L env, L fenv)
{
	frame fr;
	volatile L r;
	fr.kind = FR_UNWIND;
	fr.prev = top_frame;
	fr.sp = sp;
	fr.stk = estk_top;
	fr.tag = NIL;
	fr.ents = fr.ents_end = NIL;
	top_frame = &fr;
	if (setjmp(fr.jb)) {
		frame *target = pending_target;
		L val = pending_val;
		int ms = mv_set;
		L ml = mv_list;
		top_frame = fr.prev;
		unbind_to(fr.sp);
		estk_release(fr.stk);
		eval_body(CDR(CDR(form)), env, fenv);
		pending_target = target;
		pending_val = val;
		mv_set = ms;
		mv_list = ml;
		continue_unwind();
	}
	r = eval(car(CDR(form)), env, fenv);
	top_frame = fr.prev;
	{
		int ms = mv_set;
		L ml = mv_list;
		eval_body(CDR(CDR(form)), env, fenv);
		mv_set = ms;
		mv_list = ml;
	}
	return r;
}

static L eval_flet(L form, L env, L fenv, int labels)
{
	L defs = car(CDR(form)), body = CDR(CDR(form)), d;
	L newfenv = fenv;
	L cells = NIL;
	for (d = defs; CONSP(d); d = CDR(d)) {
		L def = CAR(d);
		L name = fn_name_sym(CAR(def));
		/* the function's implicit block, as with defun */
		L fbody = parse_body(CDR(CDR(def)), NULL, NULL);
		L decls;
		L b;
		parse_body(CDR(CDR(def)), &decls, NULL);
		b = append2(decls, list1(cons(S_BLOCK, cons(SYMBOLP(CAR(def)) ? name : car(CDR(CAR(def))), fbody))));
		{
			L clo = mk_closure(name, car(CDR(def)), b,
					   closure_env(env, def, car(CDR(def)), b, fenv, labels ? defs : NIL),
					   labels ? NIL : fenv);
			L cell = cons(name, clo);
			newfenv = cons(cell, newfenv);
			cells = cons(clo, cells);
		}
	}
	if (labels)
		for (; CONSP(cells); cells = CDR(cells))
			FN_FENV(CAR(cells)) = newfenv;
	return eval_body(parse_body(body, NULL, NULL), env, newfenv);
}

static L eval_macrolet(L form, L env, L fenv)
{
	L defs = car(CDR(form)), d;
	L newfenv = fenv;
	for (d = defs; CONSP(d); d = CDR(d)) {
		L def = CAR(d);
		L clo = mk_closure(CAR(def), car(CDR(def)), CDR(CDR(def)), NIL, fenv);
		newfenv = cons(cons(CAR(def), cons(S_MACRO_MARK, clo)), newfenv);
	}
	return eval_body(parse_body(CDR(CDR(form)), NULL, NULL), env, newfenv);
}

static L eval_mvb(L form, L env, L fenv)
{
	L vars = car(CDR(form)), vals, v;
	L newenv = env, stk = estk_top;
	size_t save_sp = sp;
	L r;
	mv_set = 0;
	r = eval(car(CDR(CDR(form))), env, fenv);
	vals = mv_set ? mv_list : list1(r);
	for (v = vars; CONSP(v); v = CDR(v)) {
		newenv = bind_var(CAR(v), CONSP(vals) ? CAR(vals) : NIL, newenv);
		vals = CONSP(vals) ? CDR(vals) : NIL;
	}
	r = eval_body(parse_body(CDR(CDR(CDR(form))), NULL, NULL), newenv, fenv);
	{
		int ms = mv_set;
		L ml = mv_list;
		unbind_to(save_sp);
		estk_release(stk);
		mv_set = ms;
		mv_list = ml;
	}
	return r;
}

static L values_of(L form, L env, L fenv)
{
	L r;
	mv_set = 0;
	r = eval(form, env, fenv);
	return mv_set ? mv_list : list1(r);
}

L eval(L form, L env, L fenv)
{
	L op, save;
	if (KIND(form) == K_SYM) {
		L c;
		mv_set = 0;
		if (SYM_NAME(form)[0] == ':' || form == NIL || form == T)
			return SYM_VALUE(form);
		c = env_lookup_cell(env, form);
		if (c != ABSENT)
			return CDR(c);
		if (SYM_FLAGS(form) & SF_BOUND)
			return SYM_VALUE(form);
		ctil_error(form, "unbound variable");
	}
	if (KIND(form) != K_CONS) {
		mv_set = 0;
		return form;
	}
	save = ctil_cur_form;
	if (OBJ_LINE(form))
		ctil_cur_form = form;
	op = CAR(form);
	mv_set = 0;
	if (SYMBOLP(op) && (SYM_FLAGS(op) & SF_SPECOP)) {
		L r = NIL;
		if (op == S_QUOTE)
			r = car(CDR(form));
		else if (op == S_IF) {
			L test = eval(car(CDR(form)), env, fenv);
			r = eval(test != NIL ? car(CDR(CDR(form))) : car(CDR(CDR(CDR(form)))), env, fenv);
		} else if (op == S_PROGN)
			r = eval_body(CDR(form), env, fenv);
		else if (op == S_LET)
			r = eval_let(form, env, fenv, 0);
		else if (op == S_LETX)
			r = eval_let(form, env, fenv, 1);
		else if (op == S_SETQ) {
			L p;
			for (p = CDR(form); CONSP(p); p = CDR(CDR(p))) {
				if (!CONSP(CDR(p)))
					ctil_error(form, "odd number of arguments to SETQ");
				r = eval(CAR(CDR(p)), env, fenv);
				set_var(CAR(p), r, env, form);
			}
			mv_set = 0;
		} else if (op == S_FUNCTION)
			r = function_of(car(CDR(form)), env, fenv, form);
		else if (op == S_LAMBDA)
			r = mk_closure(NIL, car(CDR(form)), CDR(CDR(form)),
				       closure_env(env, form, car(CDR(form)), CDR(CDR(form)), fenv, NIL), fenv);
		else if (op == S_FLET)
			r = eval_flet(form, env, fenv, 0);
		else if (op == S_LABELS)
			r = eval_flet(form, env, fenv, 1);
		else if (op == S_MACROLET)
			r = eval_macrolet(form, env, fenv);
		else if (op == S_BLOCK)
			r = eval_block(form, env, fenv);
		else if (op == S_RETURN_FROM) {
			L at = marked_lookup(env, S_BLOCK_MARK, car(CDR(form)));
			L v;
			if (at == ABSENT)
				ctil_error(form, "RETURN-FROM unknown block");
			v = CONSP(CDR(CDR(form))) ? eval(CAR(CDR(CDR(form))), env, fenv) : NIL;
			throw_to(exit_frame(CAR(at), FR_BLOCK, form), v);
		} else if (op == S_TAGBODY)
			r = eval_tagbody(form, env, fenv);
		else if (op == S_GO) {
			L at = marked_lookup(env, S_TAG_MARK, car(CDR(form)));
			if (at == ABSENT)
				ctil_error(form, "GO to unknown tag");
			throw_to(exit_frame(CAR(at), FR_TAGBODY, form), CDR(CDR(CAR(at))));
		} else if (op == S_CATCH)
			r = eval_catch(form, env, fenv);
		else if (op == S_THROW)
			r = eval_throw(form, env, fenv);
		else if (op == S_UNWIND_PROTECT)
			r = eval_unwind_protect(form, env, fenv);
		else if (op == S_THE)
			r = eval(car(CDR(CDR(form))), env, fenv);
		else if (op == S_LOCALLY)
			r = eval_body(parse_body(CDR(form), NULL, NULL), env, fenv);
		else if (op == S_EVAL_WHEN)
			r = eval_body(CDR(CDR(form)), env, fenv);
		else if (op == S_MVB)
			r = eval_mvb(form, env, fenv);
		else if (op == S_MVL) {
			r = values_of(car(CDR(form)), env, fenv);
			mv_set = 0;
		} else if (op == S_MVPROG1) {
			L vals = values_of(car(CDR(form)), env, fenv);
			eval_body(CDR(CDR(form)), env, fenv);
			r = call_values(vals);
		} else if (op == S_MVCALL) {
			L fn = eval(car(CDR(form)), env, fenv), args = NIL, p;
			for (p = CDR(CDR(form)); CONSP(p); p = CDR(p))
				args = append2(args, values_of(CAR(p), env, fenv));
			cur_call_form = form;
			r = apply_fn(fn, args);
		} else if (op == S_LOAD_TIME_VALUE)
			r = eval(car(CDR(form)), NIL, NIL);
		else if (op == S_QUASI)
			r = qq_expand_eval(car(CDR(form)), env, fenv, 1);
		else if (op == S_DEFUN_) {
			/* (%defun name lambda-list body...): the body is in an implicit
			 * block named by the function (as with defun) */
			L name = fn_name_sym(car(CDR(form)));
			L decls, doc, body = parse_body(CDR(CDR(CDR(form))), &decls, &doc);
			L bname = SYMBOLP(car(CDR(form))) ? car(CDR(form)) : car(CDR(car(CDR(form))));
			L fbody = append2(decls, list1(cons(S_BLOCK, cons(bname, body))));
			L clo = mk_closure(name, car(CDR(CDR(form))), fbody,
					   closure_env(env, form, car(CDR(CDR(form))), fbody, fenv, NIL), fenv);
			SYM_FN(name) = clo;
			SYM_FLAGS(name) = (SYM_FLAGS(name) | SF_FBOUND) & ~SF_MACRO;
			r = name;
		} else if (op == S_DEFMACRO_) {
			L name = car(CDR(form));
			L clo = mk_closure(name, car(CDR(CDR(form))), CDR(CDR(CDR(form))),
					   closure_env(env, form, car(CDR(CDR(form))), CDR(CDR(CDR(form))), fenv, NIL),
					   fenv);
			SYM_FN(name) = clo;
			SYM_FLAGS(name) |= SF_FBOUND | SF_MACRO;
			r = name;
		} else if (op == S_SYMBOL_MACROLET)
			ctil_error(form, "SYMBOL-MACROLET is not supported");
		ctil_cur_form = save;
		return r;
	}
	{
		L m = macro_fn_of(op, fenv);
		L r;
		if (m != ABSENT) {
			r = eval(expand_form(form, fenv), env, fenv);
			ctil_cur_form = save;
			return r;
		}
	}
	{
		L fn, args, r, stk = estk_top;
		if (SYMBOLP(op)) {
			L local = fenv_lookup(fenv, op);
			if (local != ABSENT)
				fn = local;
			else if (SYM_FLAGS(op) & SF_FBOUND)
				fn = SYM_FN(op);
			else
				ctil_error(form, "undefined function %s", SYM_NAME(op));
		} else if (CONSP(op) && CAR(op) == S_LAMBDA)
			fn = mk_closure(NIL, car(CDR(op)), CDR(CDR(op)),
					closure_env(env, op, car(CDR(op)), CDR(CDR(op)), fenv, NIL), fenv);
		else
			ctil_error(form, "illegal function call");
		args = eval_args(CDR(form), env, fenv);
		cur_call_form = form;
		r = apply_fn(fn, args);
		estk_release(stk);
		ctil_cur_form = save;
		return r;
	}
}

L eval_toplevel(L form)
{
	L r;
	top_frame = NULL;
	sp = 0;
	lower_note_toplevel(form);
	r = eval(form, NIL, NIL);
	return r;
}

/* EVAL: FORM in the null lexical environment, within the dynamic one of its
 * caller: its non-local exit frames and special bindings stay (a RETURN
 * from the caller's block after an EVAL must still find its frame) */
L eval_null_env(L form)
{
	lower_note_toplevel(form);
	return eval(form, NIL, NIL);
}

/* LOAD binds *PACKAGE*: an IN-PACKAGE stays within its file. Forms are read
 * one at a time, so IN-PACKAGE affects how the rest of the file reads. */
void load_file(const char *path)
{
	L pk = intern("*PACKAGE*"), saved = SYM_VALUE(pk);
	FILE *f = fopen(path, "rb");
	char *buf;
	long sz;
	reader r;
	L x;
	int id;
	if (!f)
		ctil_error(ABSENT, "cannot open %s", path);
	fseek(f, 0, SEEK_END);
	sz = ftell(f);
	fseek(f, 0, SEEK_SET);
	buf = malloc((size_t)sz + 1);
	if (fread(buf, 1, (size_t)sz, f) != (size_t)sz) {
		fclose(f);
		ctil_error(ABSENT, "cannot read %s", path);
	}
	fclose(f);
	id = ctil_add_file(path);
	reader_init(&r, buf, (size_t)sz, id);
	while (read_form(&r, &x))
		eval_toplevel(x);
	free(buf);
	SYM_VALUE(pk) = saved;
}

static L specop(const char *name)
{
	L s = intern(name);
	SYM_FLAGS(s) |= SF_SPECOP;
	return s;
}

void eval_init(void)
{
	SYM_FLAGS(S_QUOTE) |= SF_SPECOP;
	SYM_FLAGS(S_FUNCTION) |= SF_SPECOP;
	SYM_FLAGS(S_LAMBDA) |= SF_SPECOP;
	SYM_FLAGS(S_QUASI) |= SF_SPECOP;
	S_IF = specop("IF");
	S_PROGN = specop("PROGN");
	S_LET = specop("LET");
	S_LETX = specop("LET*");
	S_SETQ = specop("SETQ");
	S_FLET = specop("FLET");
	S_LABELS = specop("LABELS");
	S_MACROLET = specop("MACROLET");
	S_BLOCK = specop("BLOCK");
	S_RETURN_FROM = specop("RETURN-FROM");
	S_TAGBODY = specop("TAGBODY");
	S_GO = specop("GO");
	S_CATCH = specop("CATCH");
	S_THROW = specop("THROW");
	S_UNWIND_PROTECT = specop("UNWIND-PROTECT");
	S_THE = specop("THE");
	S_LOCALLY = specop("LOCALLY");
	S_EVAL_WHEN = specop("EVAL-WHEN");
	S_MVB = specop("MULTIPLE-VALUE-BIND");
	S_MVL = specop("MULTIPLE-VALUE-LIST");
	S_MVPROG1 = specop("MULTIPLE-VALUE-PROG1");
	S_MVCALL = specop("MULTIPLE-VALUE-CALL");
	S_LOAD_TIME_VALUE = specop("LOAD-TIME-VALUE");
	S_DEFUN_ = specop("%DEFUN");
	S_DEFMACRO_ = specop("%DEFMACRO");
	S_SYMBOL_MACROLET = specop("SYMBOL-MACROLET");
	S_SETF = intern("SETF");
	S_SPECIAL = intern("SPECIAL");
	S_BLOCK_MARK = make_symbol("BLOCK-MARK");
	S_TAG_MARK = make_symbol("TAG-MARK");
	S_MACRO_MARK = make_symbol("MACRO-MARK");
	S_FRAME_MARK = make_symbol("FRAME-MARK");
	S_FRAME_FWD = make_symbol("FRAME-FWD");
	closed_env = cons(cons(S_FRAME_FWD, NIL), NIL);
}

/* used by builtins: mark a symbol special (defvar) */
void mark_special(L sym);
void mark_special(L sym) { SYM_FLAGS(sym) |= SF_SPECIAL; }

/* (%destructure-values lambda-list value vars) -> list of the vars' values
 * after binding value against a macro lambda list */
static L p_destructure_values(L args, L form)
{
	L ll = car(args), val = car(cdr(args)), vars = car(cdr(cdr(args)));
	size_t save_sp = sp;
	L env = bind_ll(ll, val, NIL, NIL, 1, val, form);
	L out = NIL, tail = NIL;
	for (; CONSP(vars); vars = CDR(vars)) {
		L c = env_lookup_cell(env, CAR(vars));
		L v = c != ABSENT ? CDR(c) : SYM_VALUE(CAR(vars));
		L cell = cons(v, NIL);
		if (tail == NIL)
			out = cell;
		else
			CDR(tail) = cell;
		tail = cell;
	}
	unbind_to(save_sp);
	return out; /* its call site gives the bindings back */
}

static L p_fn_name_sym(L args, L form)
{
	(void)form;
	return fn_name_sym(car(args));
}

static void eval_roots(void)
{
	size_t i;
	for (i = 0; i < sp; i++) {
		gc_mark(spstack[i].sym);
		gc_mark(spstack[i].old);
	}
}

/* (%estack-depth): how many conses of the evaluator's stack are in use (tests/eval/estack.lisp:
 * every form gives back what it pushed) */
static L p_estack_depth(L args, L form)
{
	(void)args;
	(void)form;
	return mk_int64((int64_t)(estk_top - estk));
}

void eval_prims_init(void);
void eval_prims_init(void)
{
	defprim("%DESTRUCTURE-VALUES", p_destructure_values, 3, 3);
	defprim("%ESTACK-DEPTH", p_estack_depth, 0, 0);
	defprim("%FN-NAME-SYM", p_fn_name_sym, 1, 1);
	gc_root(&mv_list);
	gc_root(&pending_val);
	gc_root(&cur_call_form);
	gc_root(&S_BLOCK_MARK);
	gc_root(&S_TAG_MARK);
	gc_root(&S_MACRO_MARK);
	gc_root(&S_FRAME_MARK);
	gc_root(&S_FRAME_FWD);
	gc_root(&closed_env);
	gc_root(&fv_cache);
	gc_root_fn(eval_roots);
	gc_root(&exp_cache);
	gc_root(&macro_env_arg);
	gc_root(&code_pkg);
	gc_pre_fn(exp_cache_clear);
	gc_pre_fn(fv_cache_clear);
}

/* a function environment with MACROLET definitions added (for lower.c) */
L fenv_add_macrolet(L defs, L fenv);
L fenv_add_macrolet(L defs, L fenv)
{
	L d;
	for (d = defs; CONSP(d); d = CDR(d)) {
		L def = CAR(d);
		L clo = mk_closure(CAR(def), car(CDR(def)), CDR(CDR(def)), NIL, fenv);
		fenv = cons(cons(CAR(def), cons(S_MACRO_MARK, clo)), fenv);
	}
	return fenv;
}
