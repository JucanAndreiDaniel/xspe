/* SPDX-License-Identifier: GPL-3.0-or-later
 *
 * cpudiff.c - random R3000A programs run by an independent interpreter,
 * for tests/isa/mips/cpudiff.lisp (test mips_cpudiff).
 *
 * The reference is xps1emu's cpu.c and gte.c (the PS1 emulator of xpos, its
 * core derived from psxe by Lisandro Alarcón, MIT), linked here on the host
 * (refcases.cmake builds them from LPS3_XPS1EMU_DIR, with PSX_GTE_EXACT) with
 * a flat little-endian RAM for its bus. Each case: 64 random instructions
 * at 10000h (every MIPS I instruction the PS1 has, its coprocessor 0 reads,
 * the GTE's moves and commands), random registers (r27 a code address for
 * jr/jalr, r28 the data address, 20080h, which nothing writes), 64 random
 * data words at 20000h, random GTE registers; psx_cpu_cycle STEPS times;
 * then the registers, the load in flight, hi/lo, pc, SR, Cause.ExcCode,
 * EPC, the data and the GTE registers.
 *
 * The unused fields of an instruction are zero (as binutils' table, the
 * description's decoder, requires; the R3000A ignores them, [PSXSPX]
 * "Illegal Opcodes"). What the generator keeps out, where psxe and the R3000A part (the
 * description follows the R3000A, [PSXSPX]): branches in delay slots, and
 * instructions that can raise an exception in a delay slot (psxe sets
 * Cause.BD only for a taken branch); mtc0 (psxe writes SR's unused bits)
 * and mfc0 of Cause; reads of the GTE's ORGB (see gte_data); swl, swr,
 * mthi, mtlo of a register the program loads (see untaint); BadVaddr and Cause above ExcCode are not compared
 * (psxe sets neither BadVaddr nor CE, and keeps an old BD). An exception
 * sends both to 80000080h, where memory is zero (nops) on both sides. The
 * registers are compared with the load in flight applied (psxe lands it at
 * the instruction after an exception, the description at the entry).
 *
 * Output: a Lisp file defining +cpu-ncases+, +cpu-steps+ and *cpu-cases*
 * (+cpu-words+ words per case, the layout in cpudiff.lisp).
 *
 * usage: cpudiff N STEPS SEED > cpucases.lisp
 */

#include "cpu.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---- the bus: 2 MiB of RAM, mirrored ---- */

static uint8_t ram[0x200000];

uint32_t psx_bus_read32(psx_bus_t* b, uint32_t a) {
    uint32_t v;
    (void)b;
    memcpy(&v, ram + (a & 0x1ffffc), 4);
    return v;
}
uint16_t psx_bus_read16(psx_bus_t* b, uint32_t a) {
    uint16_t v;
    (void)b;
    memcpy(&v, ram + (a & 0x1ffffe), 2);
    return v;
}
uint8_t psx_bus_read8(psx_bus_t* b, uint32_t a) { (void)b; return ram[a & 0x1fffff]; }
void psx_bus_write32(psx_bus_t* b, uint32_t a, uint32_t v) { (void)b; memcpy(ram + (a & 0x1ffffc), &v, 4); }
void psx_bus_write16(psx_bus_t* b, uint32_t a, uint32_t v) {
    uint16_t h = (uint16_t)v;
    (void)b;
    memcpy(ram + (a & 0x1ffffe), &h, 2);
}
void psx_bus_write8(psx_bus_t* b, uint32_t a, uint32_t v) { (void)b; ram[a & 0x1fffff] = (uint8_t)v; }
uint32_t psx_bus_get_access_cycles(psx_bus_t* b) { (void)b; return 0; }
void log_log(int level, const char* file, int line, const char* fmt, ...) {
    (void)level; (void)file; (void)line; (void)fmt;
}

/* ---- random numbers ---- */

static uint64_t rng;

static uint32_t rnd(void) {
    rng ^= rng >> 12;
    rng ^= rng << 25;
    rng ^= rng >> 27;
    return (uint32_t)((rng * 2685821657736338717ull) >> 32);
}

static uint32_t rnd_value(void) {
    static const uint32_t edge[] = { 0, 1, 0x7fffffff, 0x80000000, 0xffffffff, 0x8000, 0xffff8000, 31, 32 };

    if (rnd() % 4 == 0)
        return edge[rnd() % (sizeof(edge) / sizeof(edge[0]))];
    uint32_t v = rnd() >> (rnd() % 32);
    return (rnd() & 1) ? (uint32_t)-v : v;
}

/* ---- the program ---- */

#define CODE 0x10000u
#define DATA 0x20000u
#define NCODE 64

