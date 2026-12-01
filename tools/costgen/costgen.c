/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * costgen: ucas's cost models -> xspe's Lisp cost tables.
 *
 *   costgen -u UCAS_DIR -c COMMIT --x86 DIR --spirv DIR
 *
 * ucas (the same author's programmer CAS, GPL-3.0-or-later) prices host
 * instructions for its own code generators.  Two of its models seed
 * xspe's (docs/cost.md):
 *
 * x86-64: costgen is compiled together with ucas's src/x86data.c (the
 *   µarchs, the instruction classes and their latency, reciprocal
 *   throughput, uops and ports per µarch and vector width, each row with
 *   its source) and reads them through xcost_get(), so the numbers are the
 *   ones ucas itself uses, derivations included (Zen 1-3 from Zen 4 plus
 *   their measured latencies, ymm from xmm, the generic levels as the worst
 *   of their cores).  It writes DIR/xclass.lisp (the classes: name, the
 *   forms ucas puts in each, and the mnemonic stems of that description)
 *   and DIR/<model>.lisp for every µarch.
 *
 * SPIR-V: the GT 1030 model exists only as ucas-language text, the
 *   prelude's `model gt1030 { ... }` in src/parse.c.  costgen reads that C
 *   string out of parse.c, the class names, dot groups and parameter names
 *   out of src/model.c (the enum comes from ucas.h, compiled in), applies
 *   ucas's rules for what a model does not list (model_new() and the end
 *   of parse.c's model parser), and writes DIR/gt1030.lisp.  The prelude
 *   has no latencies; those of the calibration run's single-operation
 *   tests (tests/gt1030/results/2026-11-11.md, "lat", SM clocks a step in
 *   one warp) are added where a primary test is one operation of a class.
 *
 * The rest of ucas is not linked: the few functions x86data.c refers to
 * for its own commands (reports, the string buffer, the parser) are stubs
 * here that are never called.
 */
#include "x86.h"

#include <ctype.h>
#include <errno.h>
#include <math.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

/* ---- stubs for what x86data.c's commands use (never called) ---- */

void sb_puts(struct sbuf *b, const char *s) { (void)b; (void)s; }
void sb_printf(struct sbuf *b, const char *fmt, ...) { (void)b; (void)fmt; }
void sb_clear(struct sbuf *b) { (void)b; }
const char *sb_str(struct sbuf *b) { (void)b; return ""; }
const char *sym_str(uint32_t id) { (void)id; return ""; }
void run_source(const char *src, const char *file, int echo) { (void)src; (void)file; (void)echo; }
void rep_begin(const char *kind) { (void)kind; }
void rep_str(const char *key, const char *s) { (void)key; (void)s; }
void rep_num(const char *key, double v) { (void)key; (void)v; }
void rep_int(const char *key, long long v) { (void)key; (void)v; }
void rep_list(const char *key) { (void)key; }
void rep_obj(const char *key) { (void)key; }
void rep_end(void) {}

/* ---- utilities ---- */

static const char *ucas_dir, *commit;

static void
die(const char *fmt, ...)
{
	va_list ap;

	va_start(ap, fmt);
	fprintf(stderr, "costgen: ");
	vfprintf(stderr, fmt, ap);
	fprintf(stderr, "\n");
	va_end(ap);
	exit(1);
}

static char *
read_file(const char *dir, const char *name)
{
	char path[4096];
	FILE *f;
	char *p;
	long n;

	snprintf(path, sizeof path, "%s/%s", dir, name);
	if (!(f = fopen(path, "rb")))
		die("%s: %s", path, strerror(errno));
	fseek(f, 0, SEEK_END);
	n = ftell(f);
	fseek(f, 0, SEEK_SET);
	p = malloc((size_t)n + 1);
	if (!p || fread(p, 1, (size_t)n, f) != (size_t)n)
		die("%s: read failed", path);
	p[n] = 0;
	fclose(f);
	return p;
}

