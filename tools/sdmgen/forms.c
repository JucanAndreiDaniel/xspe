/* SPDX-License-Identifier: GPL-3.0-or-later */
/* The instruction forms of the opcode tables: one per row valid in 64-bit mode, with its encoding (prefixes, REX.W,
   VEX fields, opcode, ModRM, immediates) and its operands (class, width, how each is encoded, read or written).
   Ported in part from ScarletNX's tools/sailgen/isel.c (parse_opcode, operand_kind, forms_of), widened to the SSE and
   AVX forms and to the operands the description models. A row this can't read is a skip, with why, which main.c
   writes into the unread list (src/isa/x86/gen/unread.lisp) */
#include "sdmgen.h"
#include <stdlib.h>
#include <string.h>

static int starts(const char* s, const char* p) { return !strncmp(s, p, strlen(p)); }
static const char* ws(const char* s) {
    while (*s == ' ') ++s;
    return s;
}

static void skip(Forms* out, const Page* p, const PRow* r, const char* why) {
    if (out->nskips == out->skips_cap) {
        out->skips_cap = out->skips_cap ? out->skips_cap * 2 : 256;
        out->skips = (struct Skip*)realloc(out->skips, out->skips_cap * sizeof *out->skips);
        if (!out->skips) exit(1);
    }
    out->skips[out->nskips].page = p;
    out->skips[out->nskips].row = r;
    out->skips[out->nskips++].why = why;
}

static int hex2(const char* s, int* out) {
    int v = 0, k;
    for (k = 0; k < 2; ++k) {
        int c = s[k], d;
        if (c >= '0' && c <= '9') d = c - '0';
        else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
        else if (c >= 'a' && c <= 'f') d = c - 'a' + 10; /* PMOVSX's '66 0f 38 20' (S-10) */
        else return 0;
        v = v * 16 + d;
    }
    *out = v;
    return 1;
}

