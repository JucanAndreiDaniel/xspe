/* SPDX-License-Identifier: GPL-3.0-or-later */
/* spvgen: the SPIR-V grammar (SPIRV-Headers' JSON) as Lisp forms for src/isa/spirv/gen.

   spvgen -v VERSION -o DIR CORE.json [GLSL.json]

   writes DIR/kinds.lisp (operand kinds and enumerants), DIR/insts.lisp (every
   instruction: opcode, operands, capabilities, extensions, version) and, with
   the second argument, DIR/glsl450.lisp (the GLSL.std.450 extended
   instructions). VERSION names the SPIRV-Headers revision in the headers.

   The output is a list of macro calls (spv-kind, spv-inst, spv-ext-inst; see
   src/isa/spirv/grammar.lisp) that register the grammar at compile time. It
   depends only on the input, so a rerun gives identical bytes. Names are kept
   as strings: the grammar spells some as Lisp potential numbers ("1D"). */
#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---- a small JSON reader ------------------------------------------------------------------------- */

enum { J_NULL, J_BOOL, J_NUM, J_STR, J_ARR, J_OBJ };

typedef struct J J;
struct J {
	int t;
	char *s;      /* J_STR: the string; J_NUM: its text */
	J **v;        /* J_ARR, J_OBJ: elements (values) */
	char **k;     /* J_OBJ: keys */
	size_t n;
};

static const char *src, *src_end, *src_name;

static void die(const char *fmt, ...)
{
	va_list ap;
	va_start(ap, fmt);
	fprintf(stderr, "spvgen: ");
	vfprintf(stderr, fmt, ap);
	fprintf(stderr, "\n");
	va_end(ap);
	exit(1);
}

static void *xmalloc(size_t n)
{
	void *p = malloc(n ? n : 1);
	if (!p)
		die("out of memory");
	return p;
}

static void *xrealloc(void *p, size_t n)
{
	p = realloc(p, n ? n : 1);
	if (!p)
		die("out of memory");
	return p;
}

static void ws(void)
{
	while (src < src_end && isspace((unsigned char)*src))
		src++;
}

static void expect(char c)
{
	ws();
	if (src >= src_end || *src != c)
		die("%s: expected '%c' (%ld bytes from the end)", src_name, c, (long)(src_end - src));
	src++;
}

static char *jstring(void)
{
	size_t n = 0, cap = 16;
	char *s = xmalloc(cap);
	expect('"');
	while (src < src_end && *src != '"') {
		char c = *src++;
		if (c == '\\') {
			if (src >= src_end)
				break;
			c = *src++;
			switch (c) {
			case 'n': c = '\n'; break;
			case 't': c = '\t'; break;
			case 'r': c = '\r'; break;
			case 'b': c = '\b'; break;
			case 'f': c = '\f'; break;
			case 'u': {
				unsigned v = 0;
				int i;
				for (i = 0; i < 4 && src < src_end; i++)
					v = v * 16 + (unsigned)(isdigit((unsigned char)*src) ? *src - '0' : (tolower((unsigned char)*src) - 'a' + 10)), src++;
				c = v < 128 ? (char)v : '?';
				break;
			}
			default: break; /* \" \\ \/ */
			}
		}
		if (n + 2 > cap)
			s = xrealloc(s, cap *= 2);
		s[n++] = c;
	}
	if (src >= src_end)
		die("%s: unterminated string", src_name);
	src++;
	s[n] = 0;
	return s;
}

