/* Objects, allocation, symbols, lists, errors.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include "lisp.h"

#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

/* ---- arena ---------------------------------------------------------------- */

static char *arena_p, *arena_end;

void *ctil_alloc(size_t n)
{
	void *r;
	n = (n + 15) & ~(size_t)15;
	if ((size_t)(arena_end - arena_p) < n) {
		size_t sz = n > (1u << 22) ? n : (1u << 22);
		/* zeroed: callers rely on fields they don't set being 0 (lower.c's bind_local leaves a
		   variable's has_const to note_const); malloc's memory may hold what free'd strings held */
		arena_p = calloc(1, sz);
		if (!arena_p) {
			fputs("ctil: out of memory\n", stderr);
			exit(2);
		}
		arena_end = arena_p + sz;
	}
	r = arena_p;
	arena_p += n;
	return r;
}

char *ctil_strdup(const char *s, size_t n)
{
	char *r = ctil_alloc(n + 1);
	memcpy(r, s, n);
	r[n] = 0;
	return r;
}

/* ---- the garbage-collected heap ------------------------------------------- */

#define CHUNK_CELLS 65536

typedef struct chunk {
	struct obj *cells;
	size_t n;
} chunk;

static chunk *chunks;
static size_t nchunks, chunks_cap;
static L free_list;
static size_t cells_total, cells_free, alloc_since_gc, live_after_gc;
static char *stack_bottom;
int gc_enabled;
static L **roots;
static size_t nroots, roots_cap;
static void (**root_fns)(void);
static size_t nroot_fns, root_fns_cap;
static void (**pre_fns)(void);
static size_t npre_fns, pre_fns_cap;

void gc_pre_fn(void (*fn)(void))
{
	if (npre_fns == pre_fns_cap) {
		pre_fns_cap = pre_fns_cap ? pre_fns_cap * 2 : 8;
		pre_fns = realloc(pre_fns, pre_fns_cap * sizeof *pre_fns);
	}
	pre_fns[npre_fns++] = fn;
}
static L *mark_stack;
static size_t mark_sp, mark_cap;
static int gc_stats = -1;
static unsigned long gc_count;

/* ---- the evaluator's stack (lisp.h) ------------------------------------------ */

/* a recursion as deep as the C stack allows takes well under a tenth of it; the pages it never
 * reaches are never touched */
#define ESTK_CELLS (1u << 21)

struct obj *estk, *estk_top, *estk_end;

void estk_full(void)
{
	ctil_error(ABSENT, "the evaluator's stack is full: all %u of its conses hold argument lists and "
			 "bindings of forms still running (a recursion with no end?)",
		   ESTK_CELLS);
}

/* what the conses still on the stack hold */
static void estk_mark(void)
{
	L c;
	for (c = estk; c < estk_top; c++) {
		if (!in_estk(CAR(c)))
			gc_mark(CAR(c));
		if (!in_estk(CDR(c)))
			gc_mark(CDR(c));
	}
}

/* a heap object or a root holds a cons of the stack, which its form gives back (or gave back) when
 * it ends: a value kept past its call, a bug of ctil's */
static void estk_escaped(L o)
{
	fprintf(stderr,
		"ctil: internal error: a heap object or a root holds cons %zu of the evaluator's stack (%zu in use), "
		"which a form running at %s:%u or below it pushed: an argument list or binding kept past its form\n",
		(size_t)(o - estk), (size_t)(estk_top - estk),
		ctil_cur_form != ABSENT && OBJ_LINE(ctil_cur_form) ? ctil_file_name(OBJ_FILE(ctil_cur_form)) : "?",
		ctil_cur_form != ABSENT ? OBJ_LINE(ctil_cur_form) : 0);
	abort();
}

