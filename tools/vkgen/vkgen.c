/* SPDX-License-Identifier: GPL-3.0-or-later */
/* vkgen: the Vulkan registry (vk.xml) as Lisp forms for src/isa/vk/gen.

   vkgen -v VERSION -o DIR vk.xml

   Selects Vulkan 1.0-1.3 core (the VK_{BASE_,COMPUTE_,GRAPHICS_,}VERSION_1_x
   features) plus the extensions in EXTENSIONS below, closes the selection
   over the types that members and parameters name, and writes

     DIR/enums.lisp    API constants, enums and bitmasks with their values
     DIR/types.lisp    base types, handles, flags, function pointers, aliases
     DIR/structs.lisp  structs and unions: members, sType, structextends
     DIR/cmds.lisp     commands: result, parameters, queues, tasks, codes
     DIR/dynstate.lisp the registry's dynamic states and their commands
     DIR/formats.lisp  the registry's format descriptions (<formats>) of the selected VkFormats

   The output is a list of macro calls (src/isa/vk/registry.lisp) that
   register the registry at compile time. It depends only on the input, so a
   rerun gives identical bytes. Names stay strings, as the registry spells
   them. Element order is the registry's. */
#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* the extensions a modern desktop renderer needs, beyond 1.3 core */
static const char *const EXTENSIONS[] = {
	"VK_KHR_surface",
	"VK_KHR_swapchain",
	"VK_KHR_dynamic_rendering",
	"VK_KHR_synchronization2",
	"VK_KHR_push_descriptor",
	"VK_KHR_maintenance5",
	"VK_KHR_line_rasterization",
	"VK_KHR_index_type_uint8",
	"VK_EXT_extended_dynamic_state",
	"VK_EXT_extended_dynamic_state2",
	"VK_EXT_extended_dynamic_state3",
	"VK_EXT_vertex_input_dynamic_state",
	"VK_EXT_color_write_enable",
	"VK_EXT_depth_clip_enable",
	"VK_EXT_provoking_vertex",
	"VK_EXT_custom_border_color",
	"VK_EXT_primitive_restart_index",
	"VK_EXT_descriptor_buffer",
	"VK_EXT_debug_utils",
	NULL,
};

/* ---- errors and memory --------------------------------------------------------------------------- */

static void die(const char *fmt, ...)
{
	va_list ap;
	va_start(ap, fmt);
	fprintf(stderr, "vkgen: ");
	vfprintf(stderr, fmt, ap);
	fprintf(stderr, "\n");
	va_end(ap);
	exit(1);
}

static void *xmalloc(size_t n)
{
	void *q = malloc(n ? n : 1);
	if (!q)
		die("out of memory");
	return q;
}

static void *xrealloc(void *q, size_t n)
{
	q = realloc(q, n ? n : 1);
	if (!q)
		die("out of memory");
	return q;
}

static char *xstrndup(const char *s, size_t n)
{
	char *q = xmalloc(n + 1);
	memcpy(q, s, n);
	q[n] = 0;
	return q;
}

/* ---- a small XML reader -------------------------------------------------------------------------- */

typedef struct X X;
struct X {
	char *tag;   /* NULL for a text node */
	char *text;  /* a text node's text, entities decoded */
	char **attr; /* name, value, name, value, ... */
	size_t nattr;
	X **kid;
	size_t nkid;
};

static const char *p, *pend;
static int line = 1;

static void xml_die(const char *what)
{
	die("vk.xml line %d: %s", line, what);
}

static void adv(size_t n)
{
	while (n-- && p < pend)
		if (*p++ == '\n')
			line++;
}

static int at(const char *s)
{
	size_t n = strlen(s);
	return (size_t)(pend - p) >= n && !memcmp(p, s, n);
}

static void skip_past(const char *s)
{
	while (p < pend && !at(s))
		adv(1);
	if (p >= pend)
		xml_die("unterminated construct");
	adv(strlen(s));
}

static char *decode(const char *s, size_t n)
{
	static const char *const ent[][2] = {
		{"&lt;", "<"}, {"&gt;", ">"}, {"&amp;", "&"}, {"&quot;", "\""}, {"&apos;", "'"}};
	char *o = xmalloc(n + 1), *q = o;
	size_t i = 0;
	while (i < n) {
		if (s[i] == '&') {
			size_t k;
			for (k = 0; k < 5; k++) {
				size_t m = strlen(ent[k][0]);
				if (n - i >= m && !memcmp(s + i, ent[k][0], m)) {
					*q++ = ent[k][1][0];
					i += m;
					break;
				}
			}
			if (k == 5)
				xml_die("unknown entity");
		} else
			*q++ = s[i++];
	}
	*q = 0;
	return o;
}

static void add_kid(X *x, X *k)
{
	x->kid = xrealloc(x->kid, (x->nkid + 1) * sizeof *x->kid);
	x->kid[x->nkid++] = k;
}

static void skip_ws(void)
{
	while (p < pend && isspace((unsigned char)*p))
		adv(1);
}

static char *name_tok(void)
{
	const char *s = p;
	while (p < pend && (isalnum((unsigned char)*p) || strchr("_-:.", *p)))
		adv(1);
	if (p == s)
		xml_die("name expected");
	return xstrndup(s, (size_t)(p - s));
}

