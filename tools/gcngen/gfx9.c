/* SPDX-License-Identifier: GPL-3.0-or-later */
/* gfx9.c: gcngen --family gfx9, GFX9 (Vega / GCN 5) microcode formats and opcode tables from AMD's guide.
     gcngen --text ISA.TXT --sha256 HEX --family gfx9 --model gfx9 -o DIR
   ISA.TXT is `pdftotext -layout` of AMD's '"Vega" Instruction Set Architecture Reference Guide', 27 January 2020
   (document 70656, [VEGAISA]; cpmfile amd-vega-isa). Chapter 13 ("Microcode Formats") gives the 24 families
   (with FLAT's SEG fixed to 00/01/10 for FLAT, SCRATCH and GLOBAL) and their opcode tables (VINTRP's three
   opcodes are inline in Table 82's OP field description). Chapter 12.7.1, 12.8.1, 12.9.1 and 12.11.1 give the
   VOP3 offsets of VOP2 (+0x100), VOP1 (+0x140), VOPC (+0x000) and VINTRP (+0x270).
   Writes DIR/fmt-MODEL.lisp and DIR/MODEL.lisp in the same defrdnafmt / defrdnavop3 / defrdnaenc form as
   xml10.c; EXP (no opcode field) is left to formats.lisp. Erratum V-1 (src/isa/rdna/README.md): Table 76 prints
   VOP3P's ENCODING as [31:24] = 11010011, leaving bit 23 blank; hardware and LLVM require bit 23 = 1
   ([31:23] = 110100111). */
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "gfx10.h"

#define G9_MAX_FMTS 32
#define G9_MAX_FIELDS 32
#define G9_MAX_OPS 2048

typedef struct { char name[24]; int lo, w; } G9Field;
typedef struct {
    char name[16], section[16];
    int width, ext;
    int enc_lo, enc_w, enc_val;
    int seg_val; /* -1 except for flat (0), scratch (1), global (2) */
    G9Field f[G9_MAX_FIELDS];
    int nf;
} G9Fmt;
typedef struct { char fmt[16], name[48]; int op; } G9Op;

static G9Fmt g9_fmts[G9_MAX_FMTS];
static int g9_nfmts;
static G9Op g9_ops[G9_MAX_OPS];
static int g9_nops;

static void g9_die(const char* what, const char* val) {
    fprintf(stderr, "gcngen --family gfx9: %s: %s\n", what, val);
    exit(1);
}

static void g9_lower_dash(char* dst, const char* src, size_t cap) {
    size_t i;
    for (i = 0; src[i] && i + 1 < cap; ++i)
        dst[i] = src[i] == '_' ? '-' : (char)tolower((unsigned char)src[i]);
    dst[i] = 0;
}

static void g9_lower(char* dst, const char* src, size_t cap) {
    size_t i;
    for (i = 0; src[i] && i + 1 < cap; ++i)
        dst[i] = (char)tolower((unsigned char)src[i]);
    dst[i] = 0;
}

static G9Fmt* g9_find_fmt(const char* name) {
    int i;
    for (i = 0; i < g9_nfmts; ++i)
        if (!strcmp(g9_fmts[i].name, name)) return &g9_fmts[i];
    return NULL;
}

static G9Fmt* g9_add_fmt(const char* name, const char* section) {
    G9Fmt* f;
    if ((f = g9_find_fmt(name))) return f;
    if (g9_nfmts == G9_MAX_FMTS) g9_die("too many formats", name);
    f = &g9_fmts[g9_nfmts++];
    memset(f, 0, sizeof *f);
    snprintf(f->name, sizeof f->name, "%s", name);
    snprintf(f->section, sizeof f->section, "%s", section);
    f->width = 32;
    f->seg_val = -1;
    f->ext = (!strcmp(name, "sdwa") || !strcmp(name, "sdwab") || !strcmp(name, "dpp"));
    return f;
}

static void g9_add_field(G9Fmt* f, const char* name, int lo, int hi) {
    G9Field* fl;
    if (f->nf == G9_MAX_FIELDS) g9_die("too many fields", f->name);
    fl = &f->f[f->nf++];
    snprintf(fl->name, sizeof fl->name, "%s", name);
    fl->lo = lo;
    fl->w = hi - lo + 1;
    if (hi >= 32) f->width = 64;
}

static void g9_add_op(const char* fmt, int op, const char* name) {
    int i;
    for (i = 0; i < g9_nops; ++i) {
        if (!strcmp(g9_ops[i].fmt, fmt) && g9_ops[i].op == op) {
            if (!strcmp(g9_ops[i].name, name)) return;
            g9_die("duplicate opcode number", name);
        }
    }
    if (g9_nops == G9_MAX_OPS) g9_die("too many opcodes", name);
    snprintf(g9_ops[g9_nops].fmt, sizeof g9_ops[0].fmt, "%s", fmt);
    snprintf(g9_ops[g9_nops].name, sizeof g9_ops[0].name, "%s", name);
    g9_ops[g9_nops].op = op;
    ++g9_nops;
}

