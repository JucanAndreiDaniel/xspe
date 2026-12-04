/* prin1 / princ in the style of a standard CL printer (*print-case* :upcase).
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#include "lisp.h"

#include <ctype.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
	char *p;
	size_t n, cap;
} sbuf;

static void sb_putn(sbuf *b, const char *s, size_t n)
{
	if (b->n + n + 1 > b->cap) {
		b->cap = (b->n + n + 1) * 2;
		b->p = realloc(b->p, b->cap);
	}
	memcpy(b->p + b->n, s, n);
	b->n += n;
	b->p[b->n] = 0;
}

static void sb_puts(sbuf *b, const char *s) { sb_putn(b, s, strlen(s)); }
static void sb_putc(sbuf *b, char c) { sb_putn(b, &c, 1); }

static int sym_needs_bars(const char *s)
{
	const char *p = s;
	if (!*s)
		return 1;
	if (*p == ':')
		p++;
	for (; *p; p++) {
		unsigned char c = (unsigned char)*p;
		if (islower(c) || isspace(c) || strchr("()'\"`,;|\\#", c))
			return 1;
	}
	/* would read back as a number? */
	{
		const char *q = s;
		int digits = 0, other = 0;
		if (*q == '+' || *q == '-')
			q++;
		for (; *q; q++) {
			if (isdigit((unsigned char)*q))
				digits++;
			else if (*q != '.')
				other++;
		}
		if (digits && !other)
			return 1;
		if (!strcmp(s, "."))
			return 1;
	}
	return 0;
}

static void fmt_float(sbuf *b, double v, int dbl)
{
	char tmp[64], dig[32], out[96];
	int prec, ex, nd = 0, i, o = 0;
	const char *p;
	if (isnan(v) || isinf(v)) {
		sb_puts(b, isnan(v) ? "#<NaN>" : v > 0 ? "#<+Inf>" : "#<-Inf>");
		return;
	}
	for (prec = 1; prec <= 17; prec++) {
		snprintf(tmp, sizeof tmp, "%.*e", prec - 1, v);
		if (dbl ? strtod(tmp, NULL) == v : strtof(tmp, NULL) == (float)v)
			break;
	}
	p = tmp;
	if (*p == '-') {
		out[o++] = '-';
		p++;
	}
	for (; *p && *p != 'e'; p++)
		if (isdigit((unsigned char)*p))
			dig[nd++] = *p;
	ex = atoi(p + 1);
	while (nd > 1 && dig[nd - 1] == '0')
		nd--;
	dig[nd] = 0;
	if (v == 0)
		ex = 0;
	if (ex >= -3 && ex < 7) {
		if (ex < 0) {
			out[o++] = '0';
			out[o++] = '.';
			for (i = -1; i > ex; i--)
				out[o++] = '0';
			for (i = 0; i < nd; i++)
				out[o++] = dig[i];
		} else {
			for (i = 0; i <= ex; i++)
				out[o++] = i < nd ? dig[i] : '0';
			out[o++] = '.';
			if (nd > ex + 1)
				for (i = ex + 1; i < nd; i++)
					out[o++] = dig[i];
			else
				out[o++] = '0';
		}
		out[o] = 0;
		sb_puts(b, out);
		if (dbl)
			sb_puts(b, "d0");
		return;
	}
	out[o++] = dig[0];
	out[o++] = '.';
	if (nd > 1)
		for (i = 1; i < nd; i++)
			out[o++] = dig[i];
	else
		out[o++] = '0';
	o += sprintf(out + o, "%c%d", dbl ? 'd' : 'e', ex);
	sb_puts(b, out);
}

/* ---- *PRINT-CIRCLE* (CLHS 22.1.3.x): an object that the printed object holds more than once (a cons,
 * a vector, a struct, a string, an uninterned symbol) gets a label, #n= where it is printed first and #n#
 * at each other place. A first pass counts the places; the table keys an object to 0 (one place), -1
 * (more places, no label yet) or its label n. ---- */

typedef struct {
	L *key;
	int *val;
	size_t cap, n;
	int next; /* the last label given */
} ctab;

static ctab circ;
static int circ_on;

static int circ_kind(L x)
{
	switch (KIND(x)) {
	case K_CONS:
	case K_VEC:
	case K_STRUCT:
	case K_STR:
		return 1;
	case K_SYM:
		return !SYM_HOME(x);
	default:
		return 0;
	}
}

static size_t circ_slot(L x)
{
	size_t i = (size_t)(((uintptr_t)x >> 4) * 0x9E3779B97F4A7C15ull) & (circ.cap - 1);
	while (circ.key[i] && circ.key[i] != x)
		i = (i + 1) & (circ.cap - 1);
	return i;
}

static int *circ_find(L x)
{
	size_t i;
	if (!circ.n)
		return NULL;
	i = circ_slot(x);
	return circ.key[i] ? &circ.val[i] : NULL;
}