static uint32_t dest(void) {
    static const uint32_t r[] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19,
                                  20, 21, 22, 23, 24, 25, 26, 29, 30, 31 };
    return r[rnd() % (sizeof(r) / sizeof(r[0]))];
}

static uint32_t src(void) { return rnd() % 32; }

static uint32_t R(uint32_t fn, uint32_t rs, uint32_t rt, uint32_t rd, uint32_t sa) {
    return (rs << 21) | (rt << 16) | (rd << 11) | (sa << 6) | fn;
}

static uint32_t I(uint32_t op, uint32_t rs, uint32_t rt, uint32_t imm) {
    return (op << 26) | (rs << 21) | (rt << 16) | (imm & 0xffff);
}

/* an offset from r28 (20080h) inside the data, aligned to SIZE mostly */
static uint32_t offset(int size) {
    int32_t o = (int32_t)(rnd() % 0x100) - 0x80;

    if (rnd() % 64)
        o &= ~(size - 1);
    return (uint32_t)o;
}

/* a GTE data register to read: not ORGB (29), which psxe reads as the IRGB
   last computed, not from the current IR1-3 as the GTE does ([PSXSPX]
   "cop2r29 - ORGB": "Any changes to IR1,IR2,IR3 are reflected") */
static uint32_t gte_data(void) {
    uint32_t r = rnd() % 32;
    return r == 29 ? 28 : r;
}

/* the GPR an instruction loads, with a delay (0: none) */
static uint32_t load_target(uint32_t w) {
    uint32_t op = w >> 26;

    if ((op >= 0x20 && op <= 0x26) || ((op == 0x10 || op == 0x12) && ((w >> 21) & 0x1f) <= 2))
        return (w >> 16) & 0x1f;
    return 0;
}

/* an instruction that is not a branch; SAFE: none that can raise an exception */
static uint32_t insn(int safe) {
    static const uint32_t alu[] = { 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2a, 0x2b };
    static const uint32_t alu_safe[] = { 0x21, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2a, 0x2b };
    static const uint32_t imm[] = { 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f };
    static const uint32_t imm_safe[] = { 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f };
    static const uint32_t gte[] = { 0x01, 0x06, 0x0c, 0x10, 0x11, 0x12, 0x13, 0x14, 0x16, 0x1b, 0x1c,
                                    0x1e, 0x20, 0x28, 0x29, 0x2a, 0x2d, 0x2e, 0x30, 0x3d, 0x3e, 0x3f };

    for (;;) {
        switch (rnd() % 20) {
            case 0: case 1: case 2:
                return safe || rnd() % 4 ? R(alu_safe[rnd() % 8], src(), src(), dest(), 0)
                                         : R(alu[rnd() % 10], src(), src(), dest(), 0);
            case 3: {
                static const uint32_t sh[] = { 0x00, 0x02, 0x03, 0x04, 0x06, 0x07 };
                uint32_t f = sh[rnd() % 6];
                /* the unused field zero (sll's rs, sllv's sa), as binutils' table has it */
                return f < 4 ? R(f, 0, src(), dest(), rnd() % 32) : R(f, src(), src(), dest(), 0);
            }
            case 4: case 5: {
                uint32_t op = safe || rnd() % 4 ? imm_safe[rnd() % 7] : imm[rnd() % 8];
                return I(op, op == 0x0f ? 0 : src(), dest(), rnd_value());   /* lui: rs 0 */
            }
            case 6: {
                static const uint32_t md[] = { 0x18, 0x19, 0x1a, 0x1b };
                return R(md[rnd() % 4], src(), src(), 0, 0);
            }
            case 7: {
                static const uint32_t hl[] = { 0x10, 0x12 };
                if (rnd() & 1)
                    return R(hl[rnd() % 2], 0, 0, dest(), 0);
                return R((rnd() & 1) ? 0x11 : 0x13, src(), 0, 0, 0);
            }
            case 8: case 9: case 10: {
                /* loads: lb lh lwl lw lbu lhu lwr */
                static const uint32_t op[] = { 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26 };
                static const int size[] = { 1, 2, 1, 4, 1, 2, 1 };
                int k = rnd() % 7;
                uint32_t o = offset(size[k]);
                if (safe)
                    o &= ~(uint32_t)(size[k] - 1);
                return I(op[k], 28, dest(), o);
            }
            case 11: case 12: {
                /* stores: sb sh swl sw swr */
                static const uint32_t op[] = { 0x28, 0x29, 0x2a, 0x2b, 0x2e };
                static const int size[] = { 1, 2, 1, 4, 1 };
                int k = rnd() % 5;
                uint32_t o = offset(size[k]);
                if (safe)
                    o &= ~(uint32_t)(size[k] - 1);
                return I(op[k], 28, src(), o);
            }
            case 13:
                if (safe || rnd() % 8)
                    continue;
                return (rnd() & 1) ? ((rnd() & 0xfffff) << 6) | 0x0c : ((rnd() & 0xfffff) << 6) | 0x0d;
            case 14: {
                /* mfc0 of SR, EPC; mfc2/cfc2/mtc2/ctc2 */
                switch (rnd() % 5) {
                    case 0: return 0x40000000 | (dest() << 16) | ((rnd() & 1 ? 12 : 14) << 11);
                    case 1: return 0x48000000 | (dest() << 16) | (gte_data() << 11);
                    case 2: return 0x48400000 | (dest() << 16) | ((rnd() % 32) << 11);
                    case 3: return 0x48800000 | (src() << 16) | ((rnd() % 32) << 11);
                    default: return 0x48c00000 | (src() << 16) | ((rnd() % 32) << 11);
                }
            }
            case 15: {
                /* lwc2, swc2 */
                uint32_t o = offset(4);
                if (safe)
                    o &= ~3u;
                return I((rnd() & 1) ? 0x32 : 0x3a, 28, gte_data(), o);
            }
            case 16:
                /* a GTE command, random fields and fake bits */
                return 0x4a000000 | (rnd() & 0x1ffffc0) | gte[rnd() % 22];
            default:
                return R(0x21, src(), src(), dest(), 0);
        }
    }
}

