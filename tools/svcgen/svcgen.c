/* SPDX-License-Identifier: GPL-3.0-or-later
   Copyright 2026 the ScarletNX contributors
   Ported from Eden (tools/svc_generator.py: the declarations' parsing and the register allocation):
   SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
   SPDX-FileCopyrightText: Copyright 2023 yuzu Emulator Project
   From ScarletNX's tools/svcgen/svcgen.c ([SCARLETNX] in docs/refs.md): its parser of hos.svc and its register
   allocation (Eden's RegisterAllocator) unchanged but for C99, and a writer of Lisp in place of its C. */
/* svcgen: Horizon's SVC table for xspe, generated at build time from ScarletNX's src/nx/hle/svc/hos.svc (the input is
   not pinned: XSPE_SCARLETNX_DIR, cmake/horizon.cmake; the output is not committed). Each SVC's registers follow from
   its declaration as Eden's generator lays them out, for the 64-bit ABI (AAPCS64: eight 8-byte registers, all of them
   parameters) and the 32-bit one (AAPCS32: eight 4-byte registers, four of them parameters, the rest taken from the
   first free one):
   - an output passed by pointer (out or out_* with a *) has no input register but takes the parameter's place in the
     count. Outputs go out in their own count after the return value, unaligned
   - an input wider than a register takes several, starting at an even one while they are parameters
   - an output without a * (out_* by value) is an address the SVC writes through, so it is an input
   It writes one Lisp file (src/sys/horizon/svc.lisp reads it): a DEFSVC-DECL form for each SVC, its number, its name,
   its flags, its return type and registers, and each argument with its type, its direction and its registers in each
   ABI.

   Usage: svcgen [--out OUT.lisp] [--layout] SPEC
   The output is only rewritten when it changes. */
#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_TYPES 64
#define MAX_SVCS  256 /* SNX_SVC_COUNT (common/runtime/interface.h): numbers 0 to 0xFF */
#define MAX_ARGS  8
#define MAX_NAME  64
#define NREGS     8

/* the ABIs, Eden's BIT_32 and BIT_64 */
enum { A32, A64 };

typedef struct {
    char name[MAX_NAME];
    int size[2];         /* bytes in the 32-bit and the 64-bit ABI */
    char ctype[MAX_NAME]; /* what the handler takes, "-" for a structure no handler takes yet */
} Type;

typedef struct {
    int type;
    char name[MAX_NAME];
    int output, outptr;
    int regs[2][NREGS], nregs[2];
} Arg;

enum { F_STUB = 1, F_QUIET = 2, F_NOWARN = 4 };

typedef struct {
    int defined, line, flags, ret;
    char name[MAX_NAME];
    Arg args[MAX_ARGS];
    int nargs;
    int ret_regs[2][NREGS], nret_regs[2];
} Svc;

static Type types[MAX_TYPES];
static int ntypes;
static Svc svcs[MAX_SVCS];
static const char* spec_path;

static char* obuf;
static size_t olen, ocap;

static void fail(int line, const char* fmt, ...) {
    va_list ap;
    if (line)
        fprintf(stderr, "%s:%d: ", spec_path, line);
    else
        fprintf(stderr, "svcgen: ");
    va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap);
    fputc('\n', stderr);
    exit(1);
}

static void out(const char* fmt, ...) {
    char line[512];
    size_t n;
    int made;
    va_list ap;
    va_start(ap, fmt);
    made = vsnprintf(line, sizeof line, fmt, ap);
    va_end(ap);
    /* a line the buffer does not hold is not written cut: the names of the spec made it */
    if (made < 0 || (size_t)made >= sizeof line)
        fail(0, "a generated line of %d bytes passes the %d a line holds", made, (int)sizeof line - 1);
    n = strlen(line);
    if (olen + n + 1 > ocap) {
        ocap = (olen + n + 1) * 2;
        obuf = (char*)realloc(obuf, ocap);
        if (!obuf) fail(0, "out of memory");
    }
    memcpy(obuf + olen, line, n + 1);
    olen += n;
}

/* written only when it changes, so svc.c recompiles only then (Ninja's restat) */
static void flush(const char* path) {
    FILE* f = fopen(path, "rb");
    if (f) {
        char* old = (char*)malloc(olen + 1);
        size_t got = old ? fread(old, 1, olen + 1, f) : 0;
        int same = old && got == olen && !memcmp(old, obuf, olen);
        free(old);
        fclose(f);
        if (same) {
            olen = 0;
            return;
        }
    }
    f = fopen(path, "wb");
    if (!f || fwrite(obuf, 1, olen, f) != olen || fclose(f)) fail(0, "cannot write %s", path);
    olen = 0;
}