static FILE *
open_out(const char *dir, const char *name)
{
	char path[4096];
	FILE *f;

	snprintf(path, sizeof path, "%s/%s", dir, name);
	if (!(f = fopen(path, "w")))
		die("%s: %s", path, strerror(errno));
	return f;
}

/* a Lisp string literal */
static void
lstr(FILE *f, const char *s)
{
	fputc('"', f);
	for (; *s; s++) {
		if (*s == '"' || *s == '\\')
			fputc('\\', f);
		fputc(*s, f);
	}
	fputc('"', f);
}

/* a number as Lisp reads it back: 1, 0.25, 28.5 */
static void
lnum(FILE *f, double v)
{
	fprintf(f, "%g", v);
}

/* "ALU_X" -> "alu-x", "atomic_shared" -> "atomic-shared" */
static void
lkey(FILE *f, const char *s)
{
	fputc(':', f);
	for (; *s; s++)
		fputc(*s == '_' ? '-' : tolower((unsigned char)*s), f);
}

static void
header(FILE *f, const char *file, const char *what)
{
	fprintf(f, ";;;; %s - %s (generated, do not edit).\n", file, what);
	fprintf(f, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n");
}

static void
footer_regen(FILE *f)
{
	fprintf(f, ";;;; Regenerate with cmake -DXSPE_REGEN=ON -DXSPE_UCAS_DIR=<ucas> (target cost_gen);\n"
	    ";;;; the test cost_regen checks the committed files against a fresh run.\n");
}

/* ---- x86-64 ---- */

#define XCN(c) [XC_##c] = #c
static const char *const xc_enum[XC_N] = {
	XCN(NONE),
	XCN(ALU), XCN(LEA), XCN(SHIFT), XCN(SHIFTX), XCN(SHIFTCL), XCN(IMUL), XCN(MULX),
	XCN(DIV32), XCN(DIV64), XCN(BITCNT), XCN(BMI), XCN(PDEP), XCN(CMOV), XCN(SETCC),
	XCN(ADC), XCN(BR), XCN(LOAD), XCN(STORE), XCN(CRC32), XCN(LOCK), XCN(LIBM),
	XCN(CVTI2F), XCN(CVTF2I), XCN(MOVX2G), XCN(MOVG2X),
	XCN(VALU), XCN(VALU01), XCN(VSHIFT), XCN(VSHIFTX), XCN(VSHUF), XCN(VPERM),
	XCN(VBLEND), XCN(VBLENDV), XCN(VMUL), XCN(VMULLD), XCN(VMULLQ), XCN(VSAD),
	XCN(VPCMPQ), XCN(VMOVMSK), XCN(VTEST), XCN(VEXTR), XCN(VINSR), XCN(VPMOVX),
	XCN(VPMOVN), XCN(VHADD), XCN(VCMPK),
	XCN(VFADD), XCN(VFMUL), XCN(VFMA), XCN(VFDIVS), XCN(VFDIVD), XCN(VFSQRTS),
	XCN(VFSQRTD), XCN(VRCP), XCN(VROUND), XCN(VFMINMAX), XCN(VFCMP), XCN(VCVT),
	XCN(VCVTW),
	XCN(VGATHERD), XCN(VGATHERQ), XCN(VTERNLOG), XCN(VPOPCNT), XCN(VLZCNT),
	XCN(VGF2P8), XCN(PCLMUL), XCN(AES), XCN(VCOMPRESS), XCN(KOP), XCN(KMOV),
	XCN(VMPSAD), XCN(VLOAD), XCN(VSTORE), XCN(VMASKLD), XCN(VMASKST), XCN(VBCASTG),
};
static const char src_letters[] = "UAIDMEGVZ";
static const char *const vw_key[3] = {":x", ":y", ":z"};

/* the model's name in xspe: GCC's -march for AMD, ucas's own otherwise */
static const char *
model_name(int ua)
{
	const struct uarch *u = &uarchs[ua];

	return !strncmp(u->alias, "znver", 5) ? u->alias : u->name;
}

/* the mnemonic stems a class's description names, one string each */
static void
desc_stems(FILE *f, const char *desc)
{
	char tok[64], part[8][32];
	const char *s = desc;
	int first = 1;

	while (*s) {
		size_t n = 0;
		int np = 0, i;
		char *t;

		while (*s && !(isalnum((unsigned char)*s) || *s == '/'))
			s++;
		while (*s && (isalnum((unsigned char)*s) || *s == '/') && n < sizeof tok - 1)
			tok[n++] = *s++;
		tok[n] = 0;
		if (!n)
			continue;
		/* "paddb/w/d/q": suffixes replace the first part's last letters;
		 * "psll/psrl/psra": alternatives */
		for (t = strtok(tok, "/"); t && np < 8; t = strtok(NULL, "/"))
			snprintf(part[np++], sizeof part[0], "%s", t);
		for (i = 1; i < np; i++) {
			size_t l0 = strlen(part[0]), li = strlen(part[i]);
			if (li <= 2 && li < l0 && isalpha((unsigned char)part[i][0])) {
				char r[32];
				snprintf(r, sizeof r, "%.*s%s", (int)(l0 - li), part[0], part[i]);
				snprintf(part[i], sizeof part[0], "%s", r);
			}
		}
		for (i = 0; i < np; i++) {
			const char *p = part[i];
			size_t k, l = strlen(p);
			int ok = l >= 2 && isalpha((unsigned char)p[0]);
			for (k = 0; ok && k < l; k++)
				ok = islower((unsigned char)p[k]) || isdigit((unsigned char)p[k]);
			if (!ok)
				continue;
			fputs(first ? "" : " ", f);
			lstr(f, p);
			first = 0;
		}
	}
}

static void
write_xclass(const char *dir)
{
	FILE *f = open_out(dir, "xclass.lisp");
	int c;

	header(f, "xclass.lisp", "ucas's x86-64 instruction classes");
	fprintf(f, ";;;; Generated by tools/costgen/costgen.c from ucas %s: src/x86.h (the XC_*\n"
	    ";;;; enum) and src/x86data.c (xc_name, xc_desc). A class groups the forms that\n"
	    ";;;; cost the same; the per-µarch numbers are in <model>.lisp.\n", commit);
	footer_regen(f);
	fprintf(f, "\n(in-package :isa.x86)\n\n");
	fprintf(f, ";; (class ucas-name \"the forms ucas puts in it\" (mnemonic stems of that text))\n");
	fprintf(f, "(defparameter *x86-cost-classes*\n  '(");
	for (c = 1; c < XC_N; c++) {
		if (!xc_enum[c])
			die("x86.h has a class costgen does not name (%d)", c);
		fprintf(f, "%s(", c > 1 ? "\n    " : "");
		lkey(f, xc_enum[c]);
		fputc(' ', f);
		lstr(f, xc_name[c]);
		fputc(' ', f);
		lstr(f, xc_desc[c]);
		fprintf(f, "\n     (");
		desc_stems(f, xc_desc[c]);
		fprintf(f, "))");
	}
	fprintf(f, "))\n");
	fclose(f);
}

static void
write_uarch(const char *dir, int ua)
{
	const struct uarch *u = &uarchs[ua];
	const char *name = model_name(ua);
	char file[64], what[160];
	FILE *f;
	int c, w, i, first;
	const char *colon = strchr(u->desc, ':');

	snprintf(file, sizeof file, "%s.lisp", name);
	snprintf(what, sizeof what, "x86-64 cost model %s, %.*s", name,
	    colon ? (int)(colon - u->desc) : (int)strlen(u->desc), u->desc);
	f = open_out(dir, file);
	header(f, file, what);
	fprintf(f, ";;;; Generated by tools/costgen/costgen.c from ucas %s, src/x86data.c (compiled\n"
	    ";;;; in: uarchs[] and xcost_get(), whose table x86_init() derives from the\n"
	    ";;;; transcribed rows; see that file's header for the method).\n", commit);
	footer_regen(f);
	fprintf(f, ";;;;\n;;;; A row: (class (width latency reciprocal-throughput uops \"ports\" source) ...),\n"
	    ";;;; cycles; width :x scalar or xmm, :y ymm, :z zmm. Sources:\n");
	for (i = 0; src_letters[i]; i++)
		fprintf(f, ";;;;   :%c  %s\n", tolower((unsigned char)src_letters[i]),
		    xsrc_text(src_letters[i]));
	fprintf(f, "\n(in-package :isa.x86)\n\n(defcostmodel %s :isa :x86 :role :cpu :unit :cycle\n  :doc ", name);
	lstr(f, u->desc);
	fprintf(f, "\n  :props (:ucas ");
	lstr(f, u->name);
	fprintf(f, " :alias ");
	lstr(f, u->alias);
	fprintf(f, "\n          :features (");
	for (i = 0, first = 1; i < XF_N; i++)
		if (u->feat & XB(i)) {
			fputs(first ? "" : " ", f);
			lstr(f, xfeat_name[i]);
			first = 0;
		}
	fprintf(f, ")\n          :dispatch %d :rob %d :sched %d :mispredict %d\n          :ports (",
	    u->width, u->rob, u->sched, u->mispredict);
	for (i = 0; i < u->nport; i++) {
		fputs(i ? " " : "", f);
		lstr(f, u->port[i]);
	}
	fprintf(f, "))\n  :rows\n  (");
	for (c = 1, first = 1; c < XC_N; c++) {
		int any = 0;
		for (w = 0; w < 3; w++) {
			const struct xcost *x = xcost_get(ua, c, w);
			char ports[128] = "";
			size_t at = 0;
			if (!x || (w > VW_X && c < XC_VALU))
				continue;
			if (!any) {
				fprintf(f, "%s(", first ? "" : "\n   ");
				lkey(f, xc_enum[c]);
				first = 0;
				any = 1;
			}
			for (i = 0; i < u->nport; i++)
				if (x->ports >> i & 1)
					at += (size_t)snprintf(ports + at, sizeof ports - at, "%s%s",
					    at ? " " : "", u->port[i]);
			fprintf(f, " (%s ", vw_key[w]);
			lnum(f, x->lat);
			fputc(' ', f);
			lnum(f, x->rtp);
			fprintf(f, " %d ", x->uops);
			lstr(f, ports);
			fprintf(f, " :%c)", tolower((unsigned char)x->src));
		}
		if (any)
			fputc(')', f);
	}
	fprintf(f, "))\n");
	fclose(f);
}

/* ---- C text: string literals ---- */

/*
 * The string literals from p on, up to the ';' that ends the declaration:
 * adjacent literals are one string, ',' and '}' end one.  Comments are
 * skipped.  Returns the count; out[] gets malloc'd strings.
 */
static int
c_strings(const char *p, char **out, int max)
{
	char *cur = NULL;
	size_t len = 0;
	int n = 0;

	for (; *p && *p != ';'; p++) {
		if (p[0] == '/' && p[1] == '*') {
			const char *e = strstr(p + 2, "*/");
			if (!e)
				die("unterminated comment");
			p = e + 1;
		} else if (p[0] == '/' && p[1] == '/') {
			while (*p && *p != '\n')
				p++;
		} else if (*p == '"') {
			for (p++; *p && *p != '"'; p++) {
				char ch = *p;
				if (ch == '\\') {
					p++;
					ch = *p == 'n' ? '\n' : *p == 't' ? '\t' : *p;
				}
				cur = realloc(cur, len + 2);
				if (!cur)
					die("out of memory");
				cur[len++] = ch;
				cur[len] = 0;
			}
			if (!cur) {
				cur = calloc(1, 1);
				if (!cur)
					die("out of memory");
			}
		} else if ((*p == ',' || *p == '}') && cur) {
			if (n == max)
				die("too many strings");
			out[n++] = cur;
			cur = NULL;
			len = 0;
		}
	}
	if (cur) {
		if (n == max)
			die("too many strings");
		out[n++] = cur;
	}
	return n;
}

static int
c_array(const char *text, const char *marker, char **out, int max, const char *file)
{
	const char *p = strstr(text, marker);

	if (!p)
		die("%s: no '%s'", file, marker);
	return c_strings(p + strlen(marker), out, max);
}

/* ---- SPIR-V: the gt1030 model ---- */

#define GT1030_RESULTS "tests/gt1030/results/2026-11-11.md"

static char *cname[C_NCLASS + 8], *dgroup[8], *pname[MP_NPAR + 8];
static double cval[C_NCLASS], clat[C_NCLASS], par[MP_NPAR];
static char csrc[C_NCLASS];		/* 'l' listed, 'd' default, 'r' derived */
static char *fuse[32], *folds[8];
static int nfuse, nfolds;

static int
class_find(const char *s)
{
	int k;

	for (k = 0; k < C_NCLASS; k++)
		if (!strcmp(cname[k], s))
			return k;
	return -1;
}

/* the text up to the next ch (or the end), which *s then follows; NULL at the end */
static char *
split(char **s, int ch)
{
	char *t = *s, *e;

	if (!t || !*t)
		return NULL;
	if ((e = strchr(t, ch))) {
		*e = 0;
		*s = e + 1;
	} else
		*s = t + strlen(t);
	return t;
}

static char *
trim(char *s)
{
	char *e;

	while (isspace((unsigned char)*s))
		s++;
	e = s + strlen(s);
	while (e > s && isspace((unsigned char)e[-1]))
		*--e = 0;
	return s;
}

static void
set_class(int k, double v)
{
	cval[k] = v;
	csrc[k] = 'l';
}

/* one `name: value` of the model's body */
static void
model_entry(char *e)
{
	char *colon = strchr(e, ':'), *name, *end;
	double v;
	int k;

	if (!colon)
		die("parse.c: gt1030: '%s' is not 'name: value'", e);
	*colon = 0;
	name = trim(e);
	v = strtod(trim(colon + 1), &end);
	if (*trim(end))
		die("parse.c: gt1030: %s: '%s' is not a number", name, colon + 1);
	if ((k = class_find(name)) >= 0) {
		set_class(k, v);
		return;
	}
	for (k = 0; k < 6; k++)
		if (!strcmp(dgroup[k], name)) {
			/* a dot group sets its u, s and su forms */
			int j, j0 = C_DOT_FIRST + 3 * k;
			for (j = j0; j < j0 + 3; j++)
				set_class(j, v);
			return;
		}
	for (k = 0; k < MP_NPAR; k++)
		if (!strcmp(pname[k], name)) {
			par[k] = v;
			return;
		}
	die("parse.c: gt1030: unknown class or parameter '%s'", name);
}

static void
read_gt1030(void)
{
	char *model = read_file(ucas_dir, "src/model.c");
	char *parse = read_file(ucas_dir, "src/parse.c");
	char *res = read_file(ucas_dir, GT1030_RESULTS);
	char *prelude[1], *body, *end, *line, *rest;
	int k, n;

	n = c_array(model, "cclass_name[C_NCLASS] = {", cname, C_NCLASS + 8, "model.c");
	if (n != C_NCLASS)
		die("model.c: cclass_name has %d names, ucas.h %d classes", n, C_NCLASS);
	if (c_array(model, "dot_group[6] = {", dgroup, 8, "model.c") != 6)
		die("model.c: dot_group is not 6 names");
	if (c_array(model, "mparam_name[MP_NPAR] = {", pname, MP_NPAR + 8, "model.c") != MP_NPAR)
		die("model.c: mparam_name is not MP_NPAR names");
	if (c_array(parse, "static const char prelude[] =", prelude, 1, "parse.c") != 1)
		die("parse.c: the prelude is not one string");

	/* model_new(): what a model that does not list a class has */
	for (k = 0; k < C_NCLASS; k++) {
		cval[k] = 1;
		clat[k] = NAN;
		csrc[k] = 'd';
		if (k >= C_MEM_FIRST && k <= C_MEM_LAST)
			cval[k] = NAN;	/* priced as its fallback */
		if (C_ABSENT(k))
			cval[k] = INFINITY;	/* unavailable */
	}
	cval[C_BITCAST] = 0;
	cval[C_F64] = 1;

	body = strstr(prelude[0], "model gt1030 {");
	if (!body)
		die("parse.c: the prelude has no 'model gt1030 {'");
	body += strlen("model gt1030 {");
	if (!(end = strchr(body, '}')))
		die("parse.c: model gt1030 has no '}'");
	*end = 0;
	for (rest = body; (line = split(&rest, '\n'));) {
		char *l = trim(line), *e, *items;
		if (!*l)
			continue;
		if (!strncmp(l, "fuse ", 5)) {
			if (nfuse < 32)
				fuse[nfuse++] = trim(l + 5);
			continue;
		}
		if (!strncmp(l, "folds", 5)) {
			char *t = trim(l + 5);
			if (*t == ':')
				t = trim(t + 1);
			if (nfolds < 8)
				folds[nfolds++] = t;
			continue;
		}
		if (!strncmp(l, "latency", 7))
			die("parse.c: gt1030 lists latencies; costgen does not read them yet");
		for (items = l; (e = split(&items, ','));)
			if (*trim(e))
				model_entry(e);
	}
	/* parse.c, the end of a model: stores as dear as loads, signed
	 * division and the remainders as the divisions (not inherited here) */
	if (csrc[C_STORE] != 'l') {
		cval[C_STORE] = cval[C_LOAD];
		csrc[C_STORE] = 'r';
	}
	for (k = 0; k < 2; k++) {
		if (csrc[C_SDIV + k] != 'l')
			cval[C_SDIV + k] = cval[C_IDIV + k], csrc[C_SDIV + k] = 'r';
		if (csrc[C_IREM + k] != 'l')
			cval[C_IREM + k] = cval[C_IDIV + k], csrc[C_IREM + k] = 'r';
		if (csrc[C_SREM + k] != 'l') {
			cval[C_SREM + k] = cval[C_SDIV + k] + cval[C_IREM + k] - cval[C_IDIV + k];
			csrc[C_SREM + k] = 'r';
		}
	}

	/*
	 * Latencies: the calibration's table of every test, "| name * | ops |
	 * measured | fitted | prelude | B/step | lat | note |"; a primary
	 * test (*) of one operation of a class gives that class's latency.
	 * f64 is a factor on the float classes, not an operation: skipped.
	 */
	if (!(line = strstr(res, "## Every test")))
		die(GT1030_RESULTS ": no '## Every test'");
	for (rest = line; (line = split(&rest, '\n'));) {
		char *fld[10], *p = line;
		int nf = 0;
		size_t nl;
		double lat;
		if (strncmp(line, "| ", 2))
			continue;
		while (nf < 10 && (p = strchr(p, '|'))) {
			*p++ = 0;
			fld[nf++] = p;
		}
		if (nf < 8)
			continue;
		for (k = 0; k < nf; k++)
			fld[k] = trim(fld[k]);
		nl = strlen(fld[0]);
		if (nl < 2 || strcmp(fld[0] + nl - 2, " *") || strchr(fld[1], ' '))
			continue;
		k = class_find(fld[1]);
		if (k < 0 || k == C_F64 || !isnan(clat[k]))
			continue;
		lat = strtod(fld[6], &p);
		if (p != fld[6] && !*p)
			clat[k] = lat;
	}
}

static void
write_gt1030(const char *dir)
{
	FILE *f = open_out(dir, "gt1030.lisp");
	int k, first;

	read_gt1030();
	header(f, "gt1030.lisp", "SPIR-V cost model gt1030, NVIDIA GeForce GT 1030");
	fprintf(f, ";;;; Generated by tools/costgen/costgen.c from ucas %s, transliterated from\n"
	    ";;;; ucas-language text: the prelude's `model gt1030 { ... }` (a C string in\n"
	    ";;;; src/parse.c), with the class names, dot groups and parameter names of\n"
	    ";;;; src/model.c and the class enum of src/ucas.h; what the model does not\n"
	    ";;;; list follows ucas's rules (model.c model_new(), parse.c's model parser).\n"
	    ";;;; Latencies: " GT1030_RESULTS ", the primary tests of\n"
	    ";;;; one operation (SM clocks a step in one warp); the prelude has none.\n", commit);
	footer_regen(f);
	fprintf(f, ";;;;\n"
	    ";;;; The unit is ucas's: issue cost per warp instruction relative to an fadd,\n"
	    ";;;; measured with the SMs full (throughput). A row: (class (:x latency cost nil nil\n"
	    ";;;; source)); source :listed (the prelude gives it), :default (ucas's price for a\n"
	    ";;;; class a model does not list), :derived (stores as loads, signed division and\n"
	    ";;;; remainders from the others). A class the model lacks has no row: an absent\n"
	    ";;;; one (dot forms, subgroup and catalogue operations) is unavailable, an\n"
	    ";;;; unlisted memory kind is priced by ucas as its fallback. f64 is the factor\n"
	    ";;;; on the float classes at 64 bits.\n");
	fprintf(f, "\n(in-package :isa.spirv)\n\n(defcostmodel gt1030 :isa :spirv :role :gpu :unit :fadd\n  :doc ");
	lstr(f, "NVIDIA GeForce GT 1030 (GP108, sm_61, 3 SMs, warp 32) through SPIR-V, "
	    "measured on the card (driver 580.178.04) by ucas's tests/gt1030: issue cost "
	    "per SPIR-V operation relative to fadd");
	fprintf(f, "\n  :props (:ucas \"gt1030\"");
	for (k = 0; k < MP_NPAR; k++)
		if (par[k] != 0) {
			fputc(' ', f);
			lkey(f, pname[k]);
			fputc(' ', f);
			lnum(f, par[k]);
		}
	fprintf(f, "\n          :folds (");
	for (k = 0; k < nfolds; k++) {
		fputs(k ? " " : "", f);
		lstr(f, folds[k]);
	}
	fprintf(f, ")\n          :fuse (");
	for (k = 0; k < nfuse; k++) {
		fputs(k ? "\n                 " : "", f);
		lstr(f, fuse[k]);
	}
	fprintf(f, "))\n  :rows\n  (");
	for (k = 0, first = 1; k < C_NCLASS; k++) {
		if (isinf(cval[k]) || isnan(cval[k]))
			continue;
		fprintf(f, "%s(", first ? "" : "\n   ");
		first = 0;
		lkey(f, cname[k]);
		fprintf(f, " (:x ");
		if (isnan(clat[k]))
			fputs("nil", f);
		else
			lnum(f, clat[k]);
		fputc(' ', f);
		lnum(f, cval[k]);
		fprintf(f, " nil nil %s))", csrc[k] == 'l' ? ":listed" : csrc[k] == 'd' ?
		    ":default" : ":derived");
	}
	fprintf(f, "))\n");
	fclose(f);
}

int
main(int argc, char **argv)
{
	const char *x86 = NULL, *spirv = NULL;
	int i, ua;

	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "-u") && i + 1 < argc)
			ucas_dir = argv[++i];
		else if (!strcmp(argv[i], "-c") && i + 1 < argc)
			commit = argv[++i];
		else if (!strcmp(argv[i], "--x86") && i + 1 < argc)
			x86 = argv[++i];
		else if (!strcmp(argv[i], "--spirv") && i + 1 < argc)
			spirv = argv[++i];
		else
			die("usage: costgen -u UCAS_DIR -c COMMIT [--x86 DIR] [--spirv DIR]");
	}
	if (!ucas_dir || !commit)
		die("usage: costgen -u UCAS_DIR -c COMMIT [--x86 DIR] [--spirv DIR]");
	if (x86) {
		x86_init();
		write_xclass(x86);
		for (ua = 0; ua < UA_N; ua++)
			write_uarch(x86, ua);
	}
	if (spirv)
		write_gt1030(spirv);
	return 0;
}