/* a branch or jump at index i of the code, to an instruction of the code */
static uint32_t branch(int i) {
    uint32_t t = rnd() % NCODE;
    uint32_t off = (t - (uint32_t)(i + 1)) & 0xffff;

    switch (rnd() % 12) {
        case 0: return I(0x04, src(), src(), off);                      /* beq */
        case 1: return I(0x05, src(), src(), off);                      /* bne */
        case 2: return I(0x06, src(), 0, off);                          /* blez */
        case 3: return I(0x07, src(), 0, off);                          /* bgtz */
        case 4: return I(0x01, src(), 0x00, off);                       /* bltz */
        case 5: return I(0x01, src(), 0x01, off);                       /* bgez */
        case 6: return I(0x01, src(), 0x10, off);                       /* bltzal */
        case 7: return I(0x01, src(), 0x11, off);                       /* bgezal */
        case 8: return (0x02u << 26) | (((CODE + 4 * t) >> 2) & 0x3ffffff); /* j */
        case 9: return (0x03u << 26) | (((CODE + 4 * t) >> 2) & 0x3ffffff); /* jal */
        case 10: return R(0x08, 27, 0, 0, 0);                           /* jr r27 */
        default: return R(0x09, 27, 0, dest(), 0);                      /* jalr rd, r27 */
    }
}

/* psxe's swl, swr, mthi and mtlo read their register after landing a load
   in flight, so in a load's delay slot they see the new value where the
   R3000A sees the old ([PSXSPX] "Caution - Load Delay"): they get a register
   that no instruction of the program loads */
static void untaint(uint32_t* code) {
    uint32_t loaded = 1;       /* r0: never a choice */

    for (int i = 0; i < NCODE; i++)
        loaded |= 1u << load_target(code[i]);
    loaded |= (1u << 27) | (1u << 28);
    for (int i = 0; i < NCODE; i++) {
        uint32_t w = code[i], op = w >> 26, fn = w & 0x3f, field;

        if (op == 0x2a || op == 0x2e)
            field = 16;                                     /* swl, swr: rt */
        else if (op == 0 && (fn == 0x11 || fn == 0x13))
            field = 21;                                     /* mthi, mtlo: rs */
        else
            continue;
        if (!(loaded & (1u << ((w >> field) & 0x1f))))
            continue;
        for (uint32_t r = 1; r < 32; r++)
            if (!(loaded & (1u << r))) {
                code[i] = (w & ~(0x1fu << field)) | (r << field);
                break;
            }
        if (code[i] == w)
            code[i] = R(0x21, 0, 0, 0, 0);                  /* every register loaded: a nop */
    }
}

static uint32_t realistic_gte(int r) {
    switch (r) {
        case 8: return rnd() % 0x1001;
        case 28: return rnd() & 0x7fff;
        case 31: case 63: return 0;
        case 58: return 0x80 + rnd() % 0x380;
    }
    if (r < 32 || r == 36 || r == 44 || r == 52 || r > 56)
        return (rnd() & 1) ? (uint32_t)-(rnd() % 0x1000) : rnd() % 0x1000;
    return (rnd() & 0xfff) | ((rnd() & 0xfff) << 16);
}

