/* SPDX-License-Identifier: GPL-3.0-or-later */
/* mipsgen: the MIPS opcode table of GNU binutils (opcodes/mips-opc.c) as Lisp for src/isa/mips/gen.

   mipsgen -v VERSION -o FILE -t NAME:LEVEL[:CPUFLAG] [-t ...] MIPS-OPC.C

   reads MIPS-OPC.C, the opcode table of the GNU assembler and disassembler
   (binutils, GPL-3.0-or-later), and writes FILE: one

     (defmipsenc add "000000 rs:5 rt:5 rd:5 00000 100000" :in (:r3000a :r5900)
                 :args "d,v,t" :pinfo (:wr-1 :rd-2 :rd-3))

   per instruction of the targets, ENCODING being the word MSB first in the
   notation of definsn (src/core/isa.lisp): runs of 0/1 for the bits of the
   entry's mask, name:width for an operand field, '.' for bits neither fixed
   nor an operand. Everything comes from the file:

   - the operand fields from decode_mips_operand(), the size and least
     significant bit of each operand letter (REG (5, 21, GP) ...); a field
     is named by its position and its kind (rs rt rd sa for registers, ft fs
     fd fr for floating-point and VU0 float registers, it is id for VU0
     integer registers, imm, offset, target, code ...);
   - membership from the table's membership and exclusion columns, the
     shorthand #defines (G1, MMI, EE ...) resolved to binutils' flags. A
     target is an ISA level (1 = MIPS I ... 5) and optionally a CPU flag
     (INSN_5900 for the R5900): an entry is in it if a membership ISA level
     is at most the target's, or it names the target's CPU flag, and no
     exclusion does the same. Entries of an ASE, macros (INSN_MACRO) and
     aliases (INSN2_ALIAS) are left out.

   One encoding per instruction and target: of the entries a target keeps
   under one name, a special case of another (its mask a superset, its
   match agreeing: "break" beside "break c,q") is dropped; of entries with
   the same match and mask under two names, the name with one form is kept
   ("jr s" over "j s"). An instruction with two unrelated encodings left
   under one name in one target is an error. Entries the targets keep alike
   are written once with every target in :in; the same name may appear
   twice with different encodings for different targets (c.lt.s).

   The output depends only on the input, so a rerun gives identical bytes. */
#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void die(const char *fmt, ...)
{
	va_list ap;
	va_start(ap, fmt);
	fprintf(stderr, "mipsgen: ");
	vfprintf(stderr, fmt, ap);
	fprintf(stderr, "\n");
	va_end(ap);
	exit(1);
}

static char *read_file(const char *path)
{
	FILE *f = fopen(path, "rb");
	long n;
	char *s;
	if (!f)
		die("cannot open %s", path);
	fseek(f, 0, SEEK_END);
	n = ftell(f);
	fseek(f, 0, SEEK_SET);
	s = malloc((size_t)n + 1);
	if (!s || fread(s, 1, (size_t)n, f) != (size_t)n)
		die("cannot read %s", path);
	s[n] = 0;
	fclose(f);
	return s;
}

static char *xstrdup(const char *s, size_t n)
{
	char *d = malloc(n + 1);
	if (!d)
		die("out of memory");
	memcpy(d, s, n);
	d[n] = 0;
	return d;
}

/* ---- the shorthand #defines: NAME -> its expression -------------------------------------------- */

#define MAX_DEFS 1024
static struct {
	char *name, *value;
} defs[MAX_DEFS];
static int ndefs;

static const char *def_of(const char *name)
{
	int i;
	for (i = 0; i < ndefs; i++)
		if (!strcmp(defs[i].name, name))
			return defs[i].value;
	return 0;
}

/* resolve an expression of '|'-separated names (parentheses ignored) to base
   tokens (names without a #define in the file), appended to OUT */
#define MAX_TOKS 64
struct toks {
	int n;
	char *t[MAX_TOKS];
};

static void resolve(const char *expr, struct toks *out, int depth)
{
	const char *p = expr;
	if (depth > 16)
		die("#define loop at %s", expr);
	while (*p) {
		const char *s;
		char *name;
		const char *v;
		int i, dup = 0;
		while (*p && !(isalnum((unsigned char)*p) || *p == '_'))
			p++;
		if (!*p)
			break;
		s = p;
		while (isalnum((unsigned char)*p) || *p == '_')
			p++;
		name = xstrdup(s, (size_t)(p - s));
		if (!strcmp(name, "0"))
			continue;
		v = def_of(name);
		if (v) {
			resolve(v, out, depth + 1);
			continue;
		}
		for (i = 0; i < out->n; i++)
			if (!strcmp(out->t[i], name))
				dup = 1;
		if (!dup) {
			if (out->n == MAX_TOKS)
				die("too many flags in %s", expr);
			out->t[out->n++] = name;
		}
	}
}

