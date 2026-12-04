/* ctil - xspe compiler: Common Lisp machine description -> C99.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compile-time object model. Everything here exists only while ctil runs;
 * nothing of it reaches the emulator binary. Memory is an arena that is
 * never freed (ctil is a short-lived build tool).
 */
#ifndef CTIL_LISP_H
#define CTIL_LISP_H

#include <setjmp.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

/* ---- fixed-width (512-bit) two's complement integers (portable C99) ---- */

#define IV_WORDS 8
typedef struct {
	uint64_t w[IV_WORDS]; /* little-endian words */
} iv;

iv iv_from_i64(int64_t v);
iv iv_from_u64(uint64_t v);
int iv_sign(iv a); /* -1, 0, 1 */
int iv_negp(iv a);
int iv_cmp(iv a, iv b);
int iv_eq(iv a, iv b);
int iv_fits_i64(iv a);
int iv_fits_u64(iv a);
int64_t iv_to_i64(iv a);
uint64_t iv_lo(iv a); /* low 64 bits */
iv iv_neg(iv a, int *ovf);
iv iv_add(iv a, iv b, int *ovf);
iv iv_sub(iv a, iv b, int *ovf);
iv iv_mul(iv a, iv b, int *ovf);
/* floor = 0: truncate toward zero; floor = 1: toward -inf (CL floor) */
iv iv_div(iv a, iv b, int floor, iv *rem, int *ovf);
iv iv_and(iv a, iv b);
iv iv_or(iv a, iv b);
iv iv_xor(iv a, iv b);
iv iv_not(iv a);
iv iv_shl(iv a, int n, int *ovf); /* n >= 0 */
iv iv_sar(iv a, int n);           /* n >= 0 */
int iv_bit(iv a, int n);
/* CL integer-length: bits needed excluding sign */
int iv_length(iv a);
int iv_logcount(iv a);
/* write in radix 2..36 into buf (>= 270 bytes) */
char *iv_to_str(iv a, int radix, char *buf);
double iv_to_double(iv a);

/* ---- objects ---------------------------------------------------------- */

enum kind {
	K_CONS,
	K_SYM,
	K_INT,
	K_FLT,  /* single or double, see u.f.dbl */
	K_STR,
	K_CHR,
	K_PRIM, /* builtin function */
	K_FN,   /* interpreted closure or macro */
	K_VEC,  /* simple-vector */
	K_STRUCT, /* compile-time defstruct instance */
	K_HASH,   /* hash table (eq/eql/equal) */
	K_STREAM, /* string or file stream */
	K_PKG,    /* package */
	K_FREE = 255 /* a free GC cell */
};

typedef struct obj *L;
typedef L (*prim_fn)(L args, L form);
typedef struct pkg pkg;

/* symbol flags */
#define SF_SPECIAL 1u  /* defvar / defparameter */
#define SF_CONST 2u    /* defconstant, keywords, nil, t */
#define SF_BOUND 4u
#define SF_FBOUND 8u
#define SF_MACRO 16u   /* fn is a macro function */
#define SF_SPECOP 32u  /* special operator handled by eval */
#define SF_UNINTERNED 64u /* name is malloc'd, freed with the symbol */
#define SF_EXTERNAL 128u  /* external in its home package */
#define SF_NATIVE 256u    /* the evaluator calls a C version of the Lisp function it names (%NATIVE-EVAL) */

struct obj {
	unsigned char kind;
	unsigned char gcmark;
	unsigned short file; /* source position of conses made by the reader */
	unsigned line;
	union {
		struct {
			L car, cdr;
		} c;
		struct {
			const char *name;
			L value;
			L fn;
			L plist;
			unsigned flags;
			unsigned id; /* stable order for emission */
			pkg *home;   /* NULL: uninterned */
		} s;
		iv i;
		struct {
			double v;
			int dbl;
		} f;
		struct {
			char *p;
			size_t n;
		} str;
		int ch;
		struct {
			const char *name;
			prim_fn fn;
			int min, max; /* max < 0: &rest */
		} prim;
		struct {
			L name;
			L params; /* lambda list */
			L body;
			L env;   /* lexical environment, see eval.c */
			L fenv;  /* lexical function environment */
			L pkg;   /* *PACKAGE* where it was defined: macros in the body
				  * expand there, as if compiled with its file */
		} fn;
		struct {
			L *p;
			size_t n;
		} vec;
		struct {
			L type; /* symbol naming the defstruct */
			L *slots;
			size_t n;
		} st;
		struct {
			L *keys, *vals;
			size_t cap, count, tombs; /* tombs: removed slots, still probed */
			int test; /* 0 eq, 1 eql, 2 equal, 3 equalp */
		} h;
		struct {
			pkg *p;
		} pk;
		struct {
			FILE *f;      /* NULL: string stream */
			char *buf;    /* string stream contents */
			size_t n, cap, pos;
			int input;
		} sm;
	} u;
};