/* ============================================================ the spec */
static const char* skip_space(const char* p) {
    while (*p == ' ' || *p == '\t') p++;
    return p;
}
/* an identifier (letters, digits, _ and ::) into buf: the text after it */
static const char* word(const char* p, char* buf, int line, const char* what) {
    size_t n = 0;
    p = skip_space(p);
    while (isalnum((unsigned char)*p) || *p == '_' || *p == ':') {
        if (n + 1 >= MAX_NAME) fail(line, "the %s is too long", what);
        buf[n++] = *p++;
    }
    buf[n] = 0;
    if (!n) fail(line, "expected the %s", what);
    return p;
}
static const char* number(const char* p, int* v, int line, const char* what) {
    char* end;
    long n = strtol(skip_space(p), &end, 0);
    if (end == skip_space(p) || n < 0 || n > 0xFFFF) fail(line, "expected the %s", what);
    *v = (int)n;
    return end;
}
static int find_type(const char* name, int line) {
    int i;
    for (i = 0; i < ntypes; i++)
        if (!strcmp(types[i].name, name)) return i;
    fail(line, "unknown type '%s'", name);
    return -1;
}

/* type NAME SIZE32 SIZE64 CTYPE */
static void parse_type(const char* p, int line) {
    Type* t;
    if (ntypes == MAX_TYPES) fail(line, "too many types");
    t = &types[ntypes];
    p = word(p, t->name, line, "type's name");
    p = number(p, &t->size[A32], line, "type's 32-bit size");
    p = number(p, &t->size[A64], line, "type's 64-bit size");
    p = skip_space(p);
    if (*p == '-') {
        strcpy(t->ctype, "-");
        p++;
    } else
        p = word(p, t->ctype, line, "type's C type");
    if (*skip_space(p)) fail(line, "unexpected text after the type");
    if (t->size[A32] > 8 * 4 || t->size[A64] > 8 * 8) fail(line, "a type larger than the eight registers");
    for (t = types; t < &types[ntypes]; t++)
        if (!strcmp(t->name, types[ntypes].name)) fail(line, "type %s defined twice", t->name);
    ntypes++;
}

/* NUMBER [stub|quiet|nowarn]... RET NAME(TYPE[*] NAME, ...); with Eden's declarations as written */
static void parse_svc(const char* p, int line) {
    char w[MAX_NAME];
    int id, *flags;
    Svc* s;
    p = number(p, &id, line, "SVC's number");
    if (id >= MAX_SVCS) fail(line, "SVC 0x%x is past the table's 0x%x", id, MAX_SVCS);
    s = &svcs[id];
    if (s->defined) fail(line, "SVC 0x%02x declared again (line %d)", id, s->line);
    s->defined = 1;
    s->line = line;
    flags = &s->flags;
    for (;;) {
        p = word(p, w, line, "return type");
        if (!strcmp(w, "stub"))
            *flags |= F_STUB;
        else if (!strcmp(w, "quiet"))
            *flags |= F_QUIET;
        else if (!strcmp(w, "nowarn"))
            *flags |= F_NOWARN;
        else
            break;
    }
    s->ret = find_type(w, line);
    if (strcmp(types[s->ret].name, "Result")) *flags |= F_NOWARN; /* no result for the warning to look at */
    p = word(p, s->name, line, "SVC's name");
    p = skip_space(p);
    if (*p++ != '(') fail(line, "expected ( after the name");
    p = skip_space(p);
    while (*p != ')') {
        Arg* a;
        int star = 0;
        if (s->nargs == MAX_ARGS) fail(line, "more than %d arguments", MAX_ARGS);
        a = &s->args[s->nargs++];
        p = word(p, w, line, "argument's type");
        a->type = find_type(w, line);
        p = skip_space(p);
        if (*p == '*') {
            star = 1;
            p++;
        }
        p = word(p, a->name, line, "argument's name");
        /* Eden: every output is named out or out_*; one not passed by pointer is a user pointer, an input */
        a->output = !strcmp(a->name, "out") || strstr(a->name, "out_") != NULL;
        a->outptr = a->output && !star;
        if (star && !a->output) fail(line, "%s is passed by pointer, but isn't named as an output", a->name);
        p = skip_space(p);
        if (*p == ',')
            p = skip_space(p + 1);
        else if (*p != ')')
            fail(line, "expected , or ) after %s", a->name);
    }
    p = skip_space(p + 1);
    if (*p != ';' || *skip_space(p + 1)) fail(line, "expected ; at the end of the declaration");
}