/* the opcode column: NULL, or why it isn't read */
static const char* parse_opcode(Form* f, const char* s0) {
    char buf[96];
    char* tok[24];
    int n = 0, i, bytes[8], nb = 0;
    size_t len = strlen(s0);
    if (len >= sizeof buf) return "an opcode column too long";
    memcpy(buf, s0, len + 1);
    for (i = 0; buf[i]; ++i)
        if (buf[i] == ',') buf[i] = ' '; /* PAVGB's '66 0F E0, /r' (S-9) */
    for (i = 0; buf[i]; ++i)
        if (buf[i] == '.' && buf[i + 1] == ' ') memmove(buf + i + 1, buf + i + 2, strlen(buf + i + 2) + 1);
    /* PMOVSX's '66 0f 38 20' (S-10): hex digits in capitals */
    for (i = 0; buf[i]; ++i)
        if (buf[i] >= 'a' && buf[i] <= 'f' && (i == 0 || buf[i - 1] == ' ' || (buf[i - 1] >= '0' && buf[i - 1] <= '9')) &&
            (buf[i + 1] == ' ' || !buf[i + 1] || (buf[i + 1] >= '0' && buf[i + 1] <= '9')) && (i == 0 || buf[i - 1] != '/'))
            buf[i] = (char)(buf[i] - 'a' + 'A');
    for (i = 0; buf[i]; ++i)
        if (buf[i] == ' ' && buf[i + 1] == ' ') memmove(buf + i, buf + i + 1, strlen(buf + i + 1) + 1), --i;
    /* the column as the description keeps it: pdftotext's spaces and commas mended */
    snprintf(f->opcode, sizeof f->opcode, "%s", buf);
    {
        char* p = buf;
        while (*p && n < 24) {
            while (*p == ' ') ++p;
            if (!*p) break;
            tok[n++] = p;
            while (*p && *p != ' ') ++p;
            if (*p) *p++ = 0;
        }
    }
    f->modrm = -1;
    f->extra = -1;
    for (i = 0; i < n; ++i) {
        char* t = tok[i];
        int b;
        if (!strcmp(t, "+") || !strcmp(t, "NP") || !strcmp(t, "NFx")) continue;
        if (!strcmp(t, "REX.W")) {
            f->rex_w = 1;
            continue;
        }
        if (!strcmp(t, "REX") || starts(t, "REX.R")) return "a REX row (the encoder adds REX where it is needed)";
        if (starts(t, "EVEX.")) return "EVEX (AVX-512) is not modelled";
        if (starts(t, "VEX.")) {
            char* q = t + 4;
            f->vex = 1;
            while (*q) {
                char* dot = strchr(q, '.');
                size_t l = dot ? (size_t)(dot - q) : strlen(q);
#define IS(x) (l == strlen(x) && !strncmp(q, x, l))
                if (IS("LZ") || IS("L0") || IS("128")) f->vex_l = 0;
                else if (IS("LIG")) f->vex_l = 0, f->vex_lig = 1;
                else if (IS("L1") || IS("256")) f->vex_l = 1;
                else if (IS("66")) f->vex_pp = 1;
                else if (IS("F3")) f->vex_pp = 2;
                else if (IS("F2")) f->vex_pp = 3;
                else if (IS("0F")) f->vex_map = 1;
                else if (IS("0F38")) f->vex_map = 2;
                else if (IS("0F3A")) f->vex_map = 3;
                else if (IS("W0")) f->vex_w = 0;
                else if (IS("W1")) f->vex_w = 1;
                else if (IS("WIG")) f->vex_w = 0, f->vex_wig = 1;
                else return "a VEX field it can't read";
#undef IS
                q += l;
                if (*q == '.') ++q;
            }
            if (!f->vex_map) return "a VEX prefix without its map";
            f->map = f->vex_map;
            continue;
        }
        if (t[0] == '/' && t[1] == 'r' && (!t[2] || (t[2] >= '0' && t[2] <= '9' && !t[3]))) { /* '/r1': a footnote */
            f->modrm = 8;
            continue;
        }
        if (t[0] == '/' && t[1] >= '0' && t[1] <= '7' && !t[2]) {
            f->modrm = t[1] - '0';
            continue;
        }
        if (!strcmp(t, "/is4")) {
            f->imm_bytes = 1;
            continue;
        }
        if (!strcmp(t, "ib") || !strcmp(t, "iw") || !strcmp(t, "id") || !strcmp(t, "io") || !strcmp(t, "cb") ||
            !strcmp(t, "cw") || !strcmp(t, "cd")) {
            int k = t[1] == 'b' ? 1 : t[1] == 'w' ? 2 : t[1] == 'd' ? 4 : 8;
            if (f->imm_bytes) f->imm2_bytes = k;
            else
                f->imm_bytes = k;
            continue;
        }
        if (!strcmp(t, "cp") || !strcmp(t, "co") || !strcmp(t, "ct")) return "a far pointer";
        if (!strcmp(t, "rb") || !strcmp(t, "rw") || !strcmp(t, "rd") || !strcmp(t, "ro")) {
            f->plus_r = 1;
            continue;
        }
        if (strlen(t) >= 2 && hex2(t, &b)) {
            const char* rest = t + 2;
            if (*rest == '+') {
                ++rest;
                if (*rest == 'i') return "an x87 register in the opcode";
                f->plus_r = 1;
                if (*rest && strcmp(rest, "rb") && strcmp(rest, "rw") && strcmp(rest, "rd") && strcmp(rest, "ro"))
                    return "an opcode it can't read";
            } else if (*rest) {
                if (!strcmp(rest, "/r")) f->modrm = 8; /* '55/r' */
                else if (hex2(rest, &bytes[7]) && !rest[2] && b == 0x0F) {
                    /* GF2P8AFFINEQB's '0F3A' (S-11) */
                    if (nb >= 6) return "an opcode too long";
                    bytes[nb++] = b;
                    b = bytes[7];
                } else
                    return "an opcode it can't read";
            }
            if (!nb && !f->vex && (b == 0x66 || b == 0xF2 || b == 0xF3) && i + 1 < n) {
                if (b == 0x66) f->p66 = 1;
                else
                    f->prep = b == 0xF3 ? 1 : 2;
                continue;
            }
            if (nb >= 6) return "an opcode too long";
            bytes[nb++] = b;
            continue;
        }
        return "an opcode column word it can't read";
    }
    if (!nb) return "no opcode byte";
    i = 0;
    if (!f->vex) {
        if (bytes[0] == 0x0F && nb >= 2) {
            i = 1;
            f->map = 1;
            if (nb >= 3 && (bytes[1] == 0x38 || bytes[1] == 0x3A)) {
                f->map = bytes[1] == 0x38 ? 2 : 3;
                i = 2;
            }
        }
    }
    f->opc = bytes[i++];
    if (i < nb) f->extra = bytes[i++];
    if (i < nb) return "an opcode of more bytes than it models";
    return NULL;
}