static int g9_parse_bits(const char* s, int* out_val) {
    int v = 0, bits = 0;
    for (; *s && *s != '.' && *s != '\n'; ++s) {
        if (*s == '0' || *s == '1') v = v * 2 + (*s - '0'), ++bits;
        else if (*s != '_' && *s != ' ') break;
    }
    *out_val = v;
    return bits;
}

static int g9_is_upper_op(const char* s) {
    if (!isupper((unsigned char)s[0]) || !strchr(s, '_')) return 0;
    for (; *s; ++s)
        if (!isupper((unsigned char)*s) && !isdigit((unsigned char)*s) && *s != '_') return 0;
    return 1;
}

static void g9_check_and_format(const G9Fmt* f, int base_lo, int bits, char* out, size_t cap) {
    const char* owner[64] = {0};
    int fixed[64];
    int i, b, last = 0;
    size_t n = 0;
    for (b = 0; b < 64; ++b) fixed[b] = -1;
    for (i = 0; i < f->nf; ++i) {
        const G9Field* fl = &f->f[i];
        int is_enc = !strcmp(fl->name, "encoding");
        int is_seg = (f->seg_val >= 0 && !strcmp(fl->name, "seg"));
        for (b = fl->lo; b < fl->lo + fl->w; ++b) {
            if (b < 0 || b >= 64) g9_die("field bit out of range", f->name);
            if (owner[b]) {
                char msg[96];
                snprintf(msg, sizeof msg, "%s: %s overlaps %s at bit %d", f->name, fl->name, owner[b], b);
                g9_die("overlapping fields", msg);
            }
            owner[b] = fl->name;
            if (is_enc) fixed[b] = (f->enc_val >> (b - f->enc_lo)) & 1;
            else if (is_seg) fixed[b] = (f->seg_val >> (b - fl->lo)) & 1;
        }
    }
    out[0] = 0;
    for (b = base_lo + bits - 1; b >= base_lo;) {
        if (bits > 32 && b < base_lo + bits - 1 && (b - base_lo) % 32 == 31) {
            n += (size_t)snprintf(out + n, cap - n, " |");
            last = 1;
        }
        if (!owner[b] || fixed[b] >= 0) {
            char c = !owner[b] ? '.' : (fixed[b] ? '1' : '0');
            int kind = c == '.' ? 3 : 2;
            n += (size_t)snprintf(out + n, cap - n, "%s%c", last && last != kind ? " " : "", c);
            last = kind;
            --b;
        } else {
            const char* nm = owner[b];
            int w = 0;
            while (b - w >= base_lo && owner[b - w] == nm && fixed[b - w] < 0 &&
                   !(bits > 32 && (b - w - base_lo) % 32 == 31 && w))
                ++w;
            n += (size_t)snprintf(out + n, cap - n, "%s%s:%d", last ? " " : "", nm, w);
            last = 1;
            b -= w;
        }
    }
}

static int g9_count_ops(const char* fmt) {
    int i, n = 0;
    for (i = 0; i < g9_nops; ++i)
        if (!strcmp(g9_ops[i].fmt, fmt)) ++n;
    return n;
}

