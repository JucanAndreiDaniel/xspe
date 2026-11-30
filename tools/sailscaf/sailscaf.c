/* SPDX-License-Identifier: GPL-3.0-or-later */
/* sailscaf.c - scaffolds of an ISA description from ScarletNX's Sail (docs/a64-from-sail.md).

   sailscaf --isa sm53 --decode sm53.decode --roots sm53.roots --enc ENC.lisp --stubs STUBS.lisp SAIL...

   The Sail of ScarletNX's GPU translator says, for each instruction, which bits of the word it reads (Field(lo, n),
   Dst(), RegA(), RegB(), Right(kind)) and what it does with them. The decode file gives each form's fixed opcode bits.
   sailscaf joins the two into:
     ENC   one (def<isa>enc name "encoding" :sail "execute_FN" :form k) per form: definsn's encoding string, with the
           fields the Sail reads under that form named, and the bits nothing reads as '.'. Generated, committed.
     STUBS one (def<isa> name ...) per form with the Sail as comments and (todo) as the body. A person copies a stub
           into the ISA's semantics, writes the body in the core vocabulary, and deletes (todo). Not loaded.
   It does not translate the semantics: the bodies are written by hand (src/isa/ppc is the style).

   Form() is a constant for each form (its place on the roots' op line), so an if on it keeps one branch, and a
   function the Sail defines is walked with its constant arguments bound. A field that overlaps one already named
   (or the opcode's fixed bits) stays unnamed, and the stub lists it as (bit-field insn lo n). */
#include "sailgen.h"
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define WORD 64
#define OPBITS 16 /* the decode file gives bits 63..48 */

typedef struct {
    int lo, n;
    char name[24];
} Field;

/* what the walk of one form found */
static struct {
    Field fields[64];
    int count;
    Field dropped[32]; /* overlaps: read with (bit-field insn lo n) */
    int dropped_count;
    unsigned prims[64]; /* the vals (no body) the form calls: the translator's primitives */
    int prim_count;
} g_walk;

/* constant bindings of the walk: names to values */
static struct {
    unsigned name;
    long long value;
    int known;
} g_env[256];
static int g_env_count;
static long long g_form;

static void add_field(int lo, int n, const char* name) {
    for (int i = 0; i < g_walk.count; ++i)
        if (g_walk.fields[i].lo == lo && g_walk.fields[i].n == n) return;
    if (g_walk.count >= 64) return;
    Field* f = &g_walk.fields[g_walk.count++];
    f->lo = lo;
    f->n = n;
    if (name)
        snprintf(f->name, sizeof f->name, "%s", name);
    else if (n == 1)
        snprintf(f->name, sizeof f->name, "b%d", lo);
    else
        snprintf(f->name, sizeof f->name, "f%dw%d", lo, n);
}

static void add_prim(unsigned name) {
    for (int i = 0; i < g_walk.prim_count; ++i)
        if (!strcmp(sg_str(g_walk.prims[i]), sg_str(name))) return;
    if (g_walk.prim_count < 64) g_walk.prims[g_walk.prim_count++] = name;
}

#define NODE(i) (g_parse.nodes[i])

static int is_call(unsigned n, const char* name) { return NODE(n).kind == N_CALL && !strcmp(sg_str(NODE(n).name), name); }