static void circ_add(L x)
{
	size_t i;
	if ((circ.n + 1) * 2 > circ.cap) {
		ctab old = circ;
		size_t j;
		circ.cap = old.cap ? old.cap * 2 : 1024;
		circ.key = calloc(circ.cap, sizeof *circ.key);
		circ.val = calloc(circ.cap, sizeof *circ.val);
		if (!circ.key || !circ.val)
			ctil_error(ABSENT, "*print-circle*: out of memory");
		circ.n = 0;
		for (j = 0; j < old.cap; j++)
			if (old.key[j]) {
				i = circ_slot(old.key[j]);
				circ.key[i] = old.key[j];
				circ.val[i] = old.val[j];
				circ.n++;
			}
		free(old.key);
		free(old.val);
	}
	i = circ_slot(x);
	circ.key[i] = x;
	circ.val[i] = 0;
	circ.n++;
}

/* the first pass: each place of an object that can be labelled */
static void circ_scan(L x)
{
	while (circ_kind(x)) {
		int *v = circ_find(x);
		size_t i;
		if (v) {
			*v = -1;
			return;
		}
		circ_add(x);
		switch (KIND(x)) {
		case K_CONS:
			circ_scan(CAR(x));
			x = CDR(x);
			continue;
		case K_VEC:
			for (i = 0; i < VEC_N(x); i++)
				circ_scan(VEC_P(x)[i]);
			return;
		case K_STRUCT:
			for (i = 0; i < STRUCT_N(x); i++)
				circ_scan(STRUCT_SLOTS(x)[i]);
			return;
		default:
			return;
		}
	}
}

/* whether x is printed as a label (a place of an object held more than once) */
static int circ_shared(L x)
{
	int *v;
	return circ_on && circ_kind(x) && (v = circ_find(x)) && *v != 0;
}

/* ---- *PRINT-READABLY* (CLHS 22.1.3.x, the PRINT-NOT-READABLE error): an error for an object whose
 * printed form the reader does not give back. A hash table and a stream print nothing; a struct, a
 * function, a package, a NaN and an infinity print a form that ctil does not read. (An uninterned
 * symbol comes back as another symbol of the same name.) ---- */

static int readably;

static void not_readable(const char *what, const char *name)
{
	readably = 0;
	ctil_error(ABSENT, "*print-readably*: %s%s has no printed form that ctil reads back", what, name);
}

static void pr(sbuf *b, L x, int esc);