static int has_tok(const struct toks *t, const char *name)
{
	int i;
	for (i = 0; i < t->n; i++)
		if (!strcmp(t->t[i], name))
			return 1;
	return 0;
}

/* ---- operands: decode_mips_operand() ------------------------------------------------------------ */

#define MAX_OPS 256
static struct {
	char letter[3];   /* "s", "+K", "-a" */
	char macro[16];   /* REG, UINT, SINT, HINT, BRANCH ... */
	char type[16];    /* the register type of REG, OPTIONAL_REG, MAPPED_REG */
	int size, lsb;
} ops[MAX_OPS];
static int nops;

static int find_op(const char *letter)
{
	int i;
	for (i = 0; i < nops; i++)
		if (!strcmp(ops[i].letter, letter))
			return i;
	return -1;
}

/* a C character literal at P ('x', '\'', '\\'); -> the character, *END after it */
static int char_lit(const char *p, const char **end)
{
	int c;
	if (p[0] != '\'')
		return -1;
	if (p[1] == '\\') {
		c = p[2];
		if (p[3] != '\'')
			return -1;
		*end = p + 4;
	} else {
		c = p[1];
		if (p[2] != '\'')
			return -1;
		*end = p + 3;
	}
	return c;
}

static void read_operands(const char *src)
{
	const char *p = strstr(src, "decode_mips_operand (const char *p)");
	const char *stop;
	int prefix = 0;
	if (!p)
		die("no decode_mips_operand() in the input");
	stop = strstr(p, "\n}\n");
	if (!stop)
		die("decode_mips_operand() has no end");
	while (p < stop) {
		const char *eol = strchr(p, '\n');
		const char *q = p;
		if (!eol)
			eol = stop;
		while (q < eol && isspace((unsigned char)*q))
			q++;
		if (!strncmp(q, "case ", 5)) {
			const char *after;
			int c = char_lit(q + 5, &after);
			if (c < 0)
				die("cannot read case at %.40s", q);
			if (*after == ':')
				after++;
			while (after < eol && isspace((unsigned char)*after))
				after++;
			if (after == eol) {
				/* case '+': followed by switch (p[1]) */
				prefix = c;
			} else {
				char macro[16];
				int m = 0;
				while (isalpha((unsigned char)*after) || *after == '_') {
					if (m < 15)
						macro[m++] = *after;
					after++;
				}
				macro[m] = 0;
				while (*after == ' ')
					after++;
				if (*after == '(') {
					int size, lsb, k;
					char type[16] = "";
					if (sscanf(after, "(%d, %d", &size, &lsb) != 2)
						die("cannot read operand %c%c at %.40s", prefix, c, q);
					if (!strcmp(macro, "REG") || !strcmp(macro, "OPTIONAL_REG") ||
					    !strcmp(macro, "MAPPED_REG")) {
						const char *t = strchr(after, ',');
						t = t ? strchr(t + 1, ',') : 0;
						if (!t)
							die("no register type at %.40s", q);
						t++;
						while (*t == ' ')
							t++;
						for (k = 0; k < 15 && (isalnum((unsigned char)t[k]) || t[k] == '_'); k++)
							type[k] = t[k];
						type[k] = 0;
					}
					if (nops == MAX_OPS)
						die("too many operands");
					k = 0;
					if (prefix)
						ops[nops].letter[k++] = (char)prefix;
					ops[nops].letter[k++] = (char)c;
					ops[nops].letter[k] = 0;
					strcpy(ops[nops].macro, macro);
					strcpy(ops[nops].type, type);
					ops[nops].size = size;
					ops[nops].lsb = lsb;
					nops++;
				}
			}
		} else if (!strncmp(q, "break;", 6)) {
			prefix = 0;
		}
		p = eol + 1;
	}
	if (nops < 100)
		die("only %d operands read from decode_mips_operand()", nops);
}