/* the constant value of an expression, if the walk knows it */
static int ceval(unsigned n, long long* v) {
    long long a, b;
    if (!n) return 0;
    switch (NODE(n).kind) {
    case N_NUM:
    case N_BITS:
    case N_BOOL:
        *v = (long long)NODE(n).value;
        return 1;
    case N_ID:
        for (int i = g_env_count - 1; i >= 0; --i)
            if (g_env[i].name && !strcmp(sg_str(g_env[i].name), sg_str(NODE(n).name))) {
                *v = g_env[i].value;
                return g_env[i].known;
            }
        return 0;
    case N_TYPED:
        return ceval(NODE(n).a, v);
    case N_NOT:
        if (!ceval(NODE(n).a, &a)) return 0;
        *v = !a;
        return 1;
    case N_IF:
        if (!ceval(NODE(n).a, &a)) return 0;
        return ceval(a ? NODE(n).b : NODE(n).c, v);
    case N_CALL:
        if (is_call(n, "Form")) {
            *v = g_form;
            return 1;
        }
        return 0;
    case N_BINOP: {
        const char* op = sg_str(NODE(n).name);
        int ka = ceval(NODE(n).a, &a), kb = ceval(NODE(n).b, &b);
        /* & and | fold with one side known where it decides */
        if (!strcmp(op, "&") && ((ka && !a) || (kb && !b))) return *v = 0, 1;
        if (!strcmp(op, "|") && ((ka && a) || (kb && b))) return *v = 1, 1;
        if (!ka || !kb) return 0;
        if (!strcmp(op, "==")) *v = a == b;
        else if (!strcmp(op, "!=")) *v = a != b;
        else if (!strcmp(op, "<")) *v = a < b;
        else if (!strcmp(op, "<=")) *v = a <= b;
        else if (!strcmp(op, ">")) *v = a > b;
        else if (!strcmp(op, ">=")) *v = a >= b;
        else if (!strcmp(op, "&")) *v = a && b;
        else if (!strcmp(op, "|")) *v = a || b;
        else if (!strcmp(op, "+")) *v = a + b;
        else if (!strcmp(op, "-")) *v = a - b;
        else return 0;
        return 1;
    }
    default:
        return 0;
    }
}

static void walk(unsigned n, int depth);

static void walk_list(unsigned n, int depth) {
    for (; n; n = NODE(n).next) walk(n, depth);
}

/* the name a parameter pattern binds */
static unsigned pattern_name(unsigned p) {
    if (NODE(p).kind == N_TYPED) p = NODE(p).a;
    return NODE(p).kind == N_ID ? NODE(p).name : 0;
}

static void bind(unsigned name, unsigned value_node) {
    long long v = 0;
    if (!name || g_env_count >= 256) return;
    g_env[g_env_count].name = name;
    g_env[g_env_count].known = ceval(value_node, &v);
    g_env[g_env_count].value = v;
    ++g_env_count;
}

static void walk_call(unsigned n, int depth) {
    const char* name = sg_str(NODE(n).name);
    long long lo, w;
    if (!strcmp(name, "Field")) {
        unsigned a = NODE(n).a, b = a ? NODE(a).next : 0;
        if (ceval(a, &lo) && ceval(b, &w)) add_field((int)lo, (int)w, NULL);
        else fprintf(stderr, "sailscaf: %s:%u: a Field whose place is not constant for form %lld\n",
                     sg_str(NODE(n).file), NODE(n).line, g_form);
        walk_list(NODE(n).a, depth);
        return;
    }
    /* the operand fields sm53.sail names (decode.c: d at 0, a at 8, b at 20) */
    if (!strcmp(name, "Form")) return;
    if (!strcmp(name, "Dst")) return add_field(0, 8, "rd");
    if (!strcmp(name, "RegA")) return add_field(8, 8, "ra");
    if (!strcmp(name, "RegB")) return add_field(20, 8, "rb");
    if (!strcmp(name, "Right") || !strcmp(name, "CbufWord")) {
        /* the second operand by its kind (emit_int.c shader_integer_right, emit_memory.c cbuf_entry): 0 register b,
           1 the constant buffer word c[34..38][20..33 * 4], 2 a 19-bit immediate with its sign at 56 */
        long long kind = 1;
        if (!strcmp(name, "Right") && !ceval(NODE(n).a, &kind)) kind = -1;
        if (kind == 0 || kind == -1) add_field(20, 8, "rb");
        if (kind == 1 || kind == -1) add_field(20, 14, "cbo"), add_field(34, 5, "cbb");
        if (kind == 2 || kind == -1) add_field(20, 19, "imm19"), add_field(56, 1, "ineg");
        return;
    }
    walk_list(NODE(n).a, depth);
    unsigned d = sg_find(name, D_FUNCTION);
    if (!d || !g_parse.defs[d].body) {
        add_prim(NODE(n).name);
        return;
    }
    if (depth > 32) return;
    int saved = g_env_count;
    unsigned p = g_parse.defs[d].params, a = NODE(n).a;
    /* bind each parameter to its argument's value, if known: the values are computed before any binding */
    unsigned names[16], args[16];
    int k = 0;
    for (; p && a && k < 16; p = NODE(p).next, a = NODE(a).next, ++k) names[k] = pattern_name(p), args[k] = a;
    long long vals[16];
    int known[16];
    for (int i = 0; i < k; ++i) known[i] = ceval(args[i], &vals[i]);
    for (int i = 0; i < k && g_env_count < 256; ++i) {
        g_env[g_env_count].name = names[i];
        g_env[g_env_count].known = known[i];
        g_env[g_env_count].value = vals[i];
        ++g_env_count;
    }
    walk(g_parse.defs[d].body, depth + 1);
    g_env_count = saved;
}