static void read_spec(const char* path) {
    char buf[512];
    int line = 0;
    FILE* f = fopen(path, "r");
    if (!f) fail(0, "cannot open %s", path);
    while (fgets(buf, sizeof buf, f)) {
        const char* p = skip_space(buf);
        size_t n = strlen(buf);
        line++;
        if (n && buf[n - 1] != '\n' && !feof(f)) fail(line, "line too long");
        while (n && (buf[n - 1] == '\n' || buf[n - 1] == '\r')) buf[--n] = 0;
        if (!*p || *p == '#') continue;
        if (!strncmp(p, "type ", 5))
            parse_type(p + 5, line);
        else if (isdigit((unsigned char)*p))
            parse_svc(p, line);
        else
            fail(line, "expected a type, an SVC or a comment");
    }
    fclose(f);
}

/* ============================================================ registers (Eden's RegisterAllocator) */
typedef struct {
    int used[NREGS];
    int bytes, params, line;
} Alloc;

static int take(Alloc* al, int r) {
    if (al->used[r]) fail(al->line, "register %d allocated twice", r);
    al->used[r] = 1;
    return r;
}
/* one register at ngrn, or the first free one once ngrn is past the parameters: the register, and *inc the step */
static int add_single(Alloc* al, int ngrn, int* inc) {
    int i;
    if (ngrn < al->params) {
        *inc = 1;
        return take(al, ngrn);
    }
    *inc = 0;
    for (i = 0; i < NREGS; i++)
        if (!al->used[i]) return take(al, i);
    fail(al->line, "no registers left");
    return -1;
}
/* the registers of a value of size bytes at ngrn: their count in regs, the step in *inc */
static int add(Alloc* al, int ngrn, int size, int align, int* regs, int* inc) {
    int n = 0, i, left = size;
    if (size <= al->bytes) {
        regs[0] = add_single(al, ngrn, inc);
        return 1;
    }
    *inc = align ? ngrn % 2 : 0;
    while (left > 0) {
        regs[n++] = add_single(al, ngrn + *inc, &i);
        *inc += i;
        left -= al->bytes;
    }
    return n;
}
static void layout(Svc* s, int abi) {
    Alloc in, outs;
    int i, inc, ngrn = 0;
    memset(&in, 0, sizeof in);
    in.bytes = abi == A64 ? 8 : 4;
    in.params = abi == A64 ? 8 : 4;
    in.line = s->line;
    outs = in;
    for (i = 0; i < s->nargs; i++) {
        Arg* a = &s->args[i];
        if (a->output && !a->outptr) {
            ngrn++;
            continue;
        }
        a->nregs[abi] = add(&in, ngrn, types[a->type].size[abi], 1, a->regs[abi], &inc);
        ngrn += inc;
    }
    ngrn = 0;
    if (types[s->ret].size[abi]) {
        s->nret_regs[abi] = add(&outs, ngrn, types[s->ret].size[abi], 0, s->ret_regs[abi], &inc);
        ngrn += inc;
    }
    for (i = 0; i < s->nargs; i++) {
        Arg* a = &s->args[i];
        if (!a->output || a->outptr) continue;
        a->nregs[abi] = add(&outs, ngrn, types[a->type].size[abi], 0, a->regs[abi], &inc);
        ngrn += inc;
    }
}

/* ============================================================ the output: Lisp */
static int is_output(const Arg* a) { return a->output && !a->outptr; }

/* NAME in Lisp's spelling: SetHeapSize set-heap-size, out_address out-address */
static const char* lisp_name(const char* name) {
    static char buf[2 * MAX_NAME];
    size_t n = 0;
    const char* p;
    for (p = name; *p; p++) {
        unsigned char c = (unsigned char)*p;
        if (c == '_' || c == ':')
            c = '-';
        else if (isupper(c)) {
            if (p != name && n && buf[n - 1] != '-' &&
                (islower((unsigned char)p[-1]) || isdigit((unsigned char)p[-1]) ||
                 (p[1] && islower((unsigned char)p[1]))))
                buf[n++] = '-';
            c = (unsigned char)tolower(c);
        }
        if (c == '-' && n && buf[n - 1] == '-') continue;
        buf[n++] = (char)c;
    }
    buf[n] = 0;
    return buf;
}

static void regs_out(const int* regs, int n) {
    int i;
    out("(");
    for (i = 0; i < n; i++) out("%s%d", i ? " " : "", regs[i]);
    out(")");
}