L estk_copy(L x)
{
	L head = NIL, tail = NIL;
	for (; in_estk(x); x = CDR(x)) {
		L c = cons(estk_copy(CAR(x)), NIL);
		if (tail == NIL)
			head = c;
		else
			CDR(tail) = c;
		tail = c;
	}
	if (tail == NIL)
		return x;
	CDR(tail) = x;
	return head;
}

void gc_init(void *bottom)
{
	stack_bottom = bottom;
	gc_enabled = 1;
	estk = malloc(ESTK_CELLS * sizeof *estk);
	if (estk == ABSENT) {
		fputs("ctil: out of memory\n", stderr);
		exit(2);
	}
	estk_top = estk;
	estk_end = estk + ESTK_CELLS;
#ifdef CTIL_ASAN
	ASAN_POISON_MEMORY_REGION(estk, ESTK_CELLS * sizeof *estk);
#endif
	gc_root_fn(estk_mark);
}

void gc_root(L *p)
{
	if (nroots == roots_cap) {
		roots_cap = roots_cap ? roots_cap * 2 : 64;
		roots = realloc(roots, roots_cap * sizeof *roots);
	}
	roots[nroots++] = p;
}

void gc_root_fn(void (*fn)(void))
{
	if (nroot_fns == root_fns_cap) {
		root_fns_cap = root_fns_cap ? root_fns_cap * 2 : 16;
		root_fns = realloc(root_fns, root_fns_cap * sizeof *root_fns);
	}
	root_fns[nroot_fns++] = fn;
}

static void add_chunk(void)
{
	chunk c;
	size_t i, j;
	c.n = CHUNK_CELLS;
	c.cells = malloc(c.n * sizeof(struct obj));
	if (c.cells == ABSENT) {
		fputs("ctil: out of memory\n", stderr);
		exit(2);
	}
	for (i = 0; i < c.n; i++) {
		KIND(&c.cells[i]) = K_FREE;
		CAR(&c.cells[i]) = free_list;
		free_list = &c.cells[i];
	}
	if (nchunks == chunks_cap) {
		chunks_cap = chunks_cap ? chunks_cap * 2 : 64;
		chunks = realloc(chunks, chunks_cap * sizeof *chunks);
	}
	/* keep chunks sorted by address for the conservative lookup */
	for (i = 0; i < nchunks && chunks[i].cells < c.cells; i++)
		;
	for (j = nchunks; j > i; j--)
		chunks[j] = chunks[j - 1];
	chunks[i] = c;
	nchunks++;
	cells_total += c.n;
	cells_free += c.n;
}

/* the cell containing address p, or NULL */
static L cell_of(const void *p)
{
	size_t lo = 0, hi = nchunks;
	const char *a = p;
	while (lo < hi) {
		size_t mid = (lo + hi) / 2;
		const char *base = (const char *)chunks[mid].cells;
		if (a < base)
			hi = mid;
		else if (a >= base + chunks[mid].n * sizeof(struct obj))
			lo = mid + 1;
		else {
			L c = &chunks[mid].cells[(size_t)(a - base) / sizeof(struct obj)];
			return KIND(c) == K_FREE ? ABSENT : c;
		}
	}
	return ABSENT;
}

static void push_mark(L o)
{
	if (mark_sp == mark_cap) {
		mark_cap = mark_cap ? mark_cap * 2 : 4096;
		mark_stack = realloc(mark_stack, mark_cap * sizeof *mark_stack);
	}
	mark_stack[mark_sp++] = o;
}

void gc_mark(L o)
{
	if (o == ABSENT || OBJ_GCMARK(o) || KIND(o) == K_FREE)
		return;
	if (cell_of(o) == ABSENT) {
		if (in_estk(o))
			estk_escaped(o);
		return; /* not a heap cell (static or arena object) */
	}
	OBJ_GCMARK(o) = 1;
	push_mark(o);
}