/* No object: what a lookup that found nothing returns, a slot never set. Not NIL, which is an object (the
 * empty list, false): with handles, NIL is the word 0 and ABSENT a handle of its own. */
#define ABSENT ((L)0)

/* Every field of an object is read and written through these, so that where an object's fields live (one
 * struct per object now, one array per field and kind later) is this block alone. Each is an lvalue. */
#define KIND(o) ((o)->kind)
#define OBJ_GCMARK(o) ((o)->gcmark)
#define OBJ_FILE(o) ((o)->file)
#define OBJ_LINE(o) ((o)->line)
#define CAR(x) ((x)->u.c.car)
#define CDR(x) ((x)->u.c.cdr)
#define SYM_NAME(o) ((o)->u.s.name)
#define SYM_VALUE(o) ((o)->u.s.value)
#define SYM_FN(o) ((o)->u.s.fn)
#define SYM_PLIST(o) ((o)->u.s.plist)
#define SYM_FLAGS(o) ((o)->u.s.flags)
#define SYM_ID(o) ((o)->u.s.id)
#define SYM_HOME(o) ((o)->u.s.home)
#define INT_IV(o) ((o)->u.i)
#define FLT_V(o) ((o)->u.f.v)
#define FLT_DBL(o) ((o)->u.f.dbl)
#define STR_P(o) ((o)->u.str.p)
#define STR_N(o) ((o)->u.str.n)
#define CHR_CODE(o) ((o)->u.ch)
#define PRIM_NAME(o) ((o)->u.prim.name)
#define PRIM_FN(o) ((o)->u.prim.fn)
#define PRIM_MIN(o) ((o)->u.prim.min)
#define PRIM_MAX(o) ((o)->u.prim.max)
#define FN_NAME(o) ((o)->u.fn.name)
#define FN_PARAMS(o) ((o)->u.fn.params)
#define FN_BODY(o) ((o)->u.fn.body)
#define FN_ENV(o) ((o)->u.fn.env)
#define FN_FENV(o) ((o)->u.fn.fenv)
#define FN_PKG(o) ((o)->u.fn.pkg)
#define VEC_P(o) ((o)->u.vec.p)
#define VEC_N(o) ((o)->u.vec.n)
#define STRUCT_TYPE(o) ((o)->u.st.type)
#define STRUCT_SLOTS(o) ((o)->u.st.slots)
#define STRUCT_N(o) ((o)->u.st.n)
#define HASH_KEYS(o) ((o)->u.h.keys)
#define HASH_VALS(o) ((o)->u.h.vals)
#define HASH_CAP(o) ((o)->u.h.cap)
#define HASH_COUNT(o) ((o)->u.h.count)
#define HASH_TOMBS(o) ((o)->u.h.tombs)
#define HASH_TEST(o) ((o)->u.h.test)
#define PKG_P(o) ((o)->u.pk.p)
#define STREAM_F(o) ((o)->u.sm.f)
#define STREAM_BUF(o) ((o)->u.sm.buf)
#define STREAM_N(o) ((o)->u.sm.n)
#define STREAM_CAP(o) ((o)->u.sm.cap)
#define STREAM_POS(o) ((o)->u.sm.pos)
#define STREAM_INPUT(o) ((o)->u.sm.input)

extern L NIL, T;
/* frequently used symbols */
extern L S_QUOTE, S_QUASI, S_UNQUOTE, S_UNQUOTE_SPLICING, S_FUNCTION,
    S_LAMBDA, S_OPTIONAL, S_REST, S_BODY, S_KEY, S_AUX, S_ALLOW_OTHER_KEYS,
    S_WHOLE, S_ENVIRONMENT, S_DECLARE;

/* ---- allocation and garbage collection ------------------------------------ */