/* at the '<' of a start tag: the element and everything inside it */
static X *parse_elem(void)
{
	X *x = xmalloc(sizeof *x);
	memset(x, 0, sizeof *x);
	adv(1);
	x->tag = name_tok();
	for (;;) {
		char *n, q;
		const char *s;
		skip_ws();
		if (at("/>")) {
			adv(2);
			return x;
		}
		if (at(">")) {
			adv(1);
			break;
		}
		n = name_tok();
		skip_ws();
		if (!at("="))
			xml_die("= expected");
		adv(1);
		skip_ws();
		q = *p;
		if (q != '"' && q != '\'')
			xml_die("quote expected");
		adv(1);
		s = p;
		while (p < pend && *p != q)
			adv(1);
		x->attr = xrealloc(x->attr, (x->nattr + 2) * sizeof *x->attr);
		x->attr[x->nattr++] = n;
		x->attr[x->nattr++] = decode(s, (size_t)(p - s));
		adv(1);
	}
	for (;;) {
		if (p >= pend)
			xml_die("unterminated element");
		if (at("<!--")) {
			skip_past("-->");
		} else if (at("</")) {
			adv(2);
			free(name_tok());
			skip_ws();
			adv(1);
			return x;
		} else if (at("<")) {
			add_kid(x, parse_elem());
		} else {
			const char *s = p;
			X *t;
			while (p < pend && *p != '<')
				adv(1);
			t = xmalloc(sizeof *t);
			memset(t, 0, sizeof *t);
			t->text = decode(s, (size_t)(p - s));
			add_kid(x, t);
		}
	}
}

static X *parse_xml(const char *buf, size_t n)
{
	p = buf;
	pend = buf + n;
	for (;;) {
		skip_ws();
		if (at("<?"))
			skip_past("?>");
		else if (at("<!--"))
			skip_past("-->");
		else if (at("<!"))
			skip_past(">");
		else if (at("<"))
			return parse_elem();
		else
			xml_die("element expected");
	}
}

static const char *attr(const X *x, const char *name)
{
	size_t i;
	for (i = 0; i + 1 < x->nattr; i += 2)
		if (!strcmp(x->attr[i], name))
			return x->attr[i + 1];
	return NULL;
}

static int is(const X *x, const char *tag)
{
	return x->tag && !strcmp(x->tag, tag);
}

static X *child(const X *x, const char *tag)
{
	size_t i;
	for (i = 0; i < x->nkid; i++)
		if (is(x->kid[i], tag))
			return x->kid[i];
	return NULL;
}

/* the text of an element: its text nodes and its children's, except <comment> */
static void text_into(const X *x, char **buf, size_t *len)
{
	size_t i;
	if (!x->tag) {
		size_t n = strlen(x->text);
		*buf = xrealloc(*buf, *len + n + 1);
		memcpy(*buf + *len, x->text, n + 1);
		*len += n;
		return;
	}
	if (is(x, "comment"))
		return;
	for (i = 0; i < x->nkid; i++)
		text_into(x->kid[i], buf, len);
}

static char *text_of(const X *x)
{
	char *b = xmalloc(1);
	size_t n = 0;
	b[0] = 0;
	text_into(x, &b, &n);
	return b;
}

/* does the api (or supported) attribute include "vulkan"? Absent: every API */
static int for_vulkan(const X *x)
{
	const char *a = attr(x, "api"), *s;
	if (!a)
		a = attr(x, "supported");
	if (!a)
		return 1;
	for (s = a; *s;) {
		size_t n = strcspn(s, ",");
		if (n == 6 && !memcmp(s, "vulkan", 6))
			return 1;
		s += n;
		if (*s == ',')
			s++;
	}
	return 0;
}

/* ---- name sets ----------------------------------------------------------------------------------- */

typedef struct {
	char **k;
	void **v;
	size_t cap, n;
} Set;

static unsigned long hash(const char *s)
{
	unsigned long h = 5381;
	while (*s)
		h = h * 33 + (unsigned char)*s++;
	return h;
}

static size_t set_slot(const Set *s, const char *k)
{
	size_t i = hash(k) & (s->cap - 1);
	while (s->k[i] && strcmp(s->k[i], k))
		i = (i + 1) & (s->cap - 1);
	return i;
}

static void *set_get(const Set *s, const char *k)
{
	size_t i;
	if (!s->cap)
		return NULL;
	i = set_slot(s, k);
	return s->k[i] ? s->v[i] : NULL;
}

static int set_has(const Set *s, const char *k)
{
	return s->cap && s->k[set_slot(s, k)] != NULL;
}

static void set_put(Set *s, const char *k, void *v)
{
	size_t i;
	if (2 * (s->n + 1) > s->cap) {
		Set o = *s;
		size_t j;
		s->cap = o.cap ? 2 * o.cap : 1024;
		s->k = xmalloc(s->cap * sizeof *s->k);
		s->v = xmalloc(s->cap * sizeof *s->v);
		memset(s->k, 0, s->cap * sizeof *s->k);
		s->n = 0;
		for (j = 0; j < o.cap; j++)
			if (o.k[j]) {
				i = set_slot(s, o.k[j]);
				s->k[i] = o.k[j];
				s->v[i] = o.v[j];
				s->n++;
			}
		free(o.k);
		free(o.v);
	}
	i = set_slot(s, k);
	if (!s->k[i]) {
		s->k[i] = xstrndup(k, strlen(k));
		s->n++;
	}
	s->v[i] = v;
}

/* ---- selection ----------------------------------------------------------------------------------- */