static void trace(L o)
{
	size_t i;
	switch (KIND(o)) {
	case K_CONS:
		gc_mark(CAR(o));
		gc_mark(CDR(o));
		break;
	case K_SYM:
		gc_mark(SYM_VALUE(o));
		gc_mark(SYM_FN(o));
		gc_mark(SYM_PLIST(o));
		break;
	case K_FN:
		gc_mark(FN_NAME(o));
		gc_mark(FN_PARAMS(o));
		gc_mark(FN_BODY(o));
		gc_mark(FN_ENV(o));
		gc_mark(FN_FENV(o));
		gc_mark(FN_PKG(o));
		break;
	case K_VEC:
		for (i = 0; i < VEC_N(o); i++)
			gc_mark(VEC_P(o)[i]);
		break;
	case K_STRUCT:
		gc_mark(STRUCT_TYPE(o));
		for (i = 0; i < STRUCT_N(o); i++)
			gc_mark(STRUCT_SLOTS(o)[i]);
		break;
	case K_HASH:
		for (i = 0; i < HASH_CAP(o); i++)
			if (HASH_KEYS(o)[i] != ABSENT) {
				gc_mark(HASH_KEYS(o)[i]);
				gc_mark(HASH_VALS(o)[i]);
			}
		break;
	default:
		break;
	}
}

#ifdef CTIL_ASAN
/* the scan reads every word of the C stack, the sanitizer's redzones between locals too */
__attribute__((no_sanitize("address")))
#endif
static void scan_range(const void *from, const void *to)
{
	const char *p = from, *e = to;
	uintptr_t a = ((uintptr_t)p + sizeof(void *) - 1) & ~(uintptr_t)(sizeof(void *) - 1);
	for (p = (const char *)a; p + sizeof(void *) <= e; p += sizeof(void *)) {
		void *w;
		memcpy(&w, p, sizeof w);
		gc_mark(cell_of(w));
	}
}

static L symtab_mark_all(void);

static void finalize(L o)
{
	switch (KIND(o)) {
	case K_STR:
		free(STR_P(o));
		break;
	case K_VEC:
		free(VEC_P(o));
		break;
	case K_STRUCT:
		free(STRUCT_SLOTS(o));
		break;
	case K_HASH:
		free(HASH_KEYS(o));
		free(HASH_VALS(o));
		break;
	case K_STREAM:
		free(STREAM_BUF(o));
		break;
	case K_SYM:
		if (SYM_FLAGS(o) & SF_UNINTERNED)
			free((char *)SYM_NAME(o));
		break;
	default:
		break;
	}
}

static void gc_collect_inner(void)
{
	size_t i, j, freed = 0;
	char here;
	for (i = 0; i < npre_fns; i++)
		pre_fns[i]();
	/* roots */
	symtab_mark_all();
	for (i = 0; i < nroots; i++)
		gc_mark(*roots[i]);
	for (i = 0; i < nroot_fns; i++)
		root_fns[i]();
	if (stack_bottom) {
		char *lo = &here < stack_bottom ? &here : stack_bottom;
		char *hi = &here < stack_bottom ? stack_bottom : &here;
		scan_range(lo, hi);
	}
	while (mark_sp)
		trace(mark_stack[--mark_sp]);
	/* sweep */
	free_list = ABSENT;
	for (i = 0; i < nchunks; i++)
		for (j = 0; j < chunks[i].n; j++) {
			L c = &chunks[i].cells[j];
			if (KIND(c) == K_FREE) {
				CAR(c) = free_list;
				free_list = c;
				freed++;
			} else if (!OBJ_GCMARK(c)) {
				finalize(c);
				KIND(c) = K_FREE;
				CAR(c) = free_list;
				free_list = c;
				freed++;
			} else
				OBJ_GCMARK(c) = 0;
		}
	cells_free = freed;
	live_after_gc = cells_total - freed;
	alloc_since_gc = 0;
	gc_count++;
	if (gc_stats < 0)
		gc_stats = getenv("CTIL_GC_STATS") != NULL;
	if (gc_stats)
		fprintf(stderr, "ctil: gc %lu: %zu live cells of %zu (%zu MiB)\n", gc_count, live_after_gc, cells_total,
			cells_total * sizeof(struct obj) >> 20);
}