/* a field's name, from the operand's position, size and kind */
static const char *field_name(int op)
{
	static char buf[32];
	const char *t = ops[op].type, *m = ops[op].macro;
	int lsb = ops[op].lsb, size = ops[op].size;
	int fp = !strcmp(t, "FP") || !strcmp(t, "VF") || !strcmp(t, "VEC") || !strcmp(t, "MSA");
	int vi = !strcmp(t, "VI");
	if (t[0] && size == 5) {
		switch (lsb) {
		case 21: return fp ? "fr" : vi ? "ir" : "rs";
		case 16: return fp ? "ft" : vi ? "it" : "rt";
		case 11: return fp ? "fs" : vi ? "is" : "rd";
		case 6: return fp ? "fd" : vi ? "id" : "re";
		case 0: return fp ? "fz" : "rz";
		}
	}
	if (!strcmp(m, "BRANCH") && size == 16 && lsb == 0)
		return "offset";
	if ((!strcmp(m, "JUMP") || !strcmp(m, "JALX")) && size == 26 && lsb == 0)
		return "target";
	if (size == 16 && lsb == 0)
		return "imm";
	if (size == 5 && lsb == 6)
		return "sa";
	if (size == 25 && lsb == 0)
		return "cofun";
	if (size == 4 && lsb == 21)
		return "dest";
	if ((size == 20 || size == 19) && lsb == 6)
		return "code";
	if (size == 10 && lsb == 16)
		return "code";
	if (size == 10 && lsb == 6)
		return "code2";
	if (size == 5 && lsb == 16)
		return "op";
	if (size == 15 && lsb == 6)
		return "imm15";
	if (size == 5 && lsb == 11)
		return "rd";
	if (size == 5 && lsb == 21)
		return "rs";
	if (size == 2 && lsb == 21)
		return "bc";
	if (size == 2 && lsb == 23)
		return "fsf";
	if (size == 2 && lsb == 0)
		return "ftf";
	snprintf(buf, sizeof buf, "f%d_%d", lsb, size);
	return buf;
}

/* ---- the table ------------------------------------------------------------------------------------ */

#define MAX_ENTRIES 4096
#define MAX_TARGETS 8
struct entry {
	char *name, *args;
	unsigned long match, mask;
	char *pinfo_raw, *pinfo2_raw;
	struct toks pinfo, pinfo2, member, ase, excl;
	int line;
	int in[MAX_TARGETS];      /* kept by target t */
	int written;
};
static struct entry ents[MAX_ENTRIES];
static int nents;

static struct {
	char *name;
	int level;
	char *cpu;   /* binutils' INSN_* flag, or 0 */
} targets[MAX_TARGETS];
static int ntargets;
static int verbose;

/* a C string literal at P; -> its contents, *END after the closing quote */
static char *str_lit(const char *p, const char **end)
{
	char buf[256];
	int n = 0;
	if (*p != '"')
		die("expected a string at %.40s", p);
	p++;
	while (*p && *p != '"') {
		if (*p == '\\')
			p++;
		if (n < 255)
			buf[n++] = *p;
		p++;
	}
	buf[n] = 0;
	*end = p + 1;
	return xstrdup(buf, (size_t)n);
}

/* the next comma-separated column of an entry, up to ',' or '}' */
static char *column(const char **pp)
{
	const char *p = *pp, *s;
	int depth = 0;
	while (*p == ' ' || *p == '\t')
		p++;
	s = p;
	while (*p && !(depth == 0 && (*p == ',' || *p == '}'))) {
		if (*p == '(')
			depth++;
		else if (*p == ')')
			depth--;
		p++;
	}
	*pp = (*p == ',') ? p + 1 : p;
	while (p > s && (p[-1] == ' ' || p[-1] == '\t'))
		p--;
	return xstrdup(s, (size_t)(p - s));
}

static void read_defines(const char *src)
{
	const char *p = src;
	while ((p = strstr(p, "\n#define ")) != 0) {
		const char *s, *e;
		char *name, *val, *w;
		p += 9;
		while (*p == ' ' || *p == '\t')
			p++;
		s = p;
		while (isalnum((unsigned char)*p) || *p == '_')
			p++;
		name = xstrdup(s, (size_t)(p - s));
		if (*p == '(')
			continue;  /* function-like macros (operand constructors) */
		/* the value, joined over backslash continuations, comments cut */
		e = p;
		for (;;) {
			const char *nl = strchr(e, '\n');
			if (!nl)
				nl = e + strlen(e);
			if (nl > e && nl[-1] == '\\')
				e = nl + 1;
			else {
				e = nl;
				break;
			}
		}
		val = xstrdup(p, (size_t)(e - p));
		for (w = val; *w; w++)
			if (*w == '\\' || *w == '\n')
				*w = ' ';
		if ((w = strstr(val, "/*")) != 0)
			*w = 0;
		if (ndefs == MAX_DEFS)
			die("too many #defines");
		defs[ndefs].name = name;
		defs[ndefs].value = val;
		ndefs++;
	}
}