/* an operand of the instruction column: 1, or 0 with *why */
static int operand(Form* f, const char* s, Opnd* o, const char** why) {
    static const char* const f64[] = {"RAX", "RCX", "RDX", "RBX", NULL};
    static const char* const f32[] = {"EAX", "ECX", "EDX", "EBX", NULL};
    static const char* const f16[] = {"AX", "CX", "DX", "BX", NULL};
    static const char* const f8[] = {"AL", "CL", "DL", "BL", NULL};
    int k, n;
    char* end;
    memset(o, 0, sizeof *o);
    snprintf(o->text, sizeof o->text, "%s", s);
    for (k = 0; f64[k]; ++k) {
        int w = !strcmp(s, f64[k]) ? 64 : !strcmp(s, f32[k]) ? 32 : !strcmp(s, f16[k]) ? 16 : !strcmp(s, f8[k]) ? 8 : 0;
        if (w) {
            if (k == 2 && w == 16 && (!strcmp(f->mnem, "IN") || !strcmp(f->mnem, "OUT")))
                return *why = "an I/O port", 0;
            o->cls = CL_GPR, o->width = w, o->role = R_FIXED, o->fixed = k, o->regonly = 1;
            return 1;
        }
    }
    if (!strcmp(s, "1")) return o->cls = CL_ONE, o->width = 8, o->role = R_FIXED, 1;
    if (starts(s, "xmm") || starts(s, "ymm")) {
        const char* q = s + 3;
        o->cls = CL_VEC;
        o->width = s[0] == 'x' ? 128 : 256;
        if (*q >= '0' && *q <= '9') ++q;
        if (!*q) return o->regonly = 1, 1;
        if (*q == '/' && q[1] == 'm' && (n = (int)strtol(q + 2, &end, 10)) >= 8 && n <= 256 && !*end)
            return o->mem = n, 1;
        return *why = "a vector operand it can't read", 0;
    }
    if (!strcmp(s, "<XMM0>")) return o->cls = CL_VEC, o->width = 128, o->role = R_FIXED, o->fixed = 0, o->regonly = 1, 1;
    if (starts(s, "mm") || starts(s, "ST(") || !strcmp(s, "ST")) return *why = "MMX and x87 are not modelled", 0;
    if (starts(s, "zmm") || starts(s, "k") || strchr(s, '{')) return *why = "AVX-512 is not modelled", 0;
    if (!strcmp(s, "reg")) return o->cls = CL_GPR, o->width = f->rex_w || (f->vex && f->vex_w) ? 64 : 32, o->regonly = 1, 1;
    if (starts(s, "reg/m") || starts(s, "r32/m") || starts(s, "r64/m")) {
        n = atoi(strchr(s, 'm') + 1);
        if (n != 8 && n != 16 && n != 32 && n != 64) return *why = "an operand it can't read", 0;
        o->cls = CL_GPR;
        o->width = starts(s, "r64") ? 64 : starts(s, "r32") ? 32 : (f->rex_w ? 64 : 32);
        o->mem = n;
        return 1;
    }
    if (starts(s, "r/m")) {
        n = (int)strtol(s + 3, &end, 10);
        if ((n == 8 || n == 16 || n == 32 || n == 64) && !*end) return o->cls = CL_GPR, o->width = n, o->mem = n, 1;
        return *why = "an operand it can't read", 0;
    }
    if (s[0] == 'r' && s[1] >= '0' && s[1] <= '9') {
        n = (int)strtol(s + 1, &end, 10);
        if ((n == 8 || n == 16 || n == 32 || n == 64) && (!*end || ((*end == 'a' || *end == 'b') && !end[1])))
            return o->cls = CL_GPR, o->width = n, o->regonly = 1, 1;
        return *why = "an operand it can't read", 0;
    }
    if (starts(s, "imm")) {
        n = (int)strtol(s + 3, &end, 10);
        if ((n == 8 || n == 16 || n == 32 || n == 64) && !*end) return o->cls = CL_IMM, o->width = n, 1;
    }
    if (starts(s, "rel")) {
        n = (int)strtol(s + 3, &end, 10);
        if ((n == 8 || n == 16 || n == 32) && !*end) return o->cls = CL_REL, o->width = n, 1;
    }
    if (!strcmp(s, "m") || !strcmp(s, "mem")) return o->cls = CL_MEM, o->width = 64, o->mem = 8, 1;
    if (s[0] == 'm' && s[1] >= '0' && s[1] <= '9') {
        n = (int)strtol(s + 1, &end, 10);
        if ((n == 8 || n == 16 || n == 32 || n == 64 || n == 128 || n == 256) && !*end)
            return o->cls = CL_MEM, o->width = n, o->mem = n, 1;
    }
    if (starts(s, "vm")) return *why = "a vector of indices (VSIB) is not modelled", 0;
    if (starts(s, "moffs")) return *why = "a memory offset operand is not modelled", 0;
    if (!strcmp(s, "Sreg") || starts(s, "CR") || starts(s, "DR") || starts(s, "ptr") || starts(s, "bnd") ||
        starts(s, "tmm") || starts(s, "m16:") || strchr(s, '&') || strchr(s, ':') || !strcmp(s, "DX") ||
        !strcmp(s, "SS") || !strcmp(s, "CS") || !strcmp(s, "DS") || !strcmp(s, "ES") || !strcmp(s, "FS") ||
        !strcmp(s, "GS"))
        return *why = "a system or segment operand is not modelled", 0;
    return *why = "an operand it can't read", 0;
}