void gc_collect(void)
{
	jmp_buf regs; /* spill callee-saved registers onto the stack */
	if (setjmp(regs) == 0)
		gc_collect_inner();
}

static long gc_stress = -1; /* CTIL_GC_STRESS=N: collect every N allocations */

L obj_new(int kind)
{
	L o;
	if (gc_stress < 0) {
		const char *e = getenv("CTIL_GC_STRESS");
		gc_stress = e ? atol(e) : 0;
	}
	if (gc_stress > 0 && gc_enabled && alloc_since_gc >= (size_t)gc_stress)
		gc_collect();
	/* when the free cells run out, collect only once twice the live data
	 * (and at least 2M cells) has been allocated since the last collection;
	 * otherwise grow the heap. The cost of a collection is then spread over
	 * that many allocations. */
	if (free_list == ABSENT) {
		size_t due = 2 * live_after_gc > 2000000 ? 2 * live_after_gc : 2000000;
		if (gc_enabled && alloc_since_gc >= due)
			gc_collect();
		while (free_list == ABSENT || cells_free < cells_total / 2)
			add_chunk();
	}
	o = free_list;
	free_list = CAR(o);
	cells_free--;
	alloc_since_gc++;
	memset(o, 0, sizeof *o);
	KIND(o) = (unsigned char)kind;
	return o;
}

L obj_clone(L o)
{
	L c = obj_new(KIND(o));
	unsigned char k = KIND(c);
	*c = *o;
	KIND(c) = k;
	OBJ_GCMARK(c) = 0;
	return c;
}

static L new_obj(int kind) { return obj_new(kind); }

L NIL, T;
L S_QUOTE, S_QUASI, S_UNQUOTE, S_UNQUOTE_SPLICING, S_FUNCTION, S_LAMBDA,
    S_OPTIONAL, S_REST, S_BODY, S_KEY, S_AUX, S_ALLOW_OTHER_KEYS, S_WHOLE,
    S_ENVIRONMENT, S_DECLARE;

L cons(L a, L d)
{
	L o = new_obj(K_CONS);
	CAR(o) = a;
	CDR(o) = d;
	if (ctil_cur_form != ABSENT) {
		OBJ_FILE(o) = OBJ_FILE(ctil_cur_form);
		OBJ_LINE(o) = OBJ_LINE(ctil_cur_form);
	}
	return o;
}

#define SMALL_MIN (-256)
#define SMALL_MAX 1023
static L small_ints[SMALL_MAX - SMALL_MIN + 1];

static void mark_small_ints(void)
{
	int i;
	for (i = 0; i <= SMALL_MAX - SMALL_MIN; i++)
		gc_mark(small_ints[i]);
}

L mk_int(iv v)
{
	L o;
	if (iv_fits_i64(v) && iv_to_i64(v) >= SMALL_MIN && iv_to_i64(v) <= SMALL_MAX) {
		int k = (int)iv_to_i64(v) - SMALL_MIN;
		if (small_ints[k] == ABSENT) {
			static int rooted;
			if (!rooted) {
				rooted = 1;
				gc_root_fn(mark_small_ints);
			}
			small_ints[k] = new_obj(K_INT);
			INT_IV(small_ints[k]) = v;
		}
		return small_ints[k];
	}
	o = new_obj(K_INT);
	INT_IV(o) = v;
	return o;
}

L mk_int64(int64_t v) { return mk_int(iv_from_i64(v)); }

L mk_flt(double v, int dbl)
{
	L o = new_obj(K_FLT);
	FLT_V(o) = v;
	FLT_DBL(o) = dbl;
	return o;
}

L mk_str(const char *p, size_t n)
{
	L o = new_obj(K_STR);
	STR_P(o) = malloc(n + 1);
	memcpy(STR_P(o), p, n);
	STR_P(o)[n] = 0;
	STR_N(o) = n;
	return o;
}