static void write_lisp(const char* path) {
    int id, i;
    out(";;;; svc.lisp - Horizon's SVCs (generated by xspe's tools/svcgen from ScarletNX's hos.svc; do not edit, not "
        "committed).\n");
    out(";;;; SPDX-License-Identifier: GPL-3.0-or-later\n;;;;\n");
    out(";;;; The declarations are Eden's (tools/svc_generator.py, GPL-3.0-or-later and GPL-2.0-or-later), as ScarletNX's\n");
    out(";;;; hos.svc carries them; the registers are Eden's allocation. src/sys/horizon/svc.lisp reads each form:\n");
    out(";;;;   (defsvc-decl NUMBER lisp-name \"Name\" :flags (...) :ret \"Type\" :ret64 (r) :ret32 (r)\n");
    out(";;;;     :args ((lisp-name \"Type\" :in|:out|:out-address (64-bit registers) (32-bit registers)) ...))\n\n");
    out("(in-package :sys.horizon)\n\n");
    out("(defsvc-types");
    for (i = 0; i < ntypes; i++) out(" (\"%s\" %d %d)", types[i].name, types[i].size[A32], types[i].size[A64]);
    out(")\n\n");
    for (id = 0; id < MAX_SVCS; id++) {
        const Svc* s = &svcs[id];
        if (!s->defined) continue;
        out("(defsvc-decl #x%02X %s \"%s\" :flags (", id, lisp_name(s->name), s->name);
        out("%s%s%s", s->flags & F_STUB ? ":stub " : "", s->flags & F_QUIET ? ":quiet " : "",
            s->flags & F_NOWARN ? ":nowarn" : "");
        out(") :ret \"%s\" :ret64 ", types[s->ret].name);
        regs_out(s->ret_regs[A64], s->nret_regs[A64]);
        out(" :ret32 ");
        regs_out(s->ret_regs[A32], s->nret_regs[A32]);
        out("\n  :args (");
        for (i = 0; i < s->nargs; i++) {
            const Arg* a = &s->args[i];
            out("%s(%s \"%s\" %s ", i ? "\n          " : "", lisp_name(a->name), types[a->type].name,
                is_output(a) ? ":out" : a->outptr ? ":out-address" : ":in");
            regs_out(a->regs[A64], a->nregs[A64]);
            out(" ");
            regs_out(a->regs[A32], a->nregs[A32]);
            out(")");
        }
        out("))\n");
    }
    flush(path);
}

/* --layout: each SVC's registers as "inputs>outputs", each x:r, the 64-bit ABI's register and the 32-bit one's (lo+hi
   for a value in two), as ScarletNX's svcgen prints them: for a check against Switchbrew's SVC page, or against it */
static void print_regs(const int* regs, int n) {
    int i;
    for (i = 0; i < n; i++) printf("%s%d", i ? "+" : "", regs[i]);
}
static void print_layout(void) {
    int id, i;
    for (id = 0; id < MAX_SVCS; id++) {
        const Svc* s = &svcs[id];
        int sep = 0;
        if (!s->defined) continue;
        printf("%02x ", id);
        for (i = 0; i < s->nargs; i++) {
            const Arg* a = &s->args[i];
            if (is_output(a)) continue;
            printf("%s", sep++ ? " " : "");
            print_regs(a->regs[A64], a->nregs[A64]);
            printf(":");
            print_regs(a->regs[A32], a->nregs[A32]);
        }
        printf(">");
        sep = 0;
        if (s->nret_regs[A64]) {
            sep = 1;
            print_regs(s->ret_regs[A64], s->nret_regs[A64]);
            printf(":");
            print_regs(s->ret_regs[A32], s->nret_regs[A32]);
        }
        for (i = 0; i < s->nargs; i++) {
            const Arg* a = &s->args[i];
            if (!is_output(a)) continue;
            printf("%s", sep++ ? " " : "");
            print_regs(a->regs[A64], a->nregs[A64]);
            printf(":");
            print_regs(a->regs[A32], a->nregs[A32]);
        }
        printf(" %s%s\n", s->name, s->flags & F_STUB ? " (stub)" : "");
    }
}

int main(int argc, char** argv) {
    const char* out_path = NULL;
    int i, show = 0;
    for (i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--out") && i + 1 < argc)
            out_path = argv[++i];
        else if (!strcmp(argv[i], "--layout"))
            show = 1;
        else if (argv[i][0] != '-' && !spec_path)
            spec_path = argv[i];
        else
            spec_path = NULL, i = argc;
    }
    if (!spec_path || (!out_path && !show)) {
        fprintf(stderr, "usage: svcgen [--out OUT.lisp] [--layout] SPEC\n");
        return 2;
    }
    read_spec(spec_path);
    for (i = 0; i < MAX_SVCS; i++)
        if (svcs[i].defined) {
            layout(&svcs[i], A64);
            layout(&svcs[i], A32);
        }
    if (show) print_layout();
    if (out_path) write_lisp(out_path);
    free(obuf);
    return 0;
}