static int role_of(const char* s, int* read, int* write) {
    const char* paren = strchr(s, '(');
    *read = *write = 0;
    if (paren) {
        *read = strchr(paren, 'r') != NULL;
        *write = strchr(paren, 'w') != NULL;
    }
    if (starts(s, "ModRM:reg")) return R_REG;
    if (starts(s, "ModRM:r/m")) return R_RM;
    if (starts(s, "VEX.vvvv")) return R_VVVV;
    if (starts(s, "imm8[7:4]") || starts(s, "Imm8[7:4]") || starts(s, "is4")) return *read = 1, R_IS4;
    if (starts(s, "imm") || starts(s, "Imm") || starts(s, "iw") || starts(s, "ib") || starts(s, "id") ||
        starts(s, "Offset") || starts(s, "offset"))
        return *read = 1, R_IMM;
    if (starts(s, "opcode") || starts(s, "Opcode")) return R_OPREG;
    return R_FIXED;
}

/* the 16-bit forms whose rows have no operand to say so: the operand-size prefix the opcode column leaves out */
static int word_form(const char* m) {
    static const char* const w[] = {"CBW", "CWD", "CMPSW", "LODSW", "MOVSW", "SCASW", "STOSW", "INSW", "OUTSW",
                                    "PUSHF", "POPF", "IRET", NULL};
    int k;
    for (k = 0; w[k]; ++k)
        if (!strcmp(m, w[k])) return 1;
    return 0;
}

/* a 'Jcc'-style condition in the row's description: "(CF=0 and ZF=0)" */
static void condition_of(Form* f, const char* desc) {
    const char* o = strrchr(desc, '(');
    const char* c = o ? strchr(o, ')') : NULL;
    f->cond[0] = 0;
    if (!o || !c || c - o - 1 >= (long)sizeof f->cond) return;
    if (!strstr(o, "F=") && !strstr(o, "F\xE2\x89\xA0") && !strstr(o, "F =")) return;
    memcpy(f->cond, o + 1, (size_t)(c - o - 1));
    f->cond[c - o - 1] = 0;
}