static int line_of(const char *src, const char *at)
{
	int n = 1;
	for (; src < at; src++)
		if (*src == '\n')
			n++;
	return n;
}

static void read_table(const char *src)
{
	const char *p = strstr(src, "mips_builtin_opcodes[] =");
	const char *stop;
	if (!p)
		die("no mips_builtin_opcodes[] in the input");
	stop = strstr(p, "\n};");
	while ((p = strstr(p, "\n{\"")) != 0 && p < stop) {
		struct entry *e;
		char *c;
		const char *q = p + 2;
		if (nents == MAX_ENTRIES)
			die("too many entries");
		e = &ents[nents];
		memset(e, 0, sizeof *e);
		e->line = line_of(src, p + 1);
		e->name = str_lit(q, &q);
		while (*q == ',' || *q == ' ' || *q == '\t')
			q++;
		e->args = str_lit(q, &q);
		while (*q == ',' || *q == ' ' || *q == '\t')
			q++;
		c = column(&q);
		e->match = strtoul(c, 0, 0);
		c = column(&q);
		e->mask = strstr(c, "(int)") ? 0 : strtoul(c, 0, 0);
		e->pinfo_raw = column(&q);
		e->pinfo2_raw = column(&q);
		resolve(e->pinfo_raw, &e->pinfo, 0);
		resolve(e->pinfo2_raw, &e->pinfo2, 0);
		resolve(column(&q), &e->member, 0);
		resolve(column(&q), &e->ase, 0);
		resolve(column(&q), &e->excl, 0);
		nents++;
		p += 2;
	}
	if (nents < 1000)
		die("only %d entries read", nents);
}

/* ---- membership ----------------------------------------------------------------------------------- */

/* the ISA level of an INSN_ISA* flag that a MIPS I-V CPU can have, else 0
   (MIPS32/64 and their releases are no level of ours) */
static int isa_level(const char *t)
{
	static const struct {
		const char *flag;
		int level;
	} lv[] = {
		{"INSN_ISA1", 1}, {"INSN_ISA2", 2}, {"INSN_ISA3", 3}, {"INSN_ISA4", 4}, {"INSN_ISA5", 5},
		{"INSN_ISA3_32", 3}, {"INSN_ISA3_32R2", 3}, {"INSN_ISA4_32", 4}, {"INSN_ISA4_32R2", 4},
		{"INSN_ISA5_32R2", 5},
	};
	size_t i;
	for (i = 0; i < sizeof lv / sizeof lv[0]; i++)
		if (!strcmp(t, lv[i].flag))
			return lv[i].level;
	return 0;
}

static int matches_target(const struct toks *t, int tg)
{
	int i;
	for (i = 0; i < t->n; i++) {
		int l = isa_level(t->t[i]);
		if (l && l <= targets[tg].level)
			return 1;
		if (targets[tg].cpu && !strcmp(t->t[i], targets[tg].cpu))
			return 1;
	}
	return 0;
}

static int member(const struct entry *e, int tg)
{
	if (has_tok(&e->pinfo, "INSN_MACRO") || has_tok(&e->pinfo2, "INSN2_ALIAS"))
		return 0;
	if (e->ase.n)
		return 0;
	return matches_target(&e->member, tg) && !matches_target(&e->excl, tg);
}

/* is A a special case of B: B's fixed bits a subset of A's, and A agreeing on them */
static int special_case(const struct entry *a, const struct entry *b)
{
	return (b->mask & ~a->mask) == 0 && (a->match & b->mask) == b->match &&
	       !(a->mask == b->mask && a->match == b->match);
}

static int forms(const char *name, int tg)
{
	int i, n = 0;
	for (i = 0; i < nents; i++)
		if (ents[i].in[tg] && !strcmp(ents[i].name, name))
			n++;
	return n;
}