L mk_chr(int c)
{
	L o = new_obj(K_CHR);
	CHR_CODE(o) = c;
	return o;
}

L mk_vec(size_t n, L init)
{
	L o = new_obj(K_VEC);
	size_t i;
	VEC_P(o) = malloc((n ? n : 1) * sizeof(L));
	VEC_N(o) = n;
	for (i = 0; i < n; i++)
		VEC_P(o)[i] = init;
	return o;
}

/* ---- symbols -------------------------------------------------------------- */

static unsigned sym_count; /* every symbol, interned or not: stable ids */

static unsigned hash_name(const char *s, size_t n)
{
	unsigned h = 2166136261u;
	size_t i;
	for (i = 0; i < n; i++)
		h = (h ^ (unsigned char)s[i]) * 16777619u;
	return h;
}

static L new_symbol(const char *name)
{
	L s = new_obj(K_SYM);
	SYM_NAME(s) = name;
	SYM_VALUE(s) = ABSENT;
	SYM_FN(s) = ABSENT;
	SYM_PLIST(s) = NIL != ABSENT ? NIL : s;
	SYM_ID(s) = sym_count++;
	SYM_HOME(s) = NULL;
	return s;
}

/* ---- packages ------------------------------------------------------------ */

pkg *pkg_cl, *pkg_user, *pkg_kw;
static pkg *packages;
static int cl_sealed;

pkg *pkg_make(const char *name)
{
	pkg *p = calloc(1, sizeof *p);
	p->name = ctil_strdup(name, strlen(name));
	p->nicknames = NIL != ABSENT ? NIL : ABSENT;
	p->obj = new_obj(K_PKG);
	PKG_P(p->obj) = p;
	p->next = packages;
	packages = p;
	return p;
}

pkg *pkg_find(const char *name)
{
	pkg *p;
	for (p = packages; p; p = p->next) {
		L n;
		if (!strcmp(p->name, name))
			return p;
		for (n = p->nicknames; n != ABSENT && CONSP(n); n = CDR(n))
			if (!strcmp(STR_P(CAR(n)), name))
				return p;
	}
	return NULL;
}

static L tab_get(pkg *p, const char *name, size_t n)
{
	size_t mask, i;
	if (!p->cap)
		return ABSENT;
	mask = p->cap - 1;
	for (i = hash_name(name, n) & mask; p->tab[i] != ABSENT; i = (i + 1) & mask) {
		L s = p->tab[i];
		if (strlen(SYM_NAME(s)) == n && memcmp(SYM_NAME(s), name, n) == 0)
			return s;
	}
	return ABSENT;
}

static void tab_put(pkg *p, L sym)
{
	size_t mask, i;
	const char *nm = SYM_NAME(sym);
	if ((p->count + 1) * 2 > p->cap) {
		L *old = p->tab;
		size_t oc = p->cap, j;
		p->cap = p->cap ? p->cap * 2 : 1024;
		p->tab = calloc(p->cap, sizeof(L));
		p->count = 0;
		for (j = 0; j < oc; j++)
			if (old[j] != ABSENT)
				tab_put(p, old[j]);
		free(old);
	}
	mask = p->cap - 1;
	for (i = hash_name(nm, strlen(nm)) & mask; p->tab[i] != ABSENT; i = (i + 1) & mask)
		if (p->tab[i] == sym)
			return;
	p->tab[i] = sym;
	p->count++;
}