static void out(uint32_t w) { printf(" %u", w); }

int main(int argc, char** argv) {
    int n = argc > 1 ? atoi(argv[1]) : 100;
    int steps = argc > 2 ? atoi(argv[2]) : 100;
    psx_cpu_t* cpu = calloc(1, sizeof(psx_cpu_t));

    rng = argc > 3 ? strtoull(argv[3], NULL, 0) : 1;
    if (rng == 0)
        rng = 1;

    printf(";; generated by tests/isa/mips/cpudiff.c (%d cases of %d steps, seed %s): see there\n",
           n, steps, argc > 3 ? argv[3] : "1");
    printf("(in-package :isa.mips)\n");
    printf("(defconstant +cpu-ncases+ %d)\n(defconstant +cpu-steps+ %d)\n(defconstant +cpu-words+ 392)\n",
           n, steps);
    printf("(defparameter *cpu-cases* (make-array %d :element-type '(unsigned-byte 32) :initial-element 0))\n",
           n * 392);
    printf("(declaim (type (simple-array (unsigned-byte 32) (%d)) *cpu-cases*))\n", n * 392);
    printf("(defun cpu-case (c words)\n"
           "  (loop for w in words for i from (* c 392) do (setf (aref *cpu-cases* i) w)))\n");

    for (int c = 0; c < n; c++) {
        uint32_t regs[32], hi, lo, code[NCODE], data[64], gte[64];
        int slot = 0;

        memset(ram, 0, sizeof(ram));
        psx_cpu_init(cpu, NULL);
        psx_cpu_set_a_kcall_hook(cpu, NULL);
        psx_cpu_set_b_kcall_hook(cpu, NULL);
        cpu->cop0_r[COP0_SR] = 0x40000000;       /* kernel, BEV 0, CU2 */
        cpu->cop0_r[COP0_CAUSE] = 0;
        cpu->pc = CODE;
        cpu->next_pc = CODE + 4;

        for (int r = 0; r < 32; r++)
            regs[r] = r == 0 ? 0 : rnd_value();
        regs[27] = CODE + 4 * (rnd() % NCODE);
        regs[28] = DATA + 0x80;
        hi = rnd_value();
        lo = rnd_value();
        for (int i = 0; i < NCODE; i++) {
            if (slot) {
                code[i] = insn(1);
                slot = 0;
            } else if (i < NCODE - 1 && rnd() % 6 == 0) {
                code[i] = branch(i);
                slot = 1;
            } else {
                code[i] = insn(0);
            }
        }
        untaint(code);
        for (int i = 0; i < 64; i++)
            data[i] = rnd_value();
        for (int r = 0; r < 64; r++)
            gte[r] = realistic_gte(r);

        memcpy(cpu->r, regs, sizeof(regs));
        cpu->hi = hi;
        cpu->lo = lo;
        for (int i = 0; i < NCODE; i++)
            psx_bus_write32(NULL, CODE + 4 * i, code[i]);
        for (int i = 0; i < 64; i++)
            psx_bus_write32(NULL, DATA + 4 * i, data[i]);
        gte_write_register(cpu, 28, gte[28]);
        for (int r = 0; r < 64; r++)
            if (r != 28)
                gte_write_register(cpu, r, gte[r]);

        for (int s = 0; s < steps; s++)
            psx_cpu_cycle(cpu);

        printf("(cpu-case %d '(", c);
        /* the inputs: 32 registers, hi, lo, 64 code, 64 data, 64 GTE */
        for (int r = 0; r < 32; r++) out(regs[r]);
        out(hi); out(lo);
        for (int i = 0; i < NCODE; i++) out(code[i]);
        for (int i = 0; i < 64; i++) out(data[i]);
        for (int r = 0; r < 64; r++) out(gte[r]);
        /* the results: 32 registers with the load in flight applied, hi, lo,
           pc, SR, Cause.ExcCode, EPC, 64 data, 64 GTE */
        if (cpu->load_d)
            cpu->r[cpu->load_d] = cpu->load_v;
        for (int r = 0; r < 32; r++) out(cpu->r[r]);
        out(cpu->hi); out(cpu->lo); out(cpu->pc);
        out(cpu->cop0_r[COP0_SR]); out(cpu->cop0_r[COP0_CAUSE] & 0x7c); out(cpu->cop0_r[COP0_EPC]);
        for (int i = 0; i < 64; i++) out(psx_bus_read32(NULL, DATA + 4 * i));
        for (int r = 0; r < 64; r++) out(gte_read_register(cpu, r));
        printf("))\n");
    }

    free(cpu);
    return 0;
}