static void choose(int tg)
{
	int i, j;
	for (i = 0; i < nents; i++)
		ents[i].in[tg] = member(&ents[i], tg);
	/* special cases of another form of the same name */
	for (i = 0; i < nents; i++)
		for (j = 0; j < nents && ents[i].in[tg]; j++)
			if (j != i && ents[j].in[tg] && !strcmp(ents[i].name, ents[j].name) &&
			    special_case(&ents[i], &ents[j]))
				ents[i].in[tg] = 0;
	/* a special case of another instruction under another name is an
	   assembler idiom ("dli t,j", addiu with rs = 0), except under the
	   coprocessor catch-alls "c0 C" ... "c3 C" (di, ei, rfe are real) */
	for (i = 0; i < nents; i++)
		for (j = 0; j < nents && ents[i].in[tg]; j++)
			if (j != i && ents[j].in[tg] && strcmp(ents[i].name, ents[j].name) &&
			    strcmp(ents[j].args, "C") && special_case(&ents[i], &ents[j])) {
				if (verbose)
					fprintf(stderr, "mipsgen: %s: %s %s is %s %s\n", targets[tg].name,
						ents[i].name, ents[i].args, ents[j].name, ents[j].args);
				ents[i].in[tg] = 0;
			}
	/* the same encoding twice under one name: the first */
	for (i = 0; i < nents; i++)
		for (j = 0; j < i && ents[i].in[tg]; j++)
			if (ents[j].in[tg] && !strcmp(ents[i].name, ents[j].name) &&
			    ents[i].mask == ents[j].mask && ents[i].match == ents[j].match)
				ents[i].in[tg] = 0;
	/* the same encoding under two names: the name with one form (else the first) */
	for (i = 0; i < nents; i++)
		for (j = 0; j < nents && ents[i].in[tg]; j++)
			if (j != i && ents[j].in[tg] && ents[i].mask == ents[j].mask &&
			    ents[i].match == ents[j].match) {
				int fi = forms(ents[i].name, tg), fj = forms(ents[j].name, tg);
				if (fi > fj || (fi == fj && j < i))
					ents[i].in[tg] = 0;
			}
	for (i = 0; i < nents; i++)
		for (j = 0; j < i; j++)
			if (ents[i].in[tg] && ents[j].in[tg] && !strcmp(ents[i].name, ents[j].name))
				die("%s has two encodings in %s (lines %d and %d)", ents[i].name,
				    targets[tg].name, ents[j].line, ents[i].line);
}

/* ---- output --------------------------------------------------------------------------------------- */

static void lisp_flag(FILE *f, const char *t)
{
	fputc(':', f);
	for (; *t; t++)
		fputc(*t == '_' ? '-' : tolower((unsigned char)*t), f);
}

/* the encoding string of E */
static void encoding(const struct entry *e, char *out)
{
	int owner[32];   /* -2 fixed, -1 free, else an operand index */
	const char *a = e->args;
	char names[32][32];
	int nnames = 0, bit;
	char *o = out;
	for (bit = 0; bit < 32; bit++)
		owner[bit] = (e->mask >> bit) & 1 ? -2 : -1;
	while (*a) {
		char letter[3] = {0};
		int op, b, clash = 0;
		if (*a == ',' || *a == '(' || *a == ')') {
			a++;
			continue;
		}
		if (*a == '#' && a[1]) {
			a += 2;   /* '#' quotes the next character: "(#-+9)", VU0 pre-decrement */
			continue;
		}
		letter[0] = *a++;
		if ((letter[0] == '+' || letter[0] == '-') && *a)
			letter[1] = *a++;
		op = find_op(letter);
		if (op < 0)
			die("%s: no operand '%s' (line %d)", e->name, letter, e->line);
		if (ops[op].size == 0)
			continue;
		for (b = ops[op].lsb; b < ops[op].lsb + ops[op].size; b++)
			if (owner[b] != -1)
				clash = 1;
		if (clash)
			continue;  /* fixed by the mask, or a second name for bits already named */
		for (b = ops[op].lsb; b < ops[op].lsb + ops[op].size; b++)
			owner[b] = op;
	}
	bit = 31;
	while (bit >= 0) {
		if (o != out)
			*o++ = ' ';
		if (owner[bit] == -2) {
			while (bit >= 0 && owner[bit] == -2) {
				*o++ = (e->match >> bit) & 1 ? '1' : '0';
				bit--;
			}
		} else if (owner[bit] == -1) {
			while (bit >= 0 && owner[bit] == -1) {
				*o++ = '.';
				bit--;
			}
		} else {
			int op = owner[bit], w = 0, k, dup;
			char nm[32];
			while (bit >= 0 && owner[bit] == op) {
				w++;
				bit--;
			}
			strcpy(nm, field_name(op));
			do {
				dup = 0;
				for (k = 0; k < nnames; k++)
					if (!strcmp(names[k], nm))
						dup = 1;
				if (dup)
					strcat(nm, "2");
			} while (dup);
			strcpy(names[nnames++], nm);
			o += sprintf(o, "%s:%d", nm, w);
		}
	}
	*o = 0;
}