/* Every Lisp object is a cell of a garbage-collected heap. Roots: the symbol
 * table, registered static variables and root functions, and a conservative
 * scan of the C stack and registers (the evaluator keeps objects in C
 * locals). Variable-size parts (strings, vectors, slots, hash arrays) are
 * malloc'd and freed with their cell. ctil_alloc is a never-freed arena for
 * C-side data (lowering) and must not hold the only reference to a cell. */
L obj_new(int kind);
L obj_clone(L o);                 /* shallow copy of a cell (K_FN only) */

/* The evaluator's stack: the conses an evaluation needs only while it runs (a call's argument
 * list, the bindings of a lambda list, LET and MULTIPLE-VALUE-BIND, the entries of BLOCK and
 * TAGBODY) come from it and go back when their form returns or is left, so they cost the garbage
 * collector nothing. A form keeps estk_top before it pushes and gives back to it (estk_release) at
 * its end; a non-local exit gives back to its target frame's mark. Whatever could keep one of them
 * past that copies it to the heap first (estk_copy): a closure's environment, a &rest list, LIST,
 * VALUES. The collector stops ctil if a heap object or a root holds one. */
extern struct obj *estk, *estk_top, *estk_end;
void estk_full(void);
/* under AddressSanitizer the conses given back are poisoned, so that a read of one is reported
 * where it happens */
#if defined(__SANITIZE_ADDRESS__)
#define CTIL_ASAN 1
#elif defined(__has_feature)
#if __has_feature(address_sanitizer)
#define CTIL_ASAN 1
#endif
#endif
#ifdef CTIL_ASAN
#include <sanitizer/asan_interface.h>
#endif
/* the conses pushed since MARK go back */
static inline void estk_release(L mark)
{
#ifdef CTIL_ASAN
	if (estk_top > mark)
		ASAN_POISON_MEMORY_REGION(mark, (size_t)(estk_top - mark) * sizeof *mark);
#endif
	estk_top = mark;
}
static inline int in_estk(L x)
{
	return (uintptr_t)x - (uintptr_t)estk < (uintptr_t)estk_end - (uintptr_t)estk;
}
static inline L estk_cons(L a, L d)
{
	L c;
	if (estk_top == estk_end)
		estk_full();
	c = estk_top++;
#ifdef CTIL_ASAN
	ASAN_UNPOISON_MEMORY_REGION(c, sizeof *c);
#endif
	KIND(c) = K_CONS;
	OBJ_GCMARK(c) = 0;
	OBJ_FILE(c) = 0;
	OBJ_LINE(c) = 0;
	CAR(c) = a;
	CDR(c) = d;
	return c;
}
L estk_copy(L x); /* X with every cons of the evaluator's stack it reaches copied to the heap */
void gc_init(void *stack_bottom);
void gc_root(L *p);               /* a static variable holding an object */
void gc_root_fn(void (*fn)(void)); /* called at mark time; uses gc_mark */
void gc_pre_fn(void (*fn)(void));  /* called before each collection (caches) */
void gc_mark(L o);
void gc_collect(void);
extern int gc_enabled;

void *ctil_alloc(size_t n);
char *ctil_strdup(const char *s, size_t n);

L cons(L a, L d);
L mk_int(iv v);
L mk_int64(int64_t v);
L mk_flt(double v, int dbl);
L mk_str(const char *p, size_t n);
L mk_chr(int c);
L mk_vec(size_t n, L init);
/* C-side interning: a name starting with ':' is a keyword, any other name a
 * COMMON-LISP symbol (ctil's own builtins live there) */
L intern(const char *name);          /* name is already in canonical case */
L intern_n(const char *name, size_t n);

/* ---- packages ---------------------------------------------------------- */

struct pkg {
	L obj;        /* the K_PKG object */
	char *name;
	L nicknames;  /* list of strings */
	L *tab;       /* present symbols, by name */
	size_t cap, count;
	pkg **use;
	int nuse, usecap;
	pkg *next;
};