L pkg_find_symbol(pkg *p, const char *name, size_t n, int *status)
{
	L s = tab_get(p, name, n);
	int i;
	if (s != ABSENT) {
		*status = (SYM_FLAGS(s) & SF_EXTERNAL) && SYM_HOME(s) == p ? 2 : 1;
		if ((SYM_FLAGS(s) & SF_EXTERNAL) && SYM_HOME(s) != p)
			*status = 1; /* imported */
		return s;
	}
	for (i = 0; i < p->nuse; i++) {
		s = tab_get(p->use[i], name, n);
		if (s != ABSENT && (SYM_FLAGS(s) & SF_EXTERNAL)) {
			*status = 3;
			return s;
		}
	}
	*status = 0;
	return ABSENT;
}

L pkg_intern(pkg *p, const char *name, size_t n)
{
	int st;
	L s = pkg_find_symbol(p, name, n, &st);
	if (s != ABSENT)
		return s;
	if (p == pkg_kw && name[0] != ':') {
		char *buf = malloc(n + 2);
		L r;
		buf[0] = ':';
		memcpy(buf + 1, name, n);
		r = pkg_intern(p, buf, n + 1);
		free(buf);
		return r;
	}
	s = new_symbol(ctil_strdup(name, n));
	SYM_HOME(s) = p;
	tab_put(p, s);
	if (p == pkg_kw) {
		SYM_VALUE(s) = s;
		SYM_FLAGS(s) |= SF_CONST | SF_BOUND | SF_EXTERNAL;
	}
	/* COMMON-LISP: until it is sealed (after the prelude) everything is
	 * external; afterwards only ctil's %-prefixed builtins become so */
	if (p == pkg_cl && (!cl_sealed || name[0] == '%'))
		SYM_FLAGS(s) |= SF_EXTERNAL;
	return s;
}

/* keep exactly the standard names (and %-prefixed builtins) external */
void pkg_seal_cl(L names)
{
	size_t i;
	L n;
	for (i = 0; i < pkg_cl->cap; i++) {
		L sym = pkg_cl->tab[i];
		if (sym != ABSENT && SYM_HOME(sym) == pkg_cl && SYM_NAME(sym)[0] != '%')
			SYM_FLAGS(sym) &= ~SF_EXTERNAL;
	}
	for (n = names; CONSP(n); n = CDR(n)) {
		const char *nm = STR_P(CAR(n));
		SYM_FLAGS(pkg_intern(pkg_cl, nm, strlen(nm))) |= SF_EXTERNAL;
	}
	cl_sealed = 1;
}

void pkg_import(pkg *p, L sym)
{
	if (!SYM_HOME(sym))
		SYM_HOME(sym) = p;
	tab_put(p, sym);
}

void pkg_export(pkg *p, L sym)
{
	int st;
	const char *nm = SYM_NAME(sym);
	L present = pkg_find_symbol(p, nm, strlen(nm), &st);
	if (present == ABSENT || st == 3)
		pkg_import(p, sym);
	if (SYM_HOME(sym) == p || !SYM_HOME(sym))
		SYM_FLAGS(sym) |= SF_EXTERNAL;
	else {
		/* re-exporting an imported symbol: its external status lives on
		 * the symbol, which is shared */
		SYM_FLAGS(sym) |= SF_EXTERNAL;
	}
}

void pkg_use(pkg *p, pkg *u)
{
	int i;
	for (i = 0; i < p->nuse; i++)
		if (p->use[i] == u)
			return;
	if (p->nuse == p->usecap) {
		p->usecap = p->usecap ? p->usecap * 2 : 4;
		p->use = realloc(p->use, (size_t)p->usecap * sizeof *p->use);
	}
	p->use[p->nuse++] = u;
}

L pkg_all(void)
{
	L r = NIL;
	pkg *p;
	for (p = packages; p; p = p->next)
		r = cons(p->obj, r);
	return r;
}

static L S_PACKAGE = ABSENT;

pkg *cur_pkg(void)
{
	if (S_PACKAGE != ABSENT && (SYM_FLAGS(S_PACKAGE) & SF_BOUND) && SYM_VALUE(S_PACKAGE) != ABSENT &&
	    KIND(SYM_VALUE(S_PACKAGE)) == K_PKG)
		return PKG_P(SYM_VALUE(S_PACKAGE));
	return pkg_user ? pkg_user : pkg_cl;
}