int gfx9_text(const char* text, const char* sha, const char* dir, const char* model) {
    static char line[4096];
    char path[1024], buf[512];
    FILE *in, *out;
    G9Fmt* cur = NULL;
    int in_ch13 = 0, in_fields = 0, in_ops = 0;
    int i, k, nout = 0;

    g9_nfmts = 0;
    g9_nops = 0;
    in = fopen(text, "r");
    if (!in) return perror(text), 1;
    while (fgets(line, sizeof line, in)) {
        char sec[16], name[64], opname[64], rest[512];
        int hi, lo, hi2, lo2, num, used = 0;
        line[strcspn(line, "\n")] = 0;
        if (!in_ch13) {
            if (!strncmp(line, "13.1. Scalar ALU", 16)) in_ch13 = 1;
            continue;
        }
        if (strstr(line, " of 288") || strstr(line, "Instruction Set Architecture")) continue;
        if (sscanf(line, "%15[0-9.] %63s", sec, name) == 2 && !strncmp(sec, "13.", 3)) {
            int dots = 0;
            const char* p;
            for (p = sec; *p; ++p)
                if (*p == '.') ++dots;
            if (dots == 3 && sec[strlen(sec) - 1] == '.') {
                char lfmt[16];
                sec[strlen(sec) - 1] = 0;
                g9_lower(lfmt, name, sizeof lfmt);
                cur = g9_add_fmt(lfmt, sec);
                in_fields = 0;
                in_ops = 0;
                continue;
            }
        }
        if (!cur) continue;
        if (strstr(line, "Table ") && strstr(line, "Fields")) {
            in_fields = 1;
            in_ops = 0;
            continue;
        }
        if (strstr(line, "Table ") && strstr(line, "Opcodes")) {
            in_fields = 0;
            in_ops = 1;
            continue;
        }
        if (in_fields) {
            const char* t = line;
            while (*t == ' ') ++t;
            if (!*t || !strncmp(t, "Field Name", 10)) continue;
            /* VINTRP's three opcodes live inside Table 82's OP description */
            if (!strcmp(cur->name, "vintrp") && sscanf(t, "%d: %63[^: ]", &num, opname) == 2 &&
                !strncmp(opname, "v_interp_", 9)) {
                g9_add_op("vintrp", num, opname);
                continue;
            }
            /* skip DPP_CTRL enumeration rows */
            if (!strncmp(t, "DPP_", 4) && strncmp(t, "DPP_CTRL ", 9)) continue;
            /* split field: OP [0],[24:18] (MIMG Table 89) */
            if (sscanf(t, "%63[A-Z0-9_] [%d],[%d:%d]%n", name, &hi, &hi2, &lo2, &used) == 4) {
                char lname[24];
                g9_lower_dash(lname, name, sizeof lname);
                g9_add_field(cur, lname, lo2, hi2);
                g9_add_field(cur, "op-hi", hi, hi);
                continue;
            }
            /* normal row: NAME [hi:lo], NAME [bit], or NAME hi:lo (MTBUF Table 85 omits brackets on DFMT/NFMT) */
            int matched = 0;
            rest[0] = 0;
            if (sscanf(t, "%63[A-Z0-9_] [%d:%d]%n", name, &hi, &lo, &used) == 3) matched = 1;
            else if (sscanf(t, "%63[A-Z0-9_] [%d]%n", name, &hi, &used) == 2) lo = hi, matched = 1;
            else if (sscanf(t, "%63[A-Z0-9_] %d:%d%n", name, &hi, &lo, &used) == 3) matched = 1;
            if (matched && strlen(name) >= 2 && hi <= 63 && lo <= hi && !isdigit((unsigned char)name[0])) {
                char lname[24];
                g9_lower_dash(lname, name, sizeof lname);
                g9_add_field(cur, lname, lo, hi);
                snprintf(rest, sizeof rest, "%s", t + used);
                if (!strcmp(lname, "encoding")) {
                    const char* m = strstr(rest, "Must be");
                    if (m) {
                        int val = 0, nb = g9_parse_bits(m + 8, &val);
                        if (nb != hi - lo + 1) g9_die("ENCODING width mismatch", cur->name);
                        cur->enc_lo = lo;
                        cur->enc_w = nb;
                        cur->enc_val = val;
                    }
                }
            }
        } else if (in_ops) {
            const char* t = line;
            while (*t == ' ') ++t;
            if (sscanf(t, "%d %63s%n", &num, opname, &used) == 2 && g9_is_upper_op(opname)) {
                const char* tail = t + used;
                while (*tail == ' ') ++tail;
                if (!*tail) {
                    char lop[48];
                    g9_lower(lop, opname, sizeof lop);
                    g9_add_op(cur->name, num, lop);
                }
            }
        }
    }
    fclose(in);

    /* Erratum V-1: VOP3P Table 76 omits bit 23 from ENCODING ([31:24] = 11010011), which must be 1 */
    {
        G9Fmt* v3p = g9_find_fmt("vop3p");
        if (!v3p) g9_die("missing format", "vop3p");
        for (i = 0; i < v3p->nf; ++i) {
            if (!strcmp(v3p->f[i].name, "encoding") && v3p->f[i].lo == 24 && v3p->f[i].w == 8) {
                v3p->f[i].lo = 23;
                v3p->f[i].w = 9;
                v3p->enc_lo = 23;
                v3p->enc_w = 9;
                v3p->enc_val = (v3p->enc_val << 1) | 1;
            }
        }
    }
    /* Copy FLAT's fields into SCRATCH (SEG=01) and GLOBAL (SEG=10), and fix FLAT's SEG=00 */
    {
        G9Fmt* flat = g9_find_fmt("flat");
        G9Fmt* scratch = g9_find_fmt("scratch");
        G9Fmt* global = g9_find_fmt("global");
        if (!flat || !scratch || !global) g9_die("missing flat/scratch/global format", "flat");
        flat->seg_val = 0;
        scratch->width = flat->width;
        scratch->enc_lo = flat->enc_lo;
        scratch->enc_w = flat->enc_w;
        scratch->enc_val = flat->enc_val;
        scratch->nf = flat->nf;
        memcpy(scratch->f, flat->f, sizeof flat->f);
        scratch->seg_val = 1;
        global->width = flat->width;
        global->enc_lo = flat->enc_lo;
        global->enc_w = flat->enc_w;
        global->enc_val = flat->enc_val;
        global->nf = flat->nf;
        memcpy(global->f, flat->f, sizeof flat->f);
        global->seg_val = 2;
    }

    snprintf(path, sizeof path, "%s/fmt-%s.lisp", dir, model);
    out = fopen(path, "w");
    if (!out) return perror(path), 1;
    fprintf(out, ";;;; fmt-%s.lisp - the GFX9 (:%s) encoding families and their VOP3 forms\n", model, model);
    fprintf(out, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n");
    fprintf(out, ";;;; GENERATED by tools/gcngen (gfx9.c) from AMD's \"Vega\" Instruction Set Architecture\n");
    fprintf(out, ";;;; Reference Guide, 27 January 2020 (document 70656) [VEGAISA], chapter 13; the PDF's SHA-256 is\n");
    fprintf(out, ";;;; %s.\n", sha);
    fprintf(out, ";;;; Erratum V-1: VOP3P bit 23 is fixed to 1 (src/isa/rdna/README.md).\n");
    fprintf(out, ";;;; Do not edit: build with -DXSPE_REGEN=ON and run the target rdna-regen.\n\n");
    fprintf(out, "(in-package :isa.rdna)\n\n");
    for (k = 0; k < g9_nfmts; ++k) {
        const G9Fmt* f = &g9_fmts[k];
        if (f->ext) {
            g9_check_and_format(f, 32, 32, buf, sizeof buf);
            fprintf(out, "(defrdnafmt %s 32\n  \"%s\"\n  :ext t :section \"%s\")\n", f->name, buf, f->section);
        } else {
            g9_check_and_format(f, 0, f->width, buf, sizeof buf);
            fprintf(out, "(defrdnafmt %s %d \"%s\" :section \"%s\")\n", f->name, f->width, buf, f->section);
        }
    }
    fprintf(out, "\n");
    fprintf(out, "(defrdnavop3 vopc #x000) ; %d instructions\n", g9_count_ops("vopc"));
    fprintf(out, "(defrdnavop3 vop2 #x100) ; %d instructions\n", g9_count_ops("vop2"));
    fprintf(out, "(defrdnavop3 vop1 #x140) ; %d instructions\n", g9_count_ops("vop1"));
    fprintf(out, "(defrdnavop3 vintrp #x270) ; %d instructions\n", g9_count_ops("vintrp"));
    fclose(out);

    snprintf(path, sizeof path, "%s/%s.lisp", dir, model);
    out = fopen(path, "w");
    if (!out) return perror(path), 1;
    fprintf(out, ";;;; %s.lisp - the GFX9 opcode table :%s, one line for each instruction\n", model, model);
    fprintf(out, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n");
    fprintf(out, ";;;; GENERATED by tools/gcngen (gfx9.c) from AMD's \"Vega\" Instruction Set Architecture\n");
    fprintf(out, ";;;; Reference Guide, 27 January 2020 (document 70656) [VEGAISA], chapter 13; the PDF's SHA-256 is\n");
    fprintf(out, ";;;; %s.\n", sha);
    fprintf(out, ";;;; Each instruction in its own family; its VOP3 form is fmt-%s.lisp's offset (DEFRDNAVOP3).\n", model);
    fprintf(out, ";;;; EXP, the one instruction with no opcode field, is formats.lisp's.\n");
    fprintf(out, ";;;; Do not edit: build with -DXSPE_REGEN=ON and run the target rdna-regen.\n\n");
    fprintf(out, "(in-package :isa.rdna)\n");
    for (k = 0; k < g9_nfmts; ++k) {
        const G9Fmt* f = &g9_fmts[k];
        int first = 1, op;
        if (f->ext || !strcmp(f->name, "exp")) continue;
        for (op = 0; op < 1024; ++op) {
            for (i = 0; i < g9_nops; ++i) {
                if (strcmp(g9_ops[i].fmt, f->name) || g9_ops[i].op != op) continue;
                if (first) fprintf(out, "\n"), first = 0;
                fprintf(out, "(defrdnaenc %s %s %d)\n", g9_ops[i].name, f->name, op);
                ++nout;
            }
        }
    }
    fprintf(out, "\n;;; %d instructions\n", nout);
    fclose(out);
    fprintf(stderr, "gcngen --family gfx9: %s: %d families, %d instructions\n", model, g9_nfmts, nout);
    return 0;
}
