/* SPDX-License-Identifier: GPL-3.0-or-later */
/* gcngen --family gfx10 --sem: RDNA's ALU semantics from AMD's RDNA 1 and RDNA 2 guides.
     gcngen --text ISA.TXT --sha256 HEX --family gfx10 --model rdna1|rdna2 --sem -o DIR
   ISA.TXT is `pdftotext -layout` of the guide k_guides names for MODEL: AMD's '"RDNA 1.0" Instruction Set
   Architecture Reference Guide', 25 September 2020 [RDNA1ISA], or '"RDNA 2" Instruction Set Architecture Reference
   Guide', 30 November 2020 [RDNA2ISA]. The families and the opcode tables are not read from it: they come from
   AMD's machine-readable specification (xml10.c, gcngen --xml), which has no pseudo-code; the guide's chapter 12
   is the one source of that.
   It reads chapter 12's ALU sections (12.1-12.4 SOP2 SOPK SOP1 SOPC, 12.7-12.9 VOP2 VOP1 VOPC,
   12.12 VOP3A & VOP3B): each opcode's pseudo-code ("D.u32 = S0.u32 + S1.u32.") through sem.c into
   DIR/sem-MODEL.lisp, (defrdnasem v_add_nc_u32 32 (rdna-d ...)) for src/isa/rdna/sem.lisp, and what it could not
   read, with why, into DIR/unread-MODEL.lisp. An opcode's row is 'NUMBER NAME description' (a long name wraps
   to the next line under itself); its pseudo-code is the lines that start with a statement (D. D[ SCC VCC EXEC
   if ...) and those indented under them, its prose the rest; comments (//) are dropped. */
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "gfx10.h"
#include "sem.h"

/* the guides: an opcode table's name, the guide's title and key for the generated file's header */
typedef struct { const char *model, *title, *key; } Guide;
static const Guide k_guides[] = {
    {"rdna1", "\"RDNA 1.0\" Instruction Set Architecture Reference Guide, 25 September 2020", "RDNA1ISA"},
    {"rdna2", "\"RDNA 2\" Instruction Set Architecture Reference Guide, 30 November 2020", "RDNA2ISA"},
    {"gfx9", "\"Vega\" Instruction Set Architecture Reference Guide, 27 January 2020", "VEGAISA"},
    {NULL, NULL, NULL}};

static void lower(char* d, const char* s, size_t cap) {
    size_t i;
    for (i = 0; s[i] && i + 1 < cap; ++i) d[i] = (char)tolower((unsigned char)s[i]);
    d[i] = 0;
}

static int is_name(const char* t) {
    if (!isupper((unsigned char)t[0]) || !strchr(t, '_')) return 0;
    for (; *t; ++t)
        if (!isupper((unsigned char)*t) && !isdigit((unsigned char)*t) && *t != '_') return 0;
    return 1;
}

/* ---- --sem: chapter 12's pseudo-code ---------------------------------------------------------------------- */

/* chapter 12's ALU sections and the family name of each (gen/sem-MODEL.lisp's comments) */
static const char* const k_sem_sections[][2] = {{"12.1. SOP2", "sop2"}, {"12.2. SOPK", "sopk"},
                                                {"12.3. SOP1", "sop1"}, {"12.4. SOPC", "sopc"},
                                                {"12.7. VOP2", "vop2"}, {"12.8. VOP1", "vop1"},
                                                {"12.9. VOPC", "vopc"}, {"12.12. VOP3A", "vop3"}, {NULL, NULL}};

static int code_start(const char* t) {
    static const char* const k[] = {"D.", "D[", "D =", "SCC", "VCC", "EXEC", "if ", "if(", "else", "elsif", "endif",
                                    "for ", "endfor", "tmp", "break", NULL};
    int i;
    for (i = 0; k[i]; ++i)
        if (!strncmp(t, k[i], strlen(k[i]))) return 1;
    return 0;
}

typedef struct {
    char name[48], fmt[8];
    char code[2048];
    int desc_col, in_code, code_ended;
} SemOp;

static char sem_unread[1 << 17];
static int nsem, nunread;
static char sem_seen[2048][48];
static int nseen;