static Set types;    /* name -> <type> element (for vulkan) */
static Set commands; /* name -> <command> element */
static Set selected; /* selected type and command names -> the feature/extension requiring them */
static Set chosen;   /* chosen feature and extension names */
static Set extseen;  /* names of <enum extends> values already added */
static Set allext;   /* every <enum extends> of the registry -> its Ext (for aliases of unselected values) */
static Set coreval;  /* names of the values in <enums> blocks */
static Set fmtval;   /* the VkFormat values written to enums.lisp */

/* the <enum extends> values to add, in selection order */
typedef struct {
	const char *type;
	const X *e;
	const char *extnumber;
} Ext;
static Ext *exts;
static size_t nexts;

static int version_ok(const char *name)
{
	static const char *const pre[] = {"VK_VERSION_1_", "VK_BASE_VERSION_1_", "VK_COMPUTE_VERSION_1_",
					  "VK_GRAPHICS_VERSION_1_", NULL};
	size_t i;
	for (i = 0; pre[i]; i++) {
		size_t n = strlen(pre[i]);
		if (!strncmp(name, pre[i], n))
			return name[n] >= '0' && name[n] <= '3' && name[n + 1] == 0;
	}
	return 0;
}

/* a depends expression: names joined by + (and) and , (or), with
   parentheses; true when the named versions and extensions are chosen */
static const char *dp;
static int dep_or(void);
static int dep_atom(void)
{
	const char *s;
	char *n, *c;
	int v;
	if (*dp == '(') {
		dp++;
		v = dep_or();
		if (*dp == ')')
			dp++;
		return v;
	}
	s = dp;
	while (*dp && !strchr("+,()", *dp))
		dp++;
	n = xstrndup(s, (size_t)(dp - s));
	if ((c = strstr(n, "::")) != NULL) /* VK_KHR_x::feature: the extension */
		*c = 0;
	v = version_ok(n) || set_has(&chosen, n);
	free(n);
	return v;
}
static int dep_and(void)
{
	int v = dep_atom();
	while (*dp == '+') {
		dp++;
		v = dep_atom() && v;
	}
	return v;
}
static int dep_or(void)
{
	int v = dep_and();
	while (*dp == ',') {
		dp++;
		v = dep_and() || v;
	}
	return v;
}
static int depends_ok(const X *x)
{
	const char *d = attr(x, "depends");
	if (!d)
		return 1;
	dp = d;
	return dep_or();
}

static int c_builtin(const char *t)
{
	static const char *const b[] = {"void", "char", "float", "double", "int", "int8_t", "uint8_t",
					"int16_t", "uint16_t", "int32_t", "uint32_t", "int64_t", "uint64_t",
					"size_t", NULL};
	size_t i;
	for (i = 0; b[i]; i++)
		if (!strcmp(b[i], t))
			return 1;
	return 0;
}

/* the type named in a <member>, <param> or <proto> */
static const char *type_in(const X *m)
{
	X *t = child(m, "type");
	return t ? text_of(t) : NULL;
}

static void select_type(const char *name, const char *by)
{
	X *t;
	size_t i;
	if (!name || c_builtin(name) || set_has(&selected, name))
		return;
	t = set_get(&types, name);
	if (!t)
		return; /* a platform type (Display, HANDLE, ...) */
	set_put(&selected, name, (void *)by);
	if (attr(t, "alias")) {
		select_type(attr(t, "alias"), by);
		return;
	}
	if (attr(t, "requires"))
		select_type(attr(t, "requires"), by);
	if (attr(t, "bitvalues"))
		select_type(attr(t, "bitvalues"), by);
	for (i = 0; i < t->nkid; i++) {
		X *k = t->kid[i];
		if (is(k, "member") && for_vulkan(k))
			select_type(type_in(k), by);
		else if (is(k, "type"))
			select_type(text_of(k), by);
	}
}

static void select_command(const char *name, const char *by)
{
	X *c = set_get(&commands, name);
	size_t i;
	if (!c)
		die("unknown command %s", name);
	if (set_has(&selected, name))
		return;
	set_put(&selected, name, (void *)by);
	if (attr(c, "alias")) {
		select_command(attr(c, "alias"), by);
		return;
	}
	for (i = 0; i < c->nkid; i++)
		if ((is(c->kid[i], "param") && for_vulkan(c->kid[i])) || is(c->kid[i], "proto"))
			select_type(type_in(c->kid[i]), by);
}

static void select_require(const X *r, const char *by, const char *extnumber)
{
	size_t i;
	if (!for_vulkan(r) || !depends_ok(r))
		return;
	for (i = 0; i < r->nkid; i++) {
		X *k = r->kid[i];
		const char *n = k->tag ? attr(k, "name") : NULL;
		if (!n || !for_vulkan(k))
			continue;
		if (is(k, "type"))
			select_type(n, by);
		else if (is(k, "command"))
			select_command(n, by);
		else if (is(k, "enum") && attr(k, "extends") && !set_has(&extseen, n)) {
			set_put(&extseen, n, k);
			exts = xrealloc(exts, (nexts + 1) * sizeof *exts);
			exts[nexts].type = attr(k, "extends");
			exts[nexts].e = k;
			exts[nexts].extnumber = attr(k, "extnumber") ? attr(k, "extnumber") : extnumber;
			nexts++;
		}
	}
}

/* ---- output -------------------------------------------------------------------------------------- */

static FILE *out;
static const char *version, *outdir;