static void walk(unsigned n, int depth) {
    long long v;
    if (!n) return;
    switch (NODE(n).kind) {
    case N_CALL:
        walk_call(n, depth);
        return;
    case N_IF:
        walk(NODE(n).a, depth);
        if (ceval(NODE(n).a, &v)) walk(v ? NODE(n).b : NODE(n).c, depth);
        else walk(NODE(n).b, depth), walk(NODE(n).c, depth);
        return;
    case N_BLOCK: {
        int saved = g_env_count;
        walk_list(NODE(n).a, depth);
        g_env_count = saved;
        return;
    }
    case N_LET:
        walk(NODE(n).b, depth);
        if (NODE(n).c) { /* let ... in c */
            int saved = g_env_count;
            bind(pattern_name(NODE(n).a), NODE(n).b);
            walk(NODE(n).c, depth);
            g_env_count = saved;
        } else {
            bind(pattern_name(NODE(n).a), NODE(n).b);
        }
        return;
    case N_VAR: /* a mutable local is never a constant here */
        walk(NODE(n).b, depth);
        if (g_env_count < 256) g_env[g_env_count].name = NODE(n).name, g_env[g_env_count++].known = 0;
        return;
    case N_MATCH: {
        walk(NODE(n).a, depth);
        for (unsigned c = NODE(n).b; c; c = NODE(c).next) walk(NODE(c).c, depth), walk(NODE(c).b, depth);
        return;
    }
    case N_ID:
    case N_NUM:
    case N_BITS:
    case N_BOOL:
    case N_TYPE:
        return;
    default:
        walk(NODE(n).a, depth);
        walk(NODE(n).b, depth);
        walk(NODE(n).c, depth);
        walk(NODE(n).d, depth);
        return;
    }
}

/* ---- the decode file: NAME then 16 opcode bits (0, 1, -) ---- */

typedef struct {
    char name[32];
    char bits[OPBITS + 1];
} Opcode;
static Opcode g_ops[512];
static int g_op_count;

static void read_decode(const char* path) {
    size_t size;
    char* text = sg_read(path, &size);
    for (char* line = strtok(text, "\n"); line; line = strtok(NULL, "\n")) {
        while (*line == ' ') ++line;
        if (!isalpha((unsigned char)*line)) continue;
        Opcode* o = &g_ops[g_op_count];
        int i = 0, k = 0;
        while (line[i] && line[i] != ' ' && k < 31) o->name[k++] = line[i++];
        o->name[k] = 0;
        k = 0;
        for (; line[i] && line[i] != '#' && k < OPBITS; ++i)
            if (line[i] == '0' || line[i] == '1' || line[i] == '-') o->bits[k++] = line[i];
        o->bits[k] = 0;
        if (k == OPBITS && g_op_count < 511) ++g_op_count;
    }
}

static const Opcode* find_op(const char* name) {
    for (int i = 0; i < g_op_count; ++i)
        if (!strcmp(g_ops[i].name, name)) return &g_ops[i];
    return NULL;
}

/* ---- output ---- */

static void lisp_name(char* out, size_t size, const char* name) {
    size_t i = 0;
    for (; name[i] && i + 1 < size; ++i) out[i] = name[i] == '_' ? '-' : (char)tolower((unsigned char)name[i]);
    out[i] = 0;
}

