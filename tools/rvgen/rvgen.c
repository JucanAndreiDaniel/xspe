/* SPDX-License-Identifier: GPL-3.0-or-later */
/* rvgen: riscv-opcodes (the RISC-V instruction encodings, machine-readable) as Lisp for src/isa/rv64/gen.

   rvgen -v VERSION -o FILE -e EXT[,EXT...] OPCODES-DIR

   reads OPCODES-DIR/arg_lut.csv (each operand field: its name, its most and
   least significant bit) and OPCODES-DIR/extensions/<EXT> for each EXT, in
   the order given, and writes FILE: one (defrvenc NAME "ENCODING" :ext :EXT)
   per instruction, ENCODING being the instruction word MSB first in the
   notation of definsn (src/core/isa.lisp): runs of 0/1 for fixed bits, as
   the source line groups them, and name:width for an operand field.
   VERSION names the riscv-opcodes revision in the header.

   An extension file's lines are "name arg... hi..lo=value bit=value ...";
   "$pseudo_op" lines (aliases of a real instruction), "$import" lines and
   comments are skipped. Every bit of the 32-bit word must be set exactly
   once. The output depends only on the input, so a rerun gives identical
   bytes. */
#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void die(const char *fmt, ...)
{
	va_list ap;
	va_start(ap, fmt);
	fprintf(stderr, "rvgen: ");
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

/* ---- arg_lut.csv: "name", msb, lsb ---------------------------------------------------------------- */

#define MAX_ARGS 256
static struct {
	char name[32];
	int msb, lsb;
} args[MAX_ARGS];
static int nargs;

static void read_args(const char *dir)
{
	char path[4096];
	char *text, *line, *save = NULL;
	snprintf(path, sizeof path, "%s/arg_lut.csv", dir);
	text = read_file(path);
	for (line = strtok_r(text, "\n", &save); line; line = strtok_r(NULL, "\n", &save)) {
		char name[32];
		int msb, lsb;
		if (sscanf(line, " \"%31[^\"]\" , %d , %d", name, &msb, &lsb) != 3)
			continue;
		if (nargs == MAX_ARGS)
			die("arg_lut.csv: too many fields");
		if (msb < lsb || msb > 31 || lsb < 0)
			die("arg_lut.csv: bad field %s %d %d", name, msb, lsb);
		strcpy(args[nargs].name, name);
		args[nargs].msb = msb;
		args[nargs].lsb = lsb;
		nargs++;
	}
	free(text);
}

static int find_arg(const char *name)
{
	int i;
	for (i = 0; i < nargs; i++)
		if (strcmp(args[i].name, name) == 0)
			return i;
	return -1;
}

/* ---- one instruction ------------------------------------------------------------------------------- */

/* what sets each bit: kind 0 unset, 1 a fixed bit (val, set by source token tok), 2 operand field arg */
struct bit {
	int kind, val, tok, arg;
};

#define MAX_NAMES 4096
static char *names[MAX_NAMES];
static int nnames;

static long parse_value(const char *s, const char *ctx)
{
	char *end;
	long v = strtol(s, &end, 0);
	if (*end || end == s)
		die("%s: bad value %s", ctx, s);
	return v;
}

static void emit_insn(FILE *out, const char *ext, char *line, const char *ctx)
{
	struct bit bits[32];
	char *tok, *save = NULL, *name;
	int t = 0, i;
	memset(bits, 0, sizeof bits);
	name = strtok_r(line, " \t", &save);
	for (tok = strtok_r(NULL, " \t", &save); tok; tok = strtok_r(NULL, " \t", &save), t++) {
		char *eq = strchr(tok, '=');
		if (eq) {
			char *dots = strstr(tok, "..");
			int hi, lo;
			long v;
			*eq = 0;
			if (dots) {
				*dots = 0;
				hi = (int)parse_value(tok, ctx);
				lo = (int)parse_value(dots + 2, ctx);
			} else
				hi = lo = (int)parse_value(tok, ctx);
			v = parse_value(eq + 1, ctx);
			if (hi < lo || hi > 31 || lo < 0 || (hi - lo < 31 && v >> (hi - lo + 1)))
				die("%s: %s: bad range %d..%d=%ld", ctx, name, hi, lo, v);
			for (i = lo; i <= hi; i++) {
				if (bits[i].kind)
					die("%s: %s: bit %d set twice", ctx, name, i);
				bits[i].kind = 1;
				bits[i].val = (int)((v >> (i - lo)) & 1);
				bits[i].tok = t;
			}
		} else {
			int a = find_arg(tok);
			if (a < 0)
				die("%s: %s: unknown field %s", ctx, name, tok);
			for (i = args[a].lsb; i <= args[a].msb; i++) {
				if (bits[i].kind)
					die("%s: %s: bit %d set twice", ctx, name, i);
				bits[i].kind = 2;
				bits[i].arg = a;
			}
		}
	}
	for (i = 0; i < 32; i++)
		if (!bits[i].kind)
			die("%s: %s: bit %d is not set", ctx, name, i);
	for (i = 0; i < nnames; i++)
		if (strcmp(names[i], name) == 0)
			die("%s: %s: defined twice", ctx, name);
	if (nnames == MAX_NAMES)
		die("too many instructions");
	names[nnames++] = strdup(name);

	fprintf(out, "(defrvenc ");
	for (const char *p = name; *p; p++)
		fputc(tolower((unsigned char)*p), out);
	fprintf(out, " \"");
	for (i = 31; i >= 0;) {
		if (i != 31)
			fputc(' ', out);
		if (bits[i].kind == 2) {
			int a = bits[i].arg;
			fprintf(out, "%s:%d", args[a].name, args[a].msb - args[a].lsb + 1);
			i = args[a].lsb - 1;
		} else {
			int tk = bits[i].tok;
			while (i >= 0 && bits[i].kind == 1 && bits[i].tok == tk) {
				fputc('0' + bits[i].val, out);
				i--;
			}
		}
	}
	fprintf(out, "\" :ext :");
	for (const char *p = ext; *p; p++)
		fputc(*p == '_' ? '-' : tolower((unsigned char)*p), out);
	fprintf(out, ")\n");
}

static void read_extension(FILE *out, const char *dir, const char *ext)
{
	char path[4096], ctx[4200];
	char *text, *line, *save = NULL;
	int n = 0;
	snprintf(path, sizeof path, "%s/extensions/%s", dir, ext);
	text = read_file(path);
	fprintf(out, "\n;;; %s\n\n", ext);
	for (line = strtok_r(text, "\n", &save); line; line = strtok_r(NULL, "\n", &save)) {
		char *p = line;
		n++;
		while (*p == ' ' || *p == '\t')
			p++;
		if (!*p || *p == '#' || *p == '$')
			continue;
		snprintf(ctx, sizeof ctx, "%s:%d", path, n);
		emit_insn(out, ext, p, ctx);
	}
	free(text);
}

int main(int argc, char **argv)
{
	const char *version = NULL, *outpath = NULL, *exts = NULL, *dir = NULL;
	char *list, *ext, *save = NULL;
	FILE *out;
	int i;
	for (i = 1; i < argc; i++) {
		if (strcmp(argv[i], "-v") == 0 && i + 1 < argc)
			version = argv[++i];
		else if (strcmp(argv[i], "-o") == 0 && i + 1 < argc)
			outpath = argv[++i];
		else if (strcmp(argv[i], "-e") == 0 && i + 1 < argc)
			exts = argv[++i];
		else if (!dir)
			dir = argv[i];
		else
			die("usage: rvgen -v VERSION -o FILE -e EXT[,EXT...] OPCODES-DIR");
	}
	if (!version || !outpath || !exts || !dir)
		die("usage: rvgen -v VERSION -o FILE -e EXT[,EXT...] OPCODES-DIR");
	read_args(dir);
	out = fopen(outpath, "w");
	if (!out)
		die("cannot write %s", outpath);
	fprintf(out, ";;;; opcodes.lisp - RISC-V instruction encodings (generated, do not edit).\n");
	fprintf(out, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n");
	fprintf(out, ";;;; GENERATED by tools/rvgen (rvgen) from riscv-opcodes (github.com/riscv/riscv-opcodes,\n");
	fprintf(out, ";;;; BSD-3-Clause) commit %s:\n", version);
	fprintf(out, ";;;; arg_lut.csv and, in this order, extensions/");
	for (const char *p = exts; *p; p++)
		fputs(*p == ',' ? " " : (char[]){*p, 0}, out);
	fprintf(out, ".\n");
	fprintf(out, ";;;; Do not edit: build with -DXSPE_REGEN=ON and run the target rv64-regen\n");
	fprintf(out, ";;;; (src/isa/rv64/README.md). Pseudo-instructions are left out.\n\n");
	fprintf(out, "(in-package :isa.rv64)\n");
	list = strdup(exts);
	for (ext = strtok_r(list, ",", &save); ext; ext = strtok_r(NULL, ",", &save))
		read_extension(out, dir, ext);
	free(list);
	if (fclose(out) != 0)
		die("cannot write %s", outpath);
	return 0;
}