static void lisp_name(Form* f) {
    char* p = f->name;
    char* e = f->name + sizeof f->name - 1;
    const char* q;
    int k;
    for (q = f->mnem; *q && p < e; ++q) *p++ = (char)(*q >= 'A' && *q <= 'Z' ? *q - 'A' + 'a' : *q);
    for (k = 0; k < f->nops; ++k) {
        const char* t = f->op[k].text;
        if (p < e) *p++ = '.';
        if (f->op[k].cls == CL_VEC && f->op[k].role != R_FIXED) {
            /* xmm1 -> xmm, xmm2/m128 -> xmm/m128 */
            *p++ = t[0], *p++ = t[1], *p++ = t[2];
            t += 3;
            if (*t >= '0' && *t <= '9') ++t;
        }
        for (; *t && p < e; ++t) {
            char c = *t;
            if (c == '<' || c == '>') continue;
            *p++ = (char)(c >= 'A' && c <= 'Z' ? c - 'A' + 'a' : c);
        }
    }
    *p = 0;
}

static void add_form(Forms* out, const Form* f) {
    unsigned k, dup = 1;
    Form g = *f;
    for (k = 0; k < out->n; ++k)
        if (!strncmp(out->forms[k].name, f->name, strlen(f->name)) &&
            (!out->forms[k].name[strlen(f->name)] || out->forms[k].name[strlen(f->name)] == '~'))
            ++dup;
    if (dup > 1) {
        size_t l = strlen(g.name);
        if (l + 4 < sizeof g.name) snprintf(g.name + l, sizeof g.name - l, "~%u", dup);
    }
    if (out->n == out->cap) {
        out->cap = out->cap ? out->cap * 2 : 1024;
        out->forms = (Form*)realloc(out->forms, out->cap * sizeof *out->forms);
        if (!out->forms) exit(1);
    }
    out->forms[out->n++] = g;
}