/* the encoding string, MSB first: the opcode's fixed bits, then the named fields; the rest '.' */
static void encoding(char* out, const Opcode* op) {
    char owner[WORD]; /* field index + 1 that owns a bit, 0 none, -1 the opcode */
    memset(owner, 0, sizeof owner);
    for (int i = 0; i < OPBITS; ++i)
        if (op->bits[i] != '-') owner[WORD - 1 - i] = -1;
    g_walk.dropped_count = 0;
    /* the guard predicate of every instruction (forms.c: bits 16-18, negated by 19) */
    Field all[66];
    int count = 0;
    all[count++] = (Field){16, 3, "pg"};
    all[count++] = (Field){19, 1, "pgn"};
    for (int i = 0; i < g_walk.count; ++i) all[count++] = g_walk.fields[i];
    int kept[66] = {0};
    for (int f = 0; f < count; ++f) {
        int free_bits = 1;
        for (int b = all[f].lo; b < all[f].lo + all[f].n; ++b)
            if (b >= WORD || owner[b]) free_bits = 0;
        if (!free_bits) {
            if (g_walk.dropped_count < 32) g_walk.dropped[g_walk.dropped_count++] = all[f];
            continue;
        }
        kept[f] = 1;
        for (int b = all[f].lo; b < all[f].lo + all[f].n; ++b) owner[b] = (char)(f + 1);
    }
    size_t at = 0;
    int last = 0;
    for (int b = WORD - 1; b >= 0;) {
        if (b < WORD - 1 && (owner[b] > 0 || last > 0)) out[at++] = ' ';
        if (owner[b] > 0) {
            Field* f = &all[owner[b] - 1];
            at += (size_t)sprintf(out + at, "%s:%d", f->name, f->n);
            last = 1;
            b = f->lo - 1;
        } else {
            out[at++] = owner[b] < 0 ? op->bits[WORD - 1 - b] : '.';
            last = 0;
            --b;
        }
    }
    out[at] = 0;
    (void)kept;
}