static void usage(void)
{
	die("usage: mipsgen -v VERSION -o FILE -t NAME:LEVEL[:CPUFLAG] ... MIPS-OPC.C");
}

int main(int argc, char **argv)
{
	const char *version = 0, *outpath = 0, *input = 0;
	char *src;
	FILE *f;
	int i, t, n = 0;
	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "-v") && i + 1 < argc)
			version = argv[++i];
		else if (!strcmp(argv[i], "-V"))
			verbose = 1;
		else if (!strcmp(argv[i], "-o") && i + 1 < argc)
			outpath = argv[++i];
		else if (!strcmp(argv[i], "-t") && i + 1 < argc) {
			char *spec = argv[++i], *c1 = strchr(spec, ':'), *c2;
			if (!c1 || ntargets == MAX_TARGETS)
				usage();
			c2 = strchr(c1 + 1, ':');
			targets[ntargets].name = xstrdup(spec, (size_t)(c1 - spec));
			targets[ntargets].level = atoi(c1 + 1);
			targets[ntargets].cpu = c2 ? c2 + 1 : 0;
			ntargets++;
		} else if (argv[i][0] != '-' && !input)
			input = argv[i];
		else
			usage();
	}
	if (!version || !outpath || !input || !ntargets)
		usage();
	src = read_file(input);
	read_defines(src);
	read_operands(src);
	read_table(src);
	for (t = 0; t < ntargets; t++)
		choose(t);

	f = fopen(outpath, "w");
	if (!f)
		die("cannot write %s", outpath);
	fprintf(f, ";;;; opcodes.lisp - MIPS instruction encodings (generated, do not edit).\n");
	fprintf(f, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n");
	fprintf(f, ";;;; GENERATED by tools/mipsgen (mipsgen) from GNU binutils %s, opcodes/mips-opc.c\n", version);
	fprintf(f, ";;;; (GPL-3.0-or-later), for the targets");
	for (t = 0; t < ntargets; t++)
		fprintf(f, " %s (MIPS %s%s%s)", targets[t].name, targets[t].level == 1 ? "I" :
			targets[t].level == 2 ? "II" : targets[t].level == 3 ? "III" :
			targets[t].level == 4 ? "IV" : "V", targets[t].cpu ? " + " : "",
			targets[t].cpu ? targets[t].cpu : "");
	fprintf(f, ".\n;;;; Do not edit: build with -DLPS3_REGEN=ON and run the target mips-regen\n");
	fprintf(f, ";;;; (src/isa/mips/README.md). Macros and aliases are left out.\n\n");
	fprintf(f, "(in-package :isa.mips)\n\n");
	for (i = 0; i < nents; i++) {
		struct entry *e = &ents[i];
		char enc[512];
		int any = 0;
		for (t = 0; t < ntargets; t++)
			any |= e->in[t];
		if (!any)
			continue;
		encoding(e, enc);
		fprintf(f, "(defmipsenc %s \"%s\" :in (", e->name, enc);
		for (t = 0; t < ntargets; t++)
			if (e->in[t]) {
				fprintf(f, "%s:%s", any++ > 1 ? " " : "", targets[t].name);
			}
		fprintf(f, ")\n  :args \"");
		{
			const char *a;
			for (a = e->args; *a; a++) {
				if (*a == '"' || *a == '\\')
					fputc('\\', f);
				fputc(*a, f);
			}
		}
		fprintf(f, "\" :pinfo (");
		{
			struct toks raw = {0};
			const char *p = e->pinfo_raw;
			int k;
			/* the flags as the table writes them (WR_1, CBD ...), not resolved */
			while (*p) {
				const char *s;
				while (*p && !(isalnum((unsigned char)*p) || *p == '_'))
					p++;
				s = p;
				while (isalnum((unsigned char)*p) || *p == '_')
					p++;
				if (p > s && !(p - s == 1 && *s == '0') && raw.n < MAX_TOKS)
					raw.t[raw.n++] = xstrdup(s, (size_t)(p - s));
			}
			for (k = 0; k < raw.n; k++) {
				if (k)
					fputc(' ', f);
				lisp_flag(f, raw.t[k]);
			}
		}
		fprintf(f, "))\n");
		n++;
	}
	fclose(f);
	fprintf(stderr, "mipsgen: %d encodings, %d operands, %d table entries\n", n, nops, nents);
	return 0;
}