static void pr_obj(sbuf *b, L x, int esc)
{
	char tmp[600];
	if (readably)
		switch (KIND(x)) {
		case K_FLT:
			if (isnan(FLT_V(x)) || isinf(FLT_V(x)))
				not_readable(isnan(FLT_V(x)) ? "a NaN" : "an infinity", "");
			break;
		case K_PKG:
			not_readable("the package ", PKG_P(x)->name);
			break;
		case K_PRIM:
			not_readable("the function ", PRIM_NAME(x));
			break;
		case K_FN:
			not_readable("a function", "");
			break;
		case K_STRUCT:
			not_readable("a struct of type ", SYM_NAME(STRUCT_TYPE(x)));
			break;
		case K_HASH:
			not_readable("a hash table", "");
			break;
		case K_STREAM:
			not_readable("a stream", "");
			break;
		default:
			break;
		}
	switch (KIND(x)) {
	case K_SYM:
		if (!esc) {
			const char *n = SYM_NAME(x);
			sb_puts(b, n[0] == ':' && n[1] ? n + 1 : n);
			break;
		}
		if (!SYM_HOME(x))
			sb_puts(b, "#:");
		else if (SYM_NAME(x)[0] != ':') {
			/* a package prefix unless the symbol is accessible here */
			int st;
			pkg *cp = cur_pkg();
			const char *nm = SYM_NAME(x);
			if (pkg_find_symbol(cp, nm, strlen(nm), &st) != x) {
				sb_puts(b, SYM_HOME(x)->name);
				sb_puts(b, (SYM_FLAGS(x) & SF_EXTERNAL) ? ":" : "::");
			}
		}
		if (sym_needs_bars(SYM_NAME(x))) {
			const char *p = SYM_NAME(x);
			if (*p == ':') {
				sb_putc(b, ':');
				p++;
			}
			sb_putc(b, '|');
			for (; *p; p++) {
				if (*p == '|' || *p == '\\')
					sb_putc(b, '\\');
				sb_putc(b, *p);
			}
			sb_putc(b, '|');
		} else
			sb_puts(b, SYM_NAME(x));
		break;
	case K_INT:
		sb_puts(b, iv_to_str(INT_IV(x), 10, tmp));
		break;
	case K_FLT:
		fmt_float(b, FLT_V(x), FLT_DBL(x));
		break;
	case K_STR:
		if (esc) {
			size_t i;
			sb_putc(b, '"');
			for (i = 0; i < STR_N(x); i++) {
				char c = STR_P(x)[i];
				if (c == '"' || c == '\\')
					sb_putc(b, '\\');
				sb_putc(b, c);
			}
			sb_putc(b, '"');
		} else
			sb_putn(b, STR_P(x), STR_N(x));
		break;
	case K_CHR:
		if (esc) {
			int c = CHR_CODE(x);
			sb_puts(b, "#\\");
			if (c == ' ')
				sb_puts(b, "Space");
			else if (c == '\n')
				sb_puts(b, "Newline");
			else if (c == '\t')
				sb_puts(b, "Tab");
			else if (c == '\r')
				sb_puts(b, "Return");
			else if (c == 0)
				sb_puts(b, "Nul");
			else
				sb_putc(b, (char)c);
		} else
			sb_putc(b, (char)CHR_CODE(x));
		break;
	case K_CONS: {
		L h = CAR(x);
		if (CONSP(CDR(x)) && CDR(CDR(x)) == NIL && !circ_shared(CDR(x)) &&
		    (h == S_QUOTE || h == S_FUNCTION || h == S_QUASI || h == S_UNQUOTE ||
		     h == S_UNQUOTE_SPLICING)) {
			sb_puts(b, h == S_QUOTE      ? "'"
				   : h == S_FUNCTION ? "#'"
				   : h == S_QUASI    ? "`"
				   : h == S_UNQUOTE  ? ","
						     : ",@");
			pr(b, CAR(CDR(x)), esc);
			break;
		}
		sb_putc(b, '(');
		for (;;) {
			pr(b, CAR(x), esc);
			x = CDR(x);
			if (x == NIL)
				break;
			if (!CONSP(x) || circ_shared(x)) {
				sb_puts(b, " . ");
				pr(b, x, esc);
				break;
			}
			sb_putc(b, ' ');
		}
		sb_putc(b, ')');
		break;
	}
	case K_VEC: {
		size_t i;
		sb_puts(b, "#(");
		for (i = 0; i < VEC_N(x); i++) {
			if (i)
				sb_putc(b, ' ');
			pr(b, VEC_P(x)[i], esc);
		}
		sb_putc(b, ')');
		break;
	}
	case K_PKG:
		sb_puts(b, "#<PACKAGE ");
		sb_puts(b, PKG_P(x)->name);
		sb_puts(b, ">");
		break;
	case K_PRIM:
		snprintf(tmp, sizeof tmp, "#<FUNCTION %s>", PRIM_NAME(x));
		sb_puts(b, tmp);
		break;
	case K_FN:
		sb_puts(b, "#<FUNCTION ");
		pr(b, FN_NAME(x) != ABSENT ? FN_NAME(x) : intern("LAMBDA"), esc);
		sb_putc(b, '>');
		break;
	case K_STRUCT: {
		size_t i;
		L names = SYM_PLIST(STRUCT_TYPE(x));
		(void)names;
		sb_puts(b, "#S(");
		pr(b, STRUCT_TYPE(x), esc);
		for (i = 0; i < STRUCT_N(x); i++) {
			sb_putc(b, ' ');
			pr(b, STRUCT_SLOTS(x)[i], esc);
		}
		sb_putc(b, ')');
		break;
	}
	}
}

static void pr(sbuf *b, L x, int esc)
{
	int *v;
	char tmp[32];
	if (circ_on && circ_kind(x) && (v = circ_find(x)) && *v != 0) {
		if (*v > 0) {
			snprintf(tmp, sizeof tmp, "#%d#", *v);
			sb_puts(b, tmp);
			return;
		}
		*v = ++circ.next;
		snprintf(tmp, sizeof tmp, "#%d=", *v);
		sb_puts(b, tmp);
	}
	pr_obj(b, x, esc);
}

/* the result is valid until the second next call (two rotating buffers) */
char *print_to_string(L x, int escape)
{
	static sbuf bufs[2];
	static int which;
	static L circle = ABSENT;
	sbuf *b = &bufs[which ^= 1];
	int outer = circ_on;
	if (circle == ABSENT)
		circle = intern("*PRINT-CIRCLE*");
	b->n = 0;
	sb_puts(b, "");
	if (!outer && (SYM_FLAGS(circle) & SF_BOUND) && SYM_VALUE(circle) != NIL) {
		circ_on = 1;
		circ.next = 0;
		circ_scan(x);
	}
	pr(b, x, escape);
	if (!outer && circ_on) {
		circ_on = 0;
		if (circ.cap) {
			memset(circ.key, 0, circ.cap * sizeof *circ.key);
			circ.n = 0;
		}
	}
	return b->p;
}

/* the printed form for the Lisp printing functions (PRIN1, PRINC, PRINT, their -TO-STRING forms,
 * FORMAT's ~S and ~A): under *PRINT-READABLY*, an error for an object that does not read back. ctil's
 * own messages print what they have, with print_to_string */
char *print_lisp(L x, int escape)
{
	static L sym = ABSENT;
	char *s;
	if (sym == ABSENT)
		sym = intern("*PRINT-READABLY*");
	readably = (SYM_FLAGS(sym) & SF_BOUND) && SYM_VALUE(sym) != NIL;
	s = print_to_string(x, escape);
	readably = 0;
	return s;
}

void prin1(FILE *f, L x) { fputs(print_to_string(x, 1), f); }
void princ(FILE *f, L x) { fputs(print_to_string(x, 0), f); }