int main(int argc, char** argv) {
    const char *isa = NULL, *decode = NULL, *roots = NULL, *enc_path = NULL, *stubs_path = NULL;
    int i = 1;
    for (; i + 1 < argc && argv[i][0] == '-'; i += 2) {
        if (!strcmp(argv[i], "--isa")) isa = argv[i + 1];
        else if (!strcmp(argv[i], "--decode")) decode = argv[i + 1];
        else if (!strcmp(argv[i], "--roots")) roots = argv[i + 1];
        else if (!strcmp(argv[i], "--enc")) enc_path = argv[i + 1];
        else if (!strcmp(argv[i], "--stubs")) stubs_path = argv[i + 1];
        else break;
    }
    if (!isa || !decode || !roots || !enc_path || !stubs_path || i >= argc) {
        fputs("usage: sailscaf --isa NAME --decode FILE --roots FILE --enc OUT --stubs OUT SAIL...\n", stderr);
        return 2;
    }
    for (; i < argc; ++i) sg_parse_file(argv[i], 0);
    read_decode(decode);

    FILE* enc = fopen(enc_path, "w");
    FILE* stubs = fopen(stubs_path, "w");
    if (!enc || !stubs) return fprintf(stderr, "sailscaf: cannot write the output\n"), 1;
    fprintf(enc, ";;;; enc.lisp - %s encodings (generated by tools/sailscaf, do not edit).\n"
                 ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n"
                 ";;;; From ScarletNX's Sail and decode file (GPL-3.0-or-later): the opcode bits of each form, and the\n"
                 ";;;; fields its Sail reads under that form. Bits nothing reads are '.'.\n\n(in-package :isa.%s)\n\n",
            isa, isa);
    fprintf(stubs, ";;;; stubs.lisp - %s semantics to write (generated by tools/sailscaf; not loaded).\n"
                   ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n"
                   ";;;; Copy a stub into the ISA's semantics, write its body in the core vocabulary from the Sail\n"
                   ";;;; above it, and remove (todo).\n\n(in-package :isa.%s)\n",
            isa, isa);

    /* the roots: "op FN O_NAME..." lines, and "include FILE" beside the roots file */
    char dir[512];
    snprintf(dir, sizeof dir, "%s", roots);
    char* slash = strrchr(dir, '/');
    if (slash) slash[1] = 0;
    else dir[0] = 0;
    const char* stack[16];
    int depth = 0;
    stack[depth++] = roots;
    char* texts[16];
    int text_count = 0;
    char* pending[256];
    int pending_count = 0;
    /* expand the includes in order, depth first */
    while (depth) {
        const char* path = stack[--depth];
        size_t size;
        char* text = sg_read(path, &size);
        texts[text_count++] = text;
        char* lines[1024];
        int line_count = 0;
        for (char* line = strtok(text, "\n"); line && line_count < 1024; line = strtok(NULL, "\n")) lines[line_count++] = line;
        /* includes are pushed in reverse so the first is read first; ops keep their place before them */
        for (int l = 0; l < line_count; ++l) {
            if (!strncmp(lines[l], "op ", 3) && pending_count < 256) pending[pending_count++] = lines[l];
        }
        for (int l = line_count - 1; l >= 0; --l)
            if (!strncmp(lines[l], "include ", 8) && depth < 16) {
                char* full = sg_alloc(strlen(dir) + strlen(lines[l]) + 1);
                sprintf(full, "%s%s", dir, lines[l] + 8);
                stack[depth++] = full;
            }
        if (text_count >= 16) break;
    }

    int forms = 0;
    for (int p = 0; p < pending_count; ++p) {
        char line[1024];
        snprintf(line, sizeof line, "%s", pending[p]);
        char* save = NULL;
        strtok_r(line, " ", &save);
        char* fn = strtok_r(NULL, " ", &save);
        char exec[128];
        snprintf(exec, sizeof exec, "execute_%s", fn);
        unsigned d = sg_find(exec, D_FUNCTION);
        if (!d) {
            fprintf(stderr, "sailscaf: no %s\n", exec);
            continue;
        }
        const SgDef* def = &g_parse.defs[d];
        const SgFile* file = &g_parse.files[def->source];
        const char* base = strrchr(sg_str(def->file), '/');
        fprintf(stubs, "\n;;; ---- %s (%s:%u) ----\n", exec, base ? base + 1 : sg_str(def->file), def->line);
        /* the Sail, with the comment before it, as a comment; a column-0 comment after the function's first line
           starts the next definition's text */
        size_t end = def->text_end;
        const char* fn_at = strstr(file->text + def->text_start, "function");
        if (fn_at) {
            for (size_t c = (size_t)(fn_at - file->text); c + 2 < end; ++c)
                if (file->text[c] == '\n' && file->text[c + 1] == '/' && file->text[c + 2] == '*') {
                    end = c;
                    break;
                }
        }
        while (end > def->text_start && (file->text[end - 1] == '\n' || file->text[end - 1] == ' ')) --end;
        fputs(";; ", stubs);
        for (size_t c = def->text_start; c < end; ++c) {
            fputc(file->text[c], stubs);
            if (file->text[c] == '\n') fputs(";; ", stubs);
        }
        fputc('\n', stubs);
        long long k = 0;
        for (char* o = strtok_r(NULL, " ", &save); o; o = strtok_r(NULL, " ", &save), ++k) {
            const char* opname = !strncmp(o, "O_", 2) ? o + 2 : o;
            const Opcode* op = find_op(opname);
            if (!op) {
                fprintf(stderr, "sailscaf: %s is not in the decode file\n", opname);
                continue;
            }
            memset(&g_walk, 0, sizeof g_walk);
            g_env_count = 0;
            g_form = k;
            walk(def->body, 0);
            char enc_text[512], name[40];
            encoding(enc_text, op);
            lisp_name(name, sizeof name, opname);
            fprintf(enc, "(def%senc %s \"%s\" :sail \"%s\" :form %lld)\n", isa, name, enc_text, exec, k);
            fprintf(stubs, "(def%s %s (:doc \"%s\")\n", isa, name, opname);
            for (int x = 0; x < g_walk.dropped_count; ++x)
                fprintf(stubs, "  ;; unnamed: (bit-field insn %d %d), the Sail's %s\n", g_walk.dropped[x].lo,
                        g_walk.dropped[x].n, g_walk.dropped[x].name);
            if (g_walk.prim_count) {
                fputs("  ;; the translator's primitives it calls:", stubs);
                for (int x = 0; x < g_walk.prim_count; ++x) fprintf(stubs, " %s", sg_str(g_walk.prims[x]));
                fputc('\n', stubs);
            }
            fputs("  (todo))\n", stubs);
            ++forms;
        }
    }
    fclose(enc);
    fclose(stubs);
    for (int t = 0; t < text_count; ++t) free(texts[t]);
    fprintf(stderr, "sailscaf: %d forms\n", forms);
    return 0;
}