static void sem_flush(SemOp* op, FILE* out) {
    int k;
    if (!op->name[0]) return;
    if (strlen(sem_unread) + 512 > sizeof sem_unread) {
        fprintf(stderr, "gcngen: the unread list is past its %zu bytes at %s\n", sizeof sem_unread, op->name);
        exit(1);
    }
    for (k = 0; k < nseen; ++k)
        if (!strcmp(sem_seen[k], op->name)) return; /* a VOP3 row of an opcode read before */
    if (nseen == (int)(sizeof sem_seen / sizeof *sem_seen)) {
        fprintf(stderr, "gcngen: more than %d opcodes in chapter 12 at %s\n", nseen, op->name);
        exit(1);
    }
    snprintf(sem_seen[nseen++], sizeof sem_seen[0], "%s", op->name);
    if (!op->code[0]) {
        snprintf(sem_unread + strlen(sem_unread), sizeof sem_unread - strlen(sem_unread),
                 "    (:sem %s \"%s: no pseudo-code, prose only\")\n", op->name, op->fmt);
        ++nunread;
    } else if (sem_read(out, op->name, op->fmt, op->code))
        ++nsem;
    else {
        char w[300];
        size_t l = 0;
        const char* p;
        for (p = sem_why(); *p && l + 2 < sizeof w; ++p) {
            if (*p == '"' || *p == '\\') w[l++] = '\\';
            w[l++] = *p;
        }
        w[l] = 0;
        snprintf(sem_unread + strlen(sem_unread), sizeof sem_unread - strlen(sem_unread),
                 "    (:sem %s \"%s: %s\")\n", op->name, op->fmt, w);
        ++nunread;
    }
    op->name[0] = 0;
}

static void sem_code_add(SemOp* op, const char* t) {
    char buf[512];
    char* c;
    snprintf(buf, sizeof buf, "%s", t);
    if ((c = strstr(buf, "//"))) *c = 0;
    c = buf + strlen(buf);
    while (c > buf && c[-1] == ' ') *--c = 0;
    if (!buf[0]) return;
    if (op->code[0] && strlen(op->code) + 1 < sizeof op->code) strcat(op->code, " ");
    if (strlen(op->code) + strlen(buf) < sizeof op->code) strcat(op->code, buf);
}