pkg *pkg_designator(L x, L form)
{
	pkg *p;
	const char *n;
	if (KIND(x) == K_PKG)
		return PKG_P(x);
	if (STRP(x))
		n = STR_P(x);
	else if (SYMBOLP(x))
		n = SYM_NAME(x)[0] == ':' ? SYM_NAME(x) + 1 : SYM_NAME(x);
	else
		ctil_error(form, "not a package designator");
	p = pkg_find(n);
	if (!p)
		ctil_error(form, "no package named %s", n);
	return p;
}

L sym_in(const char *pkgname, const char *name)
{
	pkg *p = pkg_find(pkgname);
	int st;
	if (!p)
		return ABSENT;
	return pkg_find_symbol(p, name, strlen(name), &st);
}

L intern_n(const char *name, size_t n)
{
	if (n && name[0] == ':')
		return pkg_intern(pkg_kw, name, n);
	return pkg_intern(pkg_cl, name, n);
}

L intern(const char *name) { return intern_n(name, strlen(name)); }

static L symtab_mark_all(void)
{
	pkg *p;
	size_t i;
	for (p = packages; p; p = p->next) {
		gc_mark(p->obj);
		gc_mark(p->nicknames);
		for (i = 0; i < p->cap; i++)
			if (p->tab[i] != ABSENT)
				gc_mark(p->tab[i]);
	}
	gc_mark(ctil_cur_form);
	return NIL;
}

L make_symbol(const char *name)
{
	size_t n = strlen(name);
	char *copy = malloc(n + 1);
	L s;
	memcpy(copy, name, n + 1);
	s = new_symbol(copy);
	SYM_FLAGS(s) |= SF_UNINTERNED;
	SYM_PLIST(s) = NIL;
	return s;
}

int is_keyword(L x) { return KIND(x) == K_SYM && SYM_NAME(x)[0] == ':'; }

L mk_prim(const char *name, prim_fn fn, int min, int max)
{
	L o = new_obj(K_PRIM);
	PRIM_NAME(o) = name;
	PRIM_FN(o) = fn;
	PRIM_MIN(o) = min;
	PRIM_MAX(o) = max;
	return o;
}

void defprim(const char *name, prim_fn fn, int min, int max)
{
	L s = intern(name);
	SYM_FN(s) = mk_prim(SYM_NAME(s), fn, min, max);
	SYM_FLAGS(s) |= SF_FBOUND;
}

/* ---- lists ---------------------------------------------------------------- */

L car(L x)
{
	if (x == NIL)
		return NIL;
	if (!CONSP(x))
		ctil_error(x, "CAR of non-list");
	return CAR(x);
}

L cdr(L x)
{
	if (x == NIL)
		return NIL;
	if (!CONSP(x))
		ctil_error(x, "CDR of non-list");
	return CDR(x);
}

L nth(int n, L x)
{
	while (n-- > 0)
		x = cdr(x);
	return car(x);
}

L list1(L a) { return cons(a, NIL); }
L list2(L a, L b) { return cons(a, list1(b)); }
L list3(L a, L b, L c) { return cons(a, list2(b, c)); }
L list4(L a, L b, L c, L d) { return cons(a, list3(b, c, d)); }

int list_length(L x)
{
	int n = 0;
	while (CONSP(x)) {
		n++;
		x = CDR(x);
	}
	return x == NIL ? n : -1;
}

L nreverse(L x)
{
	L r = NIL;
	while (CONSP(x)) {
		L n = CDR(x);
		CDR(x) = r;
		r = x;
		x = n;
	}
	return r;
}

L append2(L a, L b)
{
	L head = NIL, tail = NIL;
	if (a == NIL)
		return b;
	for (; CONSP(a); a = CDR(a)) {
		L c = cons(CAR(a), NIL);
		if (tail == NIL)
			head = c;
		else
			CDR(tail) = c;
		tail = c;
	}
	CDR(tail) = b;
	return head;
}