static void open_out(const char *file, const char *what)
{
	char path[4096];
	snprintf(path, sizeof path, "%s/%s", outdir, file);
	out = fopen(path, "w");
	if (!out)
		die("cannot write %s", path);
	fprintf(out, ";;;; %s - %s (generated, do not edit).\n", file, what);
	fprintf(out, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n");
	fprintf(out, ";;;;\n;;;; Generated by tools/vkgen/vkgen.c from registry/vk.xml\n");
	fprintf(out, ";;;; (KhronosGroup/Vulkan-Headers %s): Vulkan 1.0-1.3 core and the extensions\n", version);
	fprintf(out, ";;;; listed in vkgen.c. The registry is Copyright 2015-2026 The Khronos Group Inc.,\n");
	fprintf(out, ";;;; Apache-2.0 OR MIT. Regenerate with cmake -DXSPE_REGEN=ON (target vk_gen).\n\n");
	fprintf(out, "(in-package :isa.vk)\n\n");
}

static void close_out(void)
{
	if (fclose(out))
		die("write error");
}

static void str(const char *s)
{
	fputc('"', out);
	for (; *s; s++) {
		if (*s == '"' || *s == '\\')
			fputc('\\', out);
		fputc(*s, out);
	}
	fputc('"', out);
}

/* a value as the registry writes it: decimal, 0x hex, a float, or one of
   the C expressions of the API Constants ((~0U), (~0ULL), ...) */
static void value(const char *v, const char *ctype)
{
	if (!strcmp(v, "(~0U)"))
		fprintf(out, "#xFFFFFFFF");
	else if (!strcmp(v, "(~1U)"))
		fprintf(out, "#xFFFFFFFE");
	else if (!strcmp(v, "(~2U)"))
		fprintf(out, "#xFFFFFFFD");
	else if (!strcmp(v, "(~0ULL)"))
		fprintf(out, "#xFFFFFFFFFFFFFFFF");
	else if (ctype && !strcmp(ctype, "float")) {
		size_t n = strlen(v);
		fprintf(out, "%.*s", (int)(n && (v[n - 1] == 'F' || v[n - 1] == 'f') ? n - 1 : n), v);
	} else if (!strncmp(v, "0x", 2) || !strncmp(v, "0X", 2))
		fprintf(out, "#x%llX", strtoull(v + 2, NULL, 16));
	else if (v[0] == '-' || isdigit((unsigned char)v[0]))
		fprintf(out, "%lld", strtoll(v, NULL, 10));
	else
		die("cannot read value %s", v);
}

/* the value of an <enum> inside <enums>, or added by a <require> */
static void enum_value(const X *e, const char *extnumber)
{
	const char *v = attr(e, "value"), *b = attr(e, "bitpos"), *o = attr(e, "offset");
	if (attr(e, "alias")) {
		fprintf(out, ":alias ");
		str(attr(e, "alias"));
	} else if (v)
		value(v, NULL);
	else if (b)
		fprintf(out, "#x%llX", 1ULL << atoi(b));
	else if (o) {
		long long n;
		if (!extnumber)
			die("enum %s: offset without an extension number", attr(e, "name"));
		n = 1000000000LL + (atoll(extnumber) - 1) * 1000 + atoll(o);
		if (attr(e, "dir") && !strcmp(attr(e, "dir"), "-"))
			n = -n;
		fprintf(out, "%lld", n);
	} else
		die("enum %s has no value", attr(e, "name"));
}

static void write_enums(const X *reg)
{
	size_t i, j, k;
	open_out("enums.lisp", "Vulkan API constants, enums and bitmasks");
	fprintf(out, ";; (vk-constants (\"NAME\" value) ...)\n");
	fprintf(out, ";; (vk-enum \"VkType\" (\"VK_NAME\" value) ...)\n");
	fprintf(out, ";; (vk-bitmask \"VkTypeFlagBits\" width (\"VK_NAME_BIT\" value) ...)\n");
	fprintf(out, ";; An entry (\"VK_NAME_KHR\" :alias \"VK_NAME\") is another name of a value.\n\n");
	for (i = 0; i < reg->nkid; i++) {
		X *es = reg->kid[i];
		const char *name, *type;
		if (!is(es, "enums"))
			continue;
		name = attr(es, "name");
		type = attr(es, "type");
		if (!strcmp(name, "API Constants")) {
			fprintf(out, "(vk-constants");
			for (j = 0; j < es->nkid; j++) {
				X *e = es->kid[j];
				if (!is(e, "enum") || !for_vulkan(e))
					continue;
				fprintf(out, "\n  (");
				str(attr(e, "name"));
				fputc(' ', out);
				if (attr(e, "alias")) {
					fprintf(out, ":alias ");
					str(attr(e, "alias"));
				} else
					value(attr(e, "value"), attr(e, "type"));
				fputc(')', out);
			}
			fprintf(out, ")\n\n");
			continue;
		}
		if (!set_has(&selected, name))
			continue;
		if (type && !strcmp(type, "bitmask"))
			fprintf(out, "(vk-bitmask \"%s\" %s", name, attr(es, "bitwidth") ? attr(es, "bitwidth") : "32");
		else
			fprintf(out, "(vk-enum \"%s\"", name);
		for (j = 0; j < es->nkid; j++) {
			X *e = es->kid[j];
			if (!is(e, "enum") || !for_vulkan(e))
				continue;
			fprintf(out, "\n  (");
			str(attr(e, "name"));
			fputc(' ', out);
			enum_value(e, NULL);
			fputc(')', out);
			if (!strcmp(name, "VkFormat"))
				set_put(&fmtval, attr(e, "name"), (void *)e);
		}
		for (k = 0; k < nexts; k++)
			if (!strcmp(exts[k].type, name)) {
				/* an alias of a value outside the selection (promoted to a
				   later version): that value first, under its own name */
				const char *al = attr(exts[k].e, "alias");
				if (al && !set_has(&extseen, al) && !set_has(&coreval, al) && set_has(&allext, al)) {
					const Ext *t = set_get(&allext, al);
					fprintf(out, "\n  (");
					str(al);
					fputc(' ', out);
					enum_value(t->e, t->extnumber);
					fputc(')', out);
					set_put(&extseen, al, (void *)t);
				}
				fprintf(out, "\n  (");
				str(attr(exts[k].e, "name"));
				fputc(' ', out);
				enum_value(exts[k].e, exts[k].extnumber);
				fputc(')', out);
				if (!strcmp(name, "VkFormat"))
					set_put(&fmtval, attr(exts[k].e, "name"), (void *)exts[k].e);
			}
		fprintf(out, ")\n\n");
	}
	close_out();
}

/* the declaration of a <member>/<param>: the options after name and type */
static void decl_options(const X *m)
{
	size_t i;
	int seen_type = 0, seen_name = 0, ptr = 0, cnst = 0, bits = 0, nd = 0, d;
	char *dims[4];
	for (i = 0; i < m->nkid; i++) {
		X *k = m->kid[i];
		if (is(k, "type"))
			seen_type = 1;
		else if (is(k, "name"))
			seen_name = 1;
		else if (is(k, "enum")) {
			if (nd < 4)
				dims[nd++] = text_of(k);
		} else if (!k->tag) {
			const char *s = k->text;
			if (!seen_type && strstr(s, "const"))
				cnst = 1;
			else if (seen_type && !seen_name) {
				for (; *s; s++)
					if (*s == '*')
						ptr++;
			} else if (seen_name) {
				for (; *s; s++) {
					if (*s == '[' && isdigit((unsigned char)s[1]) && nd < 4)
						dims[nd++] = xstrndup(s + 1, strspn(s + 1, "0123456789"));
					else if (*s == ':')
						bits = atoi(s + 1);
				}
			}
		}
	}
	if (cnst)
		fprintf(out, " :const");
	if (ptr)
		fprintf(out, " :ptr %d", ptr);
	if (nd) {
		fprintf(out, " :array (");
		for (d = 0; d < nd; d++) {
			if (d)
				fputc(' ', out);
			if (isdigit((unsigned char)dims[d][0]))
				fprintf(out, "%s", dims[d]);
			else
				str(dims[d]);
		}
		fputc(')', out);
	}
	if (bits)
		fprintf(out, " :bits %d", bits);
	if (attr(m, "len")) {
		fprintf(out, " :len ");
		str(attr(m, "len"));
	}
	if (attr(m, "optional")) {
		const char *o = attr(m, "optional");
		if (!strcmp(o, "true"))
			fprintf(out, " :optional");
		else if (!strcmp(o, "false,true"))
			fprintf(out, " :optional-count");
		else if (!strcmp(o, "true,false"))
			fprintf(out, " :optional");
		else if (!strcmp(o, "true,true"))
			fprintf(out, " :optional :optional-count");
	}
	if (attr(m, "externsync"))
		fprintf(out, " :sync");
}

static void write_member(const X *m)
{
	fprintf(out, "\n  (");
	str(text_of(child(m, "name")));
	fputc(' ', out);
	str(type_in(m));
	decl_options(m);
	fputc(')', out);
}

static const char *type_name(const X *t)
{
	const X *proto = child(t, "proto"); /* a funcpointer */
	if (attr(t, "name"))
		return attr(t, "name");
	if (child(t, "name"))
		return text_of(child(t, "name"));
	return proto && child(proto, "name") ? text_of(child(proto, "name")) : NULL;
}

static void write_types(const X *tys)
{
	size_t i;
	open_out("types.lisp", "Vulkan base types, handles, flags and function pointers");
	fprintf(out, ";; (vk-basetype \"VkBool32\" \"uint32_t\")\n");
	fprintf(out, ";; (vk-handle \"VkBuffer\" :non-dispatchable \"VkDevice\")  ; kind and parent\n");
	fprintf(out, ";; (vk-flags \"VkCullModeFlags\" 32 \"VkCullModeFlagBits\")\n");
	fprintf(out, ";; (vk-enum-type \"VkCompareOp\")  ; an enum type with no values in the selection\n");
	fprintf(out, ";; (vk-alias \"VkRenderingInfoKHR\" \"VkRenderingInfo\")\n\n");
	for (i = 0; i < tys->nkid; i++) {
		X *t = tys->kid[i];
		const char *cat, *name;
		if (!is(t, "type") || !for_vulkan(t))
			continue;
		cat = attr(t, "category");
		name = type_name(t);
		if (!cat || !name || !set_has(&selected, name) || set_get(&types, name) != t)
			continue;
		if (attr(t, "alias")) {
			if (strcmp(cat, "struct") && strcmp(cat, "union"))
				fprintf(out, "(vk-alias \"%s\" \"%s\")\n", name, attr(t, "alias"));
		} else if (!strcmp(cat, "basetype")) {
			fprintf(out, "(vk-basetype \"%s\"", name);
			if (type_in(t))
				fprintf(out, " \"%s\"", type_in(t));
			fprintf(out, ")\n");
		} else if (!strcmp(cat, "handle")) {
			const char *mac = type_in(t);
			fprintf(out, "(vk-handle \"%s\" %s", name,
				mac && strstr(mac, "NON_DISPATCHABLE") ? ":non-dispatchable" : ":dispatchable");
			if (attr(t, "parent"))
				fprintf(out, " \"%s\"", attr(t, "parent"));
			fprintf(out, ")\n");
		} else if (!strcmp(cat, "bitmask")) {
			const char *bits = attr(t, "requires") ? attr(t, "requires") : attr(t, "bitvalues");
			fprintf(out, "(vk-flags \"%s\" %d", name, !strcmp(type_in(t), "VkFlags64") ? 64 : 32);
			if (bits)
				fprintf(out, " \"%s\"", bits);
			fprintf(out, ")\n");
		} else if (!strcmp(cat, "funcpointer")) {
			fprintf(out, "(vk-funcpointer \"%s\")\n", name);
		} else if (!strcmp(cat, "enum")) {
			fprintf(out, "(vk-enum-type \"%s\")\n", name);
		}
	}
	close_out();
}

static void write_structs(const X *tys)
{
	size_t i, j;
	open_out("structs.lisp", "Vulkan structs and unions");
	fprintf(out, ";; (vk-struct \"VkName\" (options...) (\"member\" \"type\" options...) ...); vk-union alike\n");
	fprintf(out, ";; struct options: :stype \"VK_STRUCTURE_TYPE_...\" :extends (\"VkX\" ...) :returned\n");
	fprintf(out, ";;   :in \"the feature or extension that brought it into the selection\"\n");
	fprintf(out, ";; member options: :const :ptr depth :array (dims...) :bits width :len \"expr\"\n");
	fprintf(out, ";;   :optional :optional-count (the count may be 0) :sync (externally synchronized)\n");
	fprintf(out, ";; (vk-alias \"VkXKHR\" \"VkX\") names a struct again.\n\n");
	for (i = 0; i < tys->nkid; i++) {
		X *t = tys->kid[i];
		const char *cat, *name, *stype = NULL;
		int sp = 0;
		if (!is(t, "type") || !for_vulkan(t))
			continue;
		cat = attr(t, "category");
		name = attr(t, "name");
		if (!cat || !name || !set_has(&selected, name) || set_get(&types, name) != t)
			continue;
		if (strcmp(cat, "struct") && strcmp(cat, "union"))
			continue;
		if (attr(t, "alias")) {
			fprintf(out, "(vk-alias \"%s\" \"%s\")\n\n", name, attr(t, "alias"));
			continue;
		}
		for (j = 0; j < t->nkid; j++)
			if (is(t->kid[j], "member") && for_vulkan(t->kid[j]) && attr(t->kid[j], "values") &&
			    !strcmp(text_of(child(t->kid[j], "name")), "sType"))
				stype = attr(t->kid[j], "values");
		fprintf(out, "(vk-%s \"%s\" (", cat, name);
		if (stype) {
			fprintf(out, ":stype \"%s\"", stype);
			sp = 1;
		}
		if (attr(t, "structextends")) {
			/* the extended structs that are in the selection */
			const char *s = attr(t, "structextends");
			int ne = 0;
			while (*s) {
				size_t n = strcspn(s, ",");
				char *e = xstrndup(s, n);
				if (set_has(&selected, e)) {
					fprintf(out, "%s\"%s\"", ne ? " " : (sp ? " :extends (" : ":extends ("), e);
					ne++;
				}
				free(e);
				s += n + (s[n] == ',');
			}
			if (ne) {
				fputc(')', out);
				sp = 1;
			}
		}
		if (attr(t, "returnedonly")) {
			fprintf(out, "%s:returned", sp ? " " : "");
			sp = 1;
		}
		fprintf(out, "%s:in \"%s\")", sp ? " " : "", (const char *)set_get(&selected, name));
		for (j = 0; j < t->nkid; j++)
			if (is(t->kid[j], "member") && for_vulkan(t->kid[j]))
				write_member(t->kid[j]);
		fprintf(out, ")\n\n");
	}
	close_out();
}

static void write_cmds(const X *cmds)
{
	static const char *const opt[][2] = {{"queues", "queues"},	   {"renderpass", "pass"},
					     {"cmdbufferlevel", "levels"}, {"tasks", "tasks"},
					     {"successcodes", "success"},  {"errorcodes", "errors"}};
	size_t i, j, k;
	open_out("cmds.lisp", "Vulkan commands");
	fprintf(out, ";; (vk-command \"vkName\" \"result type\" (options...) (\"param\" \"type\" options...) ...)\n");
	fprintf(out, ";; options: :in \"provider\" :queues :pass (inside, outside or both render pass kinds)\n");
	fprintf(out, ";;   :levels (command buffer levels) :tasks (action, state, synchronization, ...)\n");
	fprintf(out, ";;   :success :errors (result codes); parameter options as for struct members\n");
	fprintf(out, ";; (vk-command-alias \"vkNameKHR\" \"vkName\")\n\n");
	for (i = 0; i < cmds->nkid; i++) {
		X *c = cmds->kid[i];
		X *proto;
		const char *name;
		if (!is(c, "command") || !for_vulkan(c))
			continue;
		proto = child(c, "proto");
		name = attr(c, "name") ? attr(c, "name") : text_of(child(proto, "name"));
		if (!set_has(&selected, name) || set_get(&commands, name) != c)
			continue;
		if (attr(c, "alias")) {
			fprintf(out, "(vk-command-alias \"%s\" \"%s\")\n\n", name, attr(c, "alias"));
			continue;
		}
		fprintf(out, "(vk-command \"%s\" \"%s\" (:in \"%s\"", name, type_in(proto),
			(const char *)set_get(&selected, name));
		for (k = 0; k < sizeof opt / sizeof opt[0]; k++)
			if (attr(c, opt[k][0])) {
				fprintf(out, " :%s ", opt[k][1]);
				str(attr(c, opt[k][0]));
			}
		fputc(')', out);
		for (j = 0; j < c->nkid; j++)
			if (is(c->kid[j], "param") && for_vulkan(c->kid[j]))
				write_member(c->kid[j]);
		fprintf(out, ")\n\n");
	}
	close_out();
}

static void write_dynstate(const X *ds)
{
	size_t i, j;
	open_out("dynstate.lisp", "Vulkan dynamic states and the commands that set them");
	fprintf(out, ";; (vk-dynamic-state \"name\" (:substate \"Pipeline Substate,...\" :rasterization t\n");
	fprintf(out, ";;                            :conditions (\"state or special\" ...))\n");
	fprintf(out, ";;   (\"vkCmdSetX\" \"VK_DYNAMIC_STATE_X\" [:pipeline-only]) ...)\n");
	fprintf(out, ";; Only the states with a selected command are listed.\n\n");
	for (i = 0; ds && i < ds->nkid; i++) {
		X *d = ds->kid[i];
		int any = 0, nc = 0;
		if (!is(d, "dynamicstate"))
			continue;
		for (j = 0; j < d->nkid; j++)
			if (is(d->kid[j], "dynamicstatecmd") && set_has(&selected, attr(d->kid[j], "name")))
				any = 1;
		if (!any)
			continue;
		fprintf(out, "(vk-dynamic-state \"%s\" (:substate ", attr(d, "name"));
		str(attr(d, "pipelinesubstate") ? attr(d, "pipelinesubstate") : "");
		if (attr(d, "requiresrasterization"))
			fprintf(out, " :rasterization t");
		for (j = 0; j < d->nkid; j++)
			if (is(d->kid[j], "statecondition")) {
				const char *s = attr(d->kid[j], "state");
				fprintf(out, "%s", nc++ ? " " : " :conditions (");
				str(s ? s : attr(d->kid[j], "special"));
			}
		if (nc)
			fputc(')', out);
		fputc(')', out);
		for (j = 0; j < d->nkid; j++) {
			X *k = d->kid[j];
			if (!is(k, "dynamicstatecmd") || !set_has(&selected, attr(k, "name")))
				continue;
			fprintf(out, "\n  (\"%s\"", attr(k, "name"));
			if (attr(k, "pipeline"))
				fprintf(out, " \"%s\"", attr(k, "pipeline"));
			if (attr(k, "pipelineonly"))
				fprintf(out, " :pipeline-only");
			fputc(')', out);
		}
		fprintf(out, ")\n\n");
	}
	close_out();
}

/* the <formats> block: block size and extent, packing, compression and the
   components of every VkFormat the selection has (planar formats included) */
static void write_formats(const X *fs)
{
	static const char *const opt[][2] = {{"class", "class"}, {"blockSize", "block-size"},
		{"texelsPerBlock", "texels"}, {"packed", "packed"}, {"compressed", "compressed"},
		{"chroma", "chroma"}};
	size_t i, j, k;
	open_out("formats.lisp", "Vulkan format descriptions");
	fprintf(out, ";; (vk-format \"VK_FORMAT_X\" (:class \"c\" :block-size bytes :texels n\n");
	fprintf(out, ";;                           [:extent (w h d)] [:packed bits] [:compressed \"BC\"] [:chroma \"420\"])\n");
	fprintf(out, ";;   (\"R\" bits \"UNORM\" [:plane i]) ...)\n");
	fprintf(out, ";; Components are in the registry's order: for a packed format most\n");
	fprintf(out, ";; significant first, otherwise memory order; BITS is :compressed for a\n");
	fprintf(out, ";; block-compressed format.\n\n");
	for (i = 0; fs && i < fs->nkid; i++) {
		X *f = fs->kid[i];
		if (!is(f, "format") || !set_has(&fmtval, attr(f, "name")))
			continue;
		fprintf(out, "(vk-format \"%s\" (", attr(f, "name"));
		for (k = 0; k < sizeof opt / sizeof opt[0]; k++) {
			const char *v = attr(f, opt[k][0]);
			if (!v)
				continue;
			fprintf(out, "%s:%s ", k ? " " : "", opt[k][1]);
			if (isdigit((unsigned char)v[0]) && strcmp(opt[k][0], "class") && strcmp(opt[k][0], "chroma"))
				fprintf(out, "%s", v);
			else
				str(v);
		}
		if (attr(f, "blockExtent")) {
			const char *e = attr(f, "blockExtent");
			fprintf(out, " :extent (");
			for (; *e; e++)
				fputc(*e == ',' ? ' ' : *e, out);
			fputc(')', out);
		}
		fputc(')', out);
		for (j = 0; j < f->nkid; j++) {
			X *c = f->kid[j];
			const char *bits;
			if (!is(c, "component"))
				continue;
			bits = attr(c, "bits");
			fprintf(out, "\n  (\"%s\" %s ", attr(c, "name"), strcmp(bits, "compressed") ? bits : ":compressed");
			str(attr(c, "numericFormat"));
			if (attr(c, "planeIndex"))
				fprintf(out, " :plane %s", attr(c, "planeIndex"));
			fputc(')', out);
		}
		fprintf(out, ")\n\n");
	}
	close_out();
}

int main(int argc, char **argv)
{
	const char *in = NULL;
	FILE *f;
	char *buf;
	long n;
	X *reg, *tys = NULL, *cmds = NULL, *exl = NULL, *ds = NULL, *fs = NULL;
	size_t i, j;
	int a;
	for (a = 1; a < argc; a++) {
		if (!strcmp(argv[a], "-v") && a + 1 < argc)
			version = argv[++a];
		else if (!strcmp(argv[a], "-o") && a + 1 < argc)
			outdir = argv[++a];
		else
			in = argv[a];
	}
	if (!in || !version || !outdir) {
		fprintf(stderr, "usage: vkgen -v VERSION -o DIR vk.xml\n");
		return 2;
	}
	f = fopen(in, "rb");
	if (!f)
		die("cannot read %s", in);
	fseek(f, 0, SEEK_END);
	n = ftell(f);
	fseek(f, 0, SEEK_SET);
	buf = xmalloc((size_t)n);
	if (fread(buf, 1, (size_t)n, f) != (size_t)n)
		die("cannot read %s", in);
	fclose(f);
	reg = parse_xml(buf, (size_t)n);

	for (i = 0; i < reg->nkid; i++) {
		X *k = reg->kid[i];
		if (is(k, "types"))
			tys = k;
		else if (is(k, "commands"))
			cmds = k;
		else if (is(k, "extensions"))
			exl = k;
		else if (is(k, "dynamicstates"))
			ds = k;
		else if (is(k, "formats"))
			fs = k;
	}
	if (!tys || !cmds || !exl)
		die("%s is not a Vulkan registry", in);
	for (i = 0; i < tys->nkid; i++) {
		X *t = tys->kid[i];
		if (is(t, "type") && for_vulkan(t) && type_name(t))
			set_put(&types, type_name(t), t);
	}
	for (i = 0; i < cmds->nkid; i++) {
		X *c = cmds->kid[i];
		if (is(c, "command") && for_vulkan(c))
			set_put(&commands, attr(c, "name") ? attr(c, "name") : text_of(child(child(c, "proto"), "name")),
				c);
	}

	/* every value of the registry, for aliases of values outside the selection */
	for (i = 0; i < reg->nkid; i++) {
		X *k = reg->kid[i];
		if (is(k, "enums"))
			for (j = 0; j < k->nkid; j++)
				if (is(k->kid[j], "enum"))
					set_put(&coreval, attr(k->kid[j], "name"), k->kid[j]);
	}
	for (i = 0; i < reg->nkid + exl->nkid; i++) {
		X *f = i < reg->nkid ? reg->kid[i] : exl->kid[i - reg->nkid];
		size_t r, q;
		if (!is(f, "feature") && !is(f, "extension"))
			continue;
		for (r = 0; r < f->nkid; r++)
			for (q = 0; is(f->kid[r], "require") && q < f->kid[r]->nkid; q++) {
				X *e = f->kid[r]->kid[q];
				if (is(e, "enum") && attr(e, "extends") && !attr(e, "alias") &&
				    !set_has(&allext, attr(e, "name"))) {
					Ext *t = xmalloc(sizeof *t);
					t->type = attr(e, "extends");
					t->e = e;
					t->extnumber = attr(e, "extnumber") ? attr(e, "extnumber") : attr(f, "number");
					set_put(&allext, attr(e, "name"), t);
				}
			}
	}

	/* the chosen features and extensions, then what they require */
	for (i = 0; i < reg->nkid; i++)
		if (is(reg->kid[i], "feature") && for_vulkan(reg->kid[i]) && version_ok(attr(reg->kid[i], "name")))
			set_put(&chosen, attr(reg->kid[i], "name"), reg->kid[i]);
	for (j = 0; EXTENSIONS[j]; j++) {
		X *e = NULL;
		for (i = 0; i < exl->nkid; i++)
			if (is(exl->kid[i], "extension") && !strcmp(attr(exl->kid[i], "name"), EXTENSIONS[j]))
				e = exl->kid[i];
		if (!e || !for_vulkan(e))
			die("extension %s is not in the registry for vulkan", EXTENSIONS[j]);
		set_put(&chosen, EXTENSIONS[j], e);
	}
	for (i = 0; i < reg->nkid; i++) {
		X *ft = reg->kid[i];
		if (!is(ft, "feature") || !set_has(&chosen, attr(ft, "name")))
			continue;
		for (j = 0; j < ft->nkid; j++)
			if (is(ft->kid[j], "require"))
				select_require(ft->kid[j], attr(ft, "name"), NULL);
	}
	for (i = 0; i < exl->nkid; i++) {
		X *e = exl->kid[i];
		if (!is(e, "extension") || !set_has(&chosen, attr(e, "name")))
			continue;
		for (j = 0; j < e->nkid; j++)
			if (is(e->kid[j], "require"))
				select_require(e->kid[j], attr(e, "name"), attr(e, "number"));
	}

	write_enums(reg);
	write_types(tys);
	write_structs(tys);
	write_cmds(cmds);
	write_dynstate(ds);
	write_formats(fs);
	return 0;
}