static int gfx10_sem(const char* text, const char* sha, const char* dir, const char* model, const char* title,
                     const char* key) {
    static char line[4096];
    char path[1024];
    const char* fmt = NULL;
    int in12 = 0, name_col = 0, k, is_gfx9 = !strcmp(model, "gfx9");
    SemOp op;
    FILE *in, *out, *un;
    memset(&op, 0, sizeof op);
    in = fopen(text, "r");
    if (!in) return perror(text), 1;
    snprintf(path, sizeof path, "%s/sem-%s.lisp", dir, model);
    out = fopen(path, "w");
    if (!out) return perror(path), 1;
    sem_family("rdna");
    fprintf(out, ";;;; sem-%s.lisp - RDNA (:%s) opcodes' semantics, read from the guide's pseudo-code\n", model, model);
    fprintf(out, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n");
    fprintf(out, ";;;; GENERATED by tools/gcngen (gfx10.c, sem.c) from AMD's %s\n", title);
    fprintf(out, ";;;; [%s], chapter 12's ALU sections (12.1-12.4, 12.7-12.9, 12.12); the PDF's SHA-256 is\n", key);
    fprintf(out, ";;;; %s.\n", sha);
    fprintf(out, ";;;; One lane's semantics in the core vocabulary and the RDNA forms of src/isa/rdna/sem.lisp.\n");
    fprintf(out, ";;;; What is not read is in unread-%s.lisp (:sem NAME why). Do not edit: build with\n", model);
    fprintf(out, ";;;; -DXSPE_REGEN=ON and run the target rdna-regen.\n\n(in-package :isa.rdna)\n\n");
    while (fgets(line, sizeof line, in)) {
        const char* t = line;
        int col;
        line[strcspn(line, "\n")] = 0;
        if (!strncmp(line, "Chapter 12.", 11)) in12 = 1;
        if (!strncmp(line, "Chapter 13.", 11)) break;
        if (!in12) continue;
        /* a section's title (a page's footer repeats it with "N of M") */
        if (!strncmp(line, "12.", 3) && !strstr(line, " of ")) {
            sem_flush(&op, out);
            fmt = NULL;
            for (k = 0; k_sem_sections[k][0]; ++k)
                if (!strncmp(line, k_sem_sections[k][0], strlen(k_sem_sections[k][0]))) fmt = k_sem_sections[k][1];
            continue;
        }
        if (!fmt) continue;
        if (strstr(line, " of 283") || (is_gfx9 && strstr(line, " of 288")) ||
            strstr(line, "Instruction Set Architecture") || strstr(line, "Opcode "))
            continue;
        while (*t == ' ') ++t;
        col = (int)(t - line);
        if (!*t) continue;
        /* an opcode's row: NUMBER NAME [description] */
        if (col == 0 && isdigit((unsigned char)*t)) {
            int num, used = 0;
            char name[48];
            if (sscanf(t, "%d %47s%n", &num, name, &used) == 2 && is_name(name)) {
                const char* d;
                sem_flush(&op, out);
                lower(op.name, name, sizeof op.name);
                snprintf(op.fmt, sizeof op.fmt, "%s", fmt);
                op.code[0] = 0;
                op.in_code = op.code_ended = 0;
                name_col = (int)(strstr(t, name) - line);
                d = t + used;
                while (*d == ' ') ++d;
                op.desc_col = (int)(d - line);
                if (*d && code_start(d)) op.in_code = 1, sem_code_add(&op, d);
                continue;
            }
        }
        if (!op.name[0]) continue;
        /* a long name's end, under it: 'V_FMAC_LEGACY_F3' then '2' */
        if (col == name_col && col < op.desc_col) {
            char rest[48];
            int used = 0;
            if (sscanf(t, "%47[A-Z0-9_]%n", rest, &used) == 1) {
                char lrest[48];
                lower(lrest, rest, sizeof lrest);
                if (strlen(op.name) + strlen(lrest) < sizeof op.name) strcat(op.name, lrest);
                t += used;
                while (*t == ' ') ++t;
                col = (int)(t - line);
                if (!*t) continue;
            }
        }
        if (op.code_ended) continue;
        if (is_gfx9 && !strncmp(t, "for S_", 6)) {
            if (op.in_code) op.code_ended = 1;
            continue;
        }
        if (code_start(t)) op.in_code = 1, sem_code_add(&op, t);
        else if (op.in_code && col > op.desc_col) sem_code_add(&op, t);
        else if (is_gfx9 && op.in_code) {
            /* Vega wraps long ternary expressions (e.g. V_ADDC_CO_U32) slightly left of desc_col */
            int depth = 0;
            const char* p;
            for (p = op.code; *p; ++p)
                if (*p == '(') ++depth;
                else if (*p == ')') --depth;
            if (depth > 0) sem_code_add(&op, t);
            else op.code_ended = 1;
        }
        else if (op.in_code) op.code_ended = 1; /* prose after the pseudo-code: examples, notes */
    }
    sem_flush(&op, out);
    fclose(in);
    fprintf(out, "\n;;; %d opcodes' semantics read, %d not (unread-%s.lisp)\n", nsem, nunread, model);
    fclose(out);
    snprintf(path, sizeof path, "%s/unread-%s.lisp", dir, model);
    un = fopen(path, "w");
    if (!un) return perror(path), 1;
    fprintf(un, ";;;; unread-%s.lisp - what gcngen did not read of the RDNA (:%s) pseudo-code, with why\n", model, model);
    fprintf(un, ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n");
    fprintf(un, ";;;; GENERATED by tools/gcngen (gfx10.c, sem.c) with sem-%s.lisp; do not edit.\n\n", model);
    fprintf(un, "(in-package :isa.rdna)\n\n(defparameter *rdna-unread-%s*\n  '(\n%s    ))\n", model, sem_unread);
    fclose(un);
    fprintf(stderr, "gcngen: %s: semantics of %d opcodes, %d unread\n", model, nsem, nunread);
    return 0;
}

int gfx10_main(const char* text, const char* sha, const char* dir, const char* model) {
    const Guide* g = NULL;
    int k;
    for (k = 0; k_guides[k].model; ++k)
        if (!strcmp(k_guides[k].model, model)) g = &k_guides[k];
    if (!g) return fprintf(stderr, "gcngen: no RDNA guide for --model %s\n", model), 2;
    return gfx10_sem(text, sha, dir, model, g->title, g->key);
}