extern pkg *pkg_cl, *pkg_user, *pkg_kw;
pkg *pkg_make(const char *name);
pkg *pkg_find(const char *name);       /* by name or nickname */
pkg *pkg_designator(L x, L form);      /* package, string or symbol */
pkg *cur_pkg(void);                    /* the value of *PACKAGE* */
/* status: 0 none, 1 internal, 2 external, 3 inherited */
L pkg_find_symbol(pkg *p, const char *name, size_t n, int *status);
L pkg_intern(pkg *p, const char *name, size_t n);
void pkg_import(pkg *p, L sym);
void pkg_export(pkg *p, L sym);
void pkg_use(pkg *p, pkg *u);
L pkg_all(void);                        /* list of package objects */
void pkg_seal_cl(L names);             /* strings: COMMON-LISP's external names */
L sym_in(const char *pkgname, const char *name); /* existing symbol or NULL */
L make_symbol(const char *name);     /* uninterned (gensym) */
L mk_prim(const char *name, prim_fn fn, int min, int max);
void defprim(const char *name, prim_fn fn, int min, int max);

#define CONSP(x) (KIND(x) == K_CONS)
#define SYMBOLP(x) (KIND(x) == K_SYM)
#define INTP(x) (KIND(x) == K_INT)
#define STRP(x) (KIND(x) == K_STR)
#define LISTP(x) ((x) == NIL || CONSP(x))

L car(L x);
L cdr(L x);
L nth(int n, L x);
L list1(L a);
L list2(L a, L b);
L list3(L a, L b, L c);
L list4(L a, L b, L c, L d);
int list_length(L x); /* -1 if not a proper list */
L nreverse(L x);
L append2(L a, L b);
int is_keyword(L x);

/* ---- source files & errors ---------------------------------------------- */

int ctil_add_file(const char *path);
const char *ctil_file_name(int id);

extern jmp_buf *ctil_err_jmp;
extern char ctil_err_msg[1024];
/* raise an error with a position taken from form (may be NULL) */
void ctil_error(L form, const char *fmt, ...)
#if defined(__GNUC__)
    __attribute__((noreturn, format(printf, 2, 3)))
#endif
    ;
extern L ctil_cur_form; /* innermost form with a source position */

/* ---- reader / printer --------------------------------------------------- */

typedef struct reader {
	const char *p, *end;
	const char *base;
	int file;
	unsigned line;
	int suppress; /* *READ-SUPPRESS*: skipping a #+/#- form */
	L labels;     /* #n= labels of the form: an EQL table n -> object (the table while it is read), or NIL */
} reader;

void reader_init(reader *r, const char *text, size_t n, int file);
/* returns 0 at end of input, 1 with *out set */
int read_form(reader *r, L *out);
/* reads a whole file; returns list of forms */
L read_file(const char *path);
L read_from_string(const char *s, size_t n, size_t *consumed);

/* features for #+ / #- */
void add_feature(const char *kw);

void prin1(FILE *f, L x);
void princ(FILE *f, L x);
/* to an allocated string */
char *print_to_string(L x, int escape);
char *print_lisp(L x, int escape); /* the same for PRIN1, PRINC and FORMAT: *PRINT-READABLY* */

/* ---- hash tables, equality, streams (builtin.c) ------------------------- */

L mk_hash(int test);
L hash_get(L h, L key, int *found);
void hash_put(L h, L key, L val);
int hash_rem(L h, L key);
int eql(L a, L b);
int equal(L a, L b);
L mk_string_stream(int input, const char *s, size_t n);
void stream_write(L s, const char *p, size_t n);
L stream_string(L s); /* string output stream contents */
void builtins_init(void);
void sat_init(void); /* sat.c: the AIG and CDCL primitives */
void mca_init(void); /* mca.c: the x86 block/DAG MCA cost primitives */
void feg_init(void); /* feg.c: the flat-array C e-graph primitives */
void fuse_init(void); /* fuse.c: DAG fusion cover, ranges, and demanded bits */
void rules_init(void); /* rules.c: Ruler-style rule inference primitives */
void poly_init(void); /* poly.c: exact modular polynomial identity prover mod 2^w */
void holes_init(void); /* holes.c: constant-hole templates, GF(2) affine, snippet DB */
void stoke_init(void); /* stoke.c: STOKE MCMC superoptimizer (CPU + Vulkan GPU) */
void worker_init(void); /* worker.c: worker processes for a search on all cores */
void worker_fail(const char *msg); /* in a worker: send MSG to ctil and end; else nothing */
L std_output(void);

/* ---- evaluator ----------------------------------------------------------- */