static void forms_of(const Page* p, Forms* out) {
    unsigned r;
    for (r = 0; r < p->nrows; ++r) {
        const PRow* row = &p->rows[r];
        Form f;
        char ins[128];
        char* ops[6];
        int n = 0, k, skipcol = 0;
        const PEnc* enc = NULL;
        const char* why = NULL;
        memset(&f, 0, sizeof f);
        f.page = p;
        f.row = row;
        f.cc = -1;
        /* SHLD's 'MRC Valid | N.E.': pdftotext ran the Op/En and the 64-bit mode's cell together, so the modes are
           one cell to the left (S-13) */
        {
            const char* sp = strchr(row->c[2], ' ');
            if (sp && (!strcmp(sp + 1, "Valid") || !strcmp(sp + 1, "Invalid") || !strcmp(sp + 1, "N.E."))) {
                PRow* w = (PRow*)row;
                free(w->c[4]);
                w->c[4] = w->c[3];
                w->c[3] = sd_dup(sp + 1);
                w->c[2][sp - row->c[2]] = 0;
            }
        }
        /* BSWAP r32's 'Valid*' (a footnote's mark), CMOVG r64's 'V/N.E.' (erratum E-7) */
        if (strcmp(row->c[3], "Valid") && strcmp(row->c[3], "Valid*") && strcmp(row->c[3], "V/N.E.")) continue;
        if (strlen(row->c[1]) >= sizeof ins) {
            skip(out, p, row, "an instruction column too long");
            continue;
        }
        strcpy(ins, row->c[1]);
        {
            char* sp = strchr(ins, ' ');
            char* q;
            size_t ml = sp ? (size_t)(sp - ins) : strlen(ins);
            if (ml >= sizeof f.mnem) {
                skip(out, p, row, "a mnemonic too long");
                continue;
            }
            memcpy(f.mnem, ins, ml);
            f.mnem[ml] = 0;
            q = sp ? sp + 1 : NULL;
            while (q && n < 6) {
                char* comma = strchr(q, ',');
                size_t l;
                if (comma) *comma = 0;
                ops[n] = (char*)ws(q);
                l = strlen(ops[n]);
                while (l && ops[n][l - 1] == ' ') ops[n][--l] = 0;
                if (l) ++n;
                q = comma ? comma + 1 : NULL;
            }
        }
        snprintf(f.text, sizeof f.text, "%s", row->c[1]);
        snprintf(f.open, sizeof f.open, "%s", row->c[2]);
        if (n > 5) {
            skip(out, p, row, "more than five operands");
            continue;
        }
        why = parse_opcode(&f, row->c[0]);
        if (why) {
            skip(out, p, row, why);
            continue;
        }
        f.nops = n;
        for (k = 0; k < n && !why; ++k)
            if (!operand(&f, ops[k], &f.op[k], &why)) break;
        if (why) {
            skip(out, p, row, why);
            continue;
        }
        snprintf(f.feature, sizeof f.feature, "%s", !strcmp(p->name, "POPCNT") ? "POPCNT" : row->c[5]);
        for (k = 0; k < (int)p->nenc; ++k)
            if (!strcmp(p->enc[k].open, row->c[2])) enc = &p->enc[k];
        /* the encoding tables of the pages with EVEX forms have a tuple type before the operands */
        if (enc && n && enc->nop > n &&
            (!strcmp(enc->op[0], "N/A") || !strcmp(enc->op[0], "NA") || strstr(enc->op[0], "Tuple") ||
             strstr(enc->op[0], "Full") || strstr(enc->op[0], "Half") || strstr(enc->op[0], "Quarter") ||
             strstr(enc->op[0], "Eighth") || strstr(enc->op[0], "Mem") || strstr(enc->op[0], "Scalar")))
            skipcol = 1;
        for (k = 0; k < n; ++k) {
            Opnd* o = &f.op[k];
            if (enc) {
                int role = role_of(enc->op[k + skipcol], &o->read, &o->write);
                if (o->role != R_FIXED) o->role = role;
                if (o->cls == CL_IMM || o->cls == CL_REL) {
                    if (o->role != R_IS4) o->role = R_IMM;
                    o->read = 1;
                }
                if (o->role == R_IS4 && o->cls != CL_VEC) o->role = R_IMM;
            } else {
                /* no Op/En row for it (a page whose table the extraction lost): an immediate the immediate, the
                   operand that may be memory ModRM.rm, of the registers with /digit the one r/m, else the first
                   ModRM.reg and the other r/m; the first operand written, every operand read */
                int regs_before = 0, j, other_memory = 0;
                o->read = 1;
                o->write = k == 0;
                for (j = 0; j < k; ++j) regs_before += f.op[j].role == R_REG || f.op[j].role == R_RM;
                for (j = 0; j < n; ++j)
                    if (j != k && f.op[j].mem) other_memory = 1;
                if (o->role == R_FIXED) continue;
                if (o->cls == CL_IMM || o->cls == CL_REL) o->role = R_IMM;
                else if (f.plus_r) o->role = R_OPREG;
                else if (o->mem || (f.modrm >= 0 && f.modrm < 8)) o->role = R_RM;
                else
                    o->role = other_memory || !regs_before ? R_REG : R_RM;
            }
        }
        /* roles against the operands */
        for (k = 0; k < n && !why; ++k) {
            Opnd* o = &f.op[k];
            if (o->role == R_FIXED && o->cls != CL_ONE && !(o->cls == CL_GPR || o->cls == CL_VEC))
                why = "an operand of the encoding table it can't place";
            if (o->role == R_RM && f.modrm < 0 && !f.plus_r) f.modrm = 0; /* SETcc's rows (E-16) */
            if ((o->role == R_REG && f.modrm != 8) || (o->role == R_VVVV && !f.vex) ||
                (o->role == R_OPREG && !f.plus_r) || (o->role == R_IMM && !f.imm_bytes))
                why = "an operand whose encoding the opcode column doesn't have";
            if (o->role == R_RM && o->cls == CL_IMM) why = "an operand whose encoding the opcode column doesn't have";
        }
        {
            /* two operands in one field: the encoding table's error, which an override mends */
            int rm = 0, rg = 0, vv = 0;
            for (k = 0; k < n; ++k) rm += f.op[k].role == R_RM, rg += f.op[k].role == R_REG, vv += f.op[k].role == R_VVVV;
            if (rm > 1 || rg > 1 || vv > 1) why = "two operands in one encoding field (the Op/En table's error)";
        }
        if (why) {
            skip(out, p, row, why);
            continue;
        }
        /* the names the pseudocode gives the operands; a destination that is also the first source of three
           operands is DEST, SRC2, SRC3 where the page says so (the FMA pages: 'DEST[63:0]*SRC3[63:0] + SRC2[63:0]') */
        for (k = 0; k < n; ++k) {
            const char* nm;
            int dest_src1 = n == 3 && f.op[0].read && f.op[0].write && strstr(p->operation, "SRC3") &&
                            !strstr(p->operation, "SRC1[");
            if (n == 1) nm = f.op[k].write ? "dest" : "src";
            else if (k == 0) nm = "dest";
            else if (n == 2) nm = "src";
            else if (dest_src1) nm = k == 1 ? "src2" : "src3";
            else
                nm = k == 1 ? "src1" : k == 2 ? "src2" : k == 3 ? "src3" : "src4";
            snprintf(f.op[k].name, sizeof f.op[k].name, "%s", nm);
        }
        /* the operand size: the first general-purpose operand's (MOVZX's destination; SHL r/m64, CL's r/m64) */
        for (k = 0; k < n && !f.opsize; ++k)
            if (f.op[k].cls == CL_GPR) f.opsize = f.op[k].width;
        if (!f.opsize) {
            int vec = 0;
            for (k = 0; k < n; ++k) vec |= f.op[k].cls == CL_VEC;
            if (!vec) f.opsize = word_form(f.mnem) ? 16 : f.rex_w || (f.vex && f.vex_w) ? 64 : 32;
            /* PUSH imm16: the operand size is the immediate's */
            if (!vec && !strcmp(f.mnem, "PUSH") && n == 1 && f.op[0].cls == CL_IMM && f.op[0].width == 16) f.opsize = 16;
        }
        for (k = 0; k < n; ++k)
            if (f.op[k].cls == CL_VEC && f.op[k].width > f.vlen) f.vlen = f.op[k].width;
        /* immediates narrower than the operand size are sign extended to it (Vol. 2A, 2.2.1.5) */
        for (k = 0; k < n; ++k)
            if (f.op[k].cls == CL_IMM && f.vlen == 0 && f.opsize > f.op[k].width && f.op[k].role == R_IMM)
                f.op[k].sext = f.opsize;
        /* a 16-bit operand size is the operand-size prefix's, which the opcode column leaves out (Vol. 2A, 2.1.1) */
        if (f.opsize == 16 && !f.vex && !f.vlen) f.p66 = 1;
        if (strstr(p->name, "cc") || (f.mnem[0] == 'J' && strcmp(f.mnem, "JMP") && strstr(p->name, "Jcc"))) {
            f.cc = f.opc & 15;
            condition_of(&f, row->c[6]);
        }
        lisp_name(&f);
        add_form(out, &f);
    }
}

void sd_forms(const Pages* pages, Forms* out) {
    unsigned i, k, j;
    memset(out, 0, sizeof *out);
    for (i = 0; i < pages->npages; ++i) forms_of(&pages->pages[i], out);
    /* a cc form whose row's description lost its condition takes it from a row of the same page and condition */
    for (k = 0; k < out->n; ++k) {
        Form* f = &out->forms[k];
        if (f->cc < 0 || f->cond[0]) continue;
        for (j = 0; j < out->n; ++j)
            if (out->forms[j].page == f->page && out->forms[j].cc == f->cc &&
                !strcmp(out->forms[j].mnem, f->mnem) && out->forms[j].cond[0]) {
                memcpy(f->cond, out->forms[j].cond, sizeof f->cond);
                break;
            }
    }
}