/* ---- files and errors ------------------------------------------------------ */

static const char *files[4096];
static int nfiles = 1; /* 0 = unknown */

int ctil_add_file(const char *path)
{
	if (nfiles >= 4096)
		return 0;
	files[nfiles] = ctil_strdup(path, strlen(path));
	return nfiles++;
}

const char *ctil_file_name(int id) { return id > 0 && id < nfiles ? files[id] : "?"; }

jmp_buf *ctil_err_jmp;
char ctil_err_msg[1024];
L ctil_cur_form = ABSENT;

void ctil_error(L form, const char *fmt, ...)
{
	va_list ap;
	int n = 0;
	L where = form != ABSENT && OBJ_LINE(form) ? form : ctil_cur_form;
	if (where != ABSENT && OBJ_LINE(where))
		n = snprintf(ctil_err_msg, sizeof ctil_err_msg, "%s:%u: ", ctil_file_name(OBJ_FILE(where)),
			     OBJ_LINE(where));
	va_start(ap, fmt);
	vsnprintf(ctil_err_msg + n, sizeof ctil_err_msg - (size_t)n, fmt, ap);
	va_end(ap);
	if (form != ABSENT && (KIND(form) != K_CONS || CAR(form) != ABSENT)) {
		char *s = print_to_string(form, 1);
		size_t len = strlen(ctil_err_msg);
		snprintf(ctil_err_msg + len, sizeof ctil_err_msg - len, ": %.300s", s);
	}
	if (ctil_err_jmp)
		longjmp(*ctil_err_jmp, 1);
	fprintf(stderr, "ctil: %s\n", ctil_err_msg);
	exit(1);
}

/* ---- initialisation of the base symbols ------------------------------------ */

void lisp_init_symbols(void);
void lisp_init_symbols(void)
{
	pkg_cl = pkg_make("COMMON-LISP");
	pkg_kw = pkg_make("KEYWORD");
	NIL = intern("NIL");
	SYM_PLIST(NIL) = NIL;
	SYM_VALUE(NIL) = NIL;
	SYM_FLAGS(NIL) |= SF_CONST | SF_BOUND;
	T = intern("T");
	SYM_PLIST(T) = NIL;
	SYM_VALUE(T) = T;
	SYM_FLAGS(T) |= SF_CONST | SF_BOUND;
	S_QUOTE = intern("QUOTE");
	S_QUASI = intern("QUASIQUOTE");
	S_UNQUOTE = intern("UNQUOTE");
	S_UNQUOTE_SPLICING = intern("UNQUOTE-SPLICING");
	S_FUNCTION = intern("FUNCTION");
	S_LAMBDA = intern("LAMBDA");
	S_OPTIONAL = intern("&OPTIONAL");
	S_REST = intern("&REST");
	S_BODY = intern("&BODY");
	S_KEY = intern("&KEY");
	S_AUX = intern("&AUX");
	S_ALLOW_OTHER_KEYS = intern("&ALLOW-OTHER-KEYS");
	S_WHOLE = intern("&WHOLE");
	S_ENVIRONMENT = intern("&ENVIRONMENT");
	S_DECLARE = intern("DECLARE");
	pkg_cl->nicknames = cons(mk_str("CL", 2), NIL);
	pkg_kw->nicknames = NIL;
	pkg_user = pkg_make("COMMON-LISP-USER");
	pkg_user->nicknames = cons(mk_str("CL-USER", 7), NIL);
	pkg_use(pkg_user, pkg_cl);
	S_PACKAGE = intern("*PACKAGE*");
	SYM_FLAGS(S_PACKAGE) |= SF_SPECIAL | SF_BOUND;
	SYM_VALUE(S_PACKAGE) = pkg_cl->obj; /* the prelude loads into CL */
}