void eval_init(void);
L eval(L form, L env, L fenv);
L eval_toplevel(L form);
L eval_null_env(L form);
L apply_fn(L fn, L args);
/* the C versions of a few prelude functions the evaluator runs instead of their Lisp
 * definitions, which the lowering keeps using (builtin.c's natives) */
typedef L (*native_fn)(L fn, L args, L form);
native_fn native_of(L fn, int *values);
L hash_tomb(void);
/* egraph.c's */
L eg_native_find(L fn, L args, L form);
L eg_native_canon(L fn, L args, L form);
L eg_native_classes(L fn, L args, L form);
L eg_native_class_nodes(L fn, L args, L form);
L eg_native_const(L fn, L args, L form);
L eg_native_static_p(L fn, L args, L form);
L eg_native_uwidth(L fn, L args, L form);
L eg_native_node_static_p(L fn, L args, L form);
L eg_native_add_node(L fn, L args, L form);
L eg_native_add(L fn, L args, L form);
L eg_native_union(L fn, L args, L form);
L eg_native_rebuild(L fn, L args, L form);
L eg_native_best_terms(L fn, L args, L form);
L eg_native_term(L fn, L args, L form);
L eg_native_op_classes(L fn, L args, L form);
L eg_native_ematch(L fn, L args, L form);
L eg_native_tmatch(L fn, L args, L form);
/* synth.c's */
L synth_native_enumerate(L fn, L args, L form);
/* blast.c's: src/isel/prove.lisp's bit vectors and AIG gates */
L blast_native_aig_and(L fn, L args, L form);
L blast_native_aig_or(L fn, L args, L form);
L blast_native_aig_xor(L fn, L args, L form);
L blast_native_aig_mux(L fn, L args, L form);
L blast_native_bit(L fn, L args, L form);
L blast_native_const(L fn, L args, L form);
L blast_native_trim(L fn, L args, L form);
L blast_native_before(L fn, L args, L form);
L blast_native_unsigned(L fn, L args, L form);
L blast_native_input(L fn, L args, L form);
L blast_native_low(L fn, L args, L form);
L blast_native_sext(L fn, L args, L form);
L blast_native_not(L fn, L args, L form);
L blast_native_logic(L fn, L args, L form);
L blast_native_add(L fn, L args, L form);
L blast_native_neg(L fn, L args, L form);
L blast_native_sub(L fn, L args, L form);
L blast_native_mul(L fn, L args, L form);
L blast_native_mux(L fn, L args, L form);
L blast_native_eq(L fn, L args, L form);
L blast_native_lt(L fn, L args, L form);
L blast_native_zerop(L fn, L args, L form);
L blast_native_shl_const(L fn, L args, L form);
L blast_native_shr_const(L fn, L args, L form);
L blast_native_shl_var(L fn, L args, L form);
L blast_native_shr_var(L fn, L args, L form);
L blast_native_integer_length(L fn, L args, L form);
L blast_native_logcount(L fn, L args, L form);
L blast_native_lits_equal(L fn, L args, L form);
/* sat.c's graph, for blast.c */
int sat_lit_ok(int64_t v);
uint32_t sat_input(void);
uint32_t sat_and(uint32_t a, uint32_t b);
uint32_t sat_or(uint32_t a, uint32_t b);
uint32_t sat_xor(uint32_t a, uint32_t b);
uint32_t sat_mux(uint32_t s, uint32_t t, uint32_t e);
/* special bindings from C */
size_t special_mark(void);
void special_bind(L sym, L val);
void special_unbind_to(size_t mark);
L apply_lisp(L fn, L args);
L macroexpand_1(L form, L fenv, int *expanded);
L macroexpand(L form, L fenv);
L macro_key(L fenv);
int macro_key_eq(L key, L fenv);
void load_file(const char *path);
L parse_body(L body, L *decls, L *doc);
L fn_name_sym(L name); /* NAME or (SETF NAME) -> symbol */
extern L code_pkg;     /* package of the code being run or lowered (ABSENT: *PACKAGE*) */
L call_values(L list); /* set multiple values, return primary */
extern int mv_set;
extern L mv_list;
L qq_expand_eval(L x, L env, L fenv, int depth);
int truthy(L x);
#define BOOL(c) ((c) ? T : NIL)

/* emission hooks (lower.c) */
void lower_init(void);
void lower_note_toplevel(L form);

#endif