static J *jvalue(void)
{
	J *j = xmalloc(sizeof *j);
	memset(j, 0, sizeof *j);
	ws();
	if (src >= src_end)
		die("%s: unexpected end", src_name);
	if (*src == '{' || *src == '[') {
		int obj = *src == '{';
		size_t cap = 8;
		char close = obj ? '}' : ']';
		j->t = obj ? J_OBJ : J_ARR;
		j->v = xmalloc(cap * sizeof *j->v);
		if (obj)
			j->k = xmalloc(cap * sizeof *j->k);
		src++;
		ws();
		if (src < src_end && *src == close) {
			src++;
			return j;
		}
		for (;;) {
			if (j->n == cap) {
				cap *= 2;
				j->v = xrealloc(j->v, cap * sizeof *j->v);
				if (obj)
					j->k = xrealloc(j->k, cap * sizeof *j->k);
			}
			if (obj) {
				j->k[j->n] = jstring();
				expect(':');
			}
			j->v[j->n++] = jvalue();
			ws();
			if (src < src_end && *src == ',') {
				src++;
				continue;
			}
			expect(close);
			return j;
		}
	}
	if (*src == '"') {
		j->t = J_STR;
		j->s = jstring();
		return j;
	}
	if (!strncmp(src, "true", 4) || !strncmp(src, "false", 5) || !strncmp(src, "null", 4)) {
		j->t = *src == 'n' ? J_NULL : J_BOOL;
		j->s = *src == 't' ? "t" : "nil";
		src += *src == 'f' ? 5 : 4;
		return j;
	}
	{
		const char *b = src;
		while (src < src_end && (isalnum((unsigned char)*src) || *src == '-' || *src == '+' || *src == '.'))
			src++;
		if (src == b)
			die("%s: bad character '%c'", src_name, *src);
		j->t = J_NUM;
		j->s = xmalloc((size_t)(src - b) + 1);
		memcpy(j->s, b, (size_t)(src - b));
		j->s[src - b] = 0;
	}
	return j;
}

static J *jparse_file(const char *path)
{
	FILE *f = fopen(path, "rb");
	long n;
	char *buf;
	J *j;
	if (!f)
		die("cannot open %s", path);
	fseek(f, 0, SEEK_END);
	n = ftell(f);
	fseek(f, 0, SEEK_SET);
	buf = xmalloc((size_t)n + 1);
	if (fread(buf, 1, (size_t)n, f) != (size_t)n)
		die("cannot read %s", path);
	fclose(f);
	buf[n] = 0;
	src = buf;
	src_end = buf + n;
	src_name = path;
	j = jvalue();
	ws();
	if (src != src_end)
		die("%s: trailing data", path);
	return j;
}

static J *jget(const J *o, const char *key)
{
	size_t i;
	if (!o || o->t != J_OBJ)
		return NULL;
	for (i = 0; i < o->n; i++)
		if (!strcmp(o->k[i], key))
			return o->v[i];
	return NULL;
}

static const char *jstr(const J *o, const char *key)
{
	J *v = jget(o, key);
	return v && (v->t == J_STR || v->t == J_NUM) ? v->s : NULL;
}

/* ---- output ------------------------------------------------------------------------------------- */

static FILE *out;

/* a Lisp string literal; control characters become spaces */
static void lstr(const char *s)
{
	fputc('"', out);
	for (; *s; s++) {
		if (*s == '"' || *s == '\\')
			fputc('\\', out);
		fputc((unsigned char)*s < 32 ? ' ' : *s, out);
	}
	fputc('"', out);
}

/* a JSON number or "0x..." string as a Lisp integer */
static void lint(const J *v, int hex)
{
	unsigned long x;
	if (!v)
		die("missing value");
	x = strtoul(v->s, NULL, 0);
	if (hex)
		fprintf(out, "#x%lX", x);
	else
		fprintf(out, "%lu", x);
}

/* (" a" "b" ...) for an array of strings */
static void lstrs(const J *a)
{
	size_t i;
	fputc('(', out);
	for (i = 0; a && i < a->n; i++) {
		if (i)
			fputc(' ', out);
		lstr(a->v[i]->s);
	}
	fputc(')', out);
}

/* the keyword options common to instructions and enumerants */
static void options(const J *o)
{
	J *a;
	const char *s;
	if ((a = jget(o, "capabilities")) && a->n)
		fputs(" :caps ", out), lstrs(a);
	if ((a = jget(o, "extensions")) && a->n)
		fputs(" :exts ", out), lstrs(a);
	if ((a = jget(o, "aliases")) && a->n)
		fputs(" :aliases ", out), lstrs(a);
	if ((s = jstr(o, "version")))
		fputs(" :version ", out), lstr(s);
	if ((s = jstr(o, "lastVersion")))
		fputs(" :last-version ", out), lstr(s);
	if ((a = jget(o, "provisional")) && a->t == J_BOOL && !strcmp(a->s, "t"))
		fputs(" :provisional t", out);
}

/* operands: (("Kind" "name" :quantifier) ...) */
static void operands(const J *ops)
{
	size_t i;
	fputc('(', out);
	for (i = 0; ops && i < ops->n; i++) {
		const J *op = ops->v[i];
		const char *name = jstr(op, "name"), *q = jstr(op, "quantifier");
		if (i)
			fputc(' ', out);
		fputc('(', out);
		lstr(jstr(op, "kind"));
		if (name || q) {
			fputc(' ', out);
			if (name)
				lstr(name);
			else
				fputs("nil", out);
		}
		if (q)
			fprintf(out, " :%s", q);
		fputc(')', out);
	}
	fputc(')', out);
}

static void header(const char *file, const char *what, const char *input, const char *version, const J *g)
{
	const char *base = strrchr(input, '/');
	base = base ? base + 1 : input;
	fprintf(out, ";;;; %s - %s (generated, do not edit).\n", file, what);
	fprintf(out, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n");
	fprintf(out, ";;;;\n;;;; Generated by tools/spvgen/spvgen.c from %s\n", base);
	fprintf(out, ";;;; (KhronosGroup/SPIRV-Headers %s", version);
	if (jget(g, "major_version"))
		fprintf(out, ", SPIR-V %s.%s revision %s", jstr(g, "major_version"), jstr(g, "minor_version"),
			jstr(g, "revision"));
	else
		fprintf(out, ", version %s revision %s", jstr(g, "version"), jstr(g, "revision"));
	fprintf(out, ").\n;;;; The grammar is Copyright 2014-2024 The Khronos Group Inc., MIT licence.\n");
	fprintf(out, ";;;; Regenerate with cmake -DXSPE_REGEN=ON (target spirv_gen).\n\n(in-package :isa.spirv)\n\n");
}

static FILE *open_out(const char *dir, const char *name)
{
	char path[4096];
	FILE *f;
	snprintf(path, sizeof path, "%s/%s", dir, name);
	f = fopen(path, "w");
	if (!f)
		die("cannot write %s", path);
	return f;
}

static int differ_nocase(const char *a, const char *b)
{
	for (; *a && *b; a++, b++)
		if (toupper((unsigned char)*a) != toupper((unsigned char)*b))
			return 1;
	return *a != *b;
}

/* names are looked up without case (as Lisp symbols read): two that differ
   only in case would collide */
static void check_case(const char *what, const char **names, size_t n)
{
	size_t i, j;
	for (i = 0; i < n; i++)
		for (j = i + 1; j < n; j++)
			if (strcmp(names[i], names[j]) && !differ_nocase(names[i], names[j]))
				die("%s: %s and %s differ only in case", what, names[i], names[j]);
}

static void gen_kinds(const char *dir, const char *input, const char *version, const J *g)
{
	const J *kinds = jget(g, "operand_kinds");
	size_t i, j;
	if (!kinds)
		die("%s: no operand_kinds", input);
	out = open_out(dir, "kinds.lisp");
	header("kinds.lisp", "SPIR-V operand kinds and their enumerants", input, version, g);
	fprintf(out, "(spv-grammar :magic #x%08lX", strtoul(jstr(g, "magic_number"), NULL, 0));
	fprintf(out, " :version (%s %s) :revision %s)\n", jstr(g, "major_version"), jstr(g, "minor_version"),
		jstr(g, "revision"));
	for (i = 0; i < kinds->n; i++) {
		const J *k = kinds->v[i], *en = jget(k, "enumerants"), *bases = jget(k, "bases");
		const char *cat = jstr(k, "category");
		int hex = !strcmp(cat, "BitEnum");
		const char **names = xmalloc((en ? en->n : 0) * sizeof *names);
		fputs("\n(spv-kind ", out);
		lstr(jstr(k, "kind"));
		fprintf(out, " :%s", !strcmp(cat, "BitEnum")     ? "bit-enum"
				     : !strcmp(cat, "ValueEnum") ? "value-enum"
				     : !strcmp(cat, "Id")        ? "id"
				     : !strcmp(cat, "Literal")   ? "literal"
				     : !strcmp(cat, "Composite") ? "composite"
								 : (die("unknown category %s", cat), ""));
		if (bases)
			fputs(" :bases ", out), lstrs(bases);
		for (j = 0; en && j < en->n; j++) {
			const J *e = en->v[j], *params = jget(e, "parameters");
			names[j] = jstr(e, "enumerant");
			fputs("\n  (", out);
			lstr(names[j]);
			fputc(' ', out);
			lint(jget(e, "value"), hex);
			if (params && params->n)
				fputs(" :params ", out), operands(params);
			options(e);
			fputc(')', out);
		}
		fputs(")\n", out);
		if (en)
			check_case(jstr(k, "kind"), names, en->n);
		free(names);
	}
	fclose(out);
}

static void gen_insts(const char *dir, const char *input, const char *version, const J *g)
{
	const J *insts = jget(g, "instructions");
	const char **names;
	size_t i;
	if (!insts)
		die("%s: no instructions", input);
	names = xmalloc(insts->n * sizeof *names);
	out = open_out(dir, "insts.lisp");
	header("insts.lisp", "every SPIR-V instruction: opcode, operands, requirements", input, version, g);
	fputs(";; (spv-inst \"OpName\" opcode \"Class\" ((\"Kind\" \"name\" :quantifier) ...) options...)\n", out);
	for (i = 0; i < insts->n; i++) {
		const J *in = insts->v[i];
		names[i] = jstr(in, "opname");
		fputs("\n(spv-inst ", out);
		lstr(names[i]);
		fputc(' ', out);
		lint(jget(in, "opcode"), 0);
		fputc(' ', out);
		lstr(jstr(in, "class") ? jstr(in, "class") : "");
		fputs("\n  ", out);
		operands(jget(in, "operands"));
		options(in);
		fputs(")\n", out);
	}
	check_case("instructions", names, insts->n);
	free(names);
	fclose(out);
}

static void gen_ext(const char *dir, const char *input, const char *version, const J *g)
{
	const J *insts = jget(g, "instructions");
	size_t i;
	if (!insts)
		die("%s: no instructions", input);
	out = open_out(dir, "glsl450.lisp");
	header("glsl450.lisp", "the GLSL.std.450 extended instruction set", input, version, g);
	fprintf(out, "(spv-ext-set \"GLSL.std.450\" :version %s :revision %s)\n", jstr(g, "version"),
		jstr(g, "revision"));
	for (i = 0; i < insts->n; i++) {
		const J *in = insts->v[i];
		fputs("\n(spv-ext-inst \"GLSL.std.450\" ", out);
		lstr(jstr(in, "opname"));
		fputc(' ', out);
		lint(jget(in, "opcode"), 0);
		fputc(' ', out);
		operands(jget(in, "operands"));
		options(in);
		fputs(")\n", out);
	}
	fclose(out);
}

int main(int argc, char **argv)
{
	const char *version = NULL, *dir = NULL;
	int i = 1;
	J *core;
	while (i + 1 < argc && argv[i][0] == '-') {
		if (!strcmp(argv[i], "-v"))
			version = argv[i + 1];
		else if (!strcmp(argv[i], "-o"))
			dir = argv[i + 1];
		else
			break;
		i += 2;
	}
	if (!version || !dir || i >= argc || argc - i > 2) {
		fprintf(stderr, "usage: spvgen -v VERSION -o DIR spirv.core.grammar.json [extinst.glsl.std.450.grammar.json]\n");
		return 2;
	}
	core = jparse_file(argv[i]);
	gen_kinds(dir, argv[i], version, core);
	gen_insts(dir, argv[i], version, core);
	if (i + 1 < argc)
		gen_ext(dir, argv[i + 1], version, jparse_file(argv[i + 1]));
	return 0;
}
