# Scaffolds from ScarletNX's Sail: SM53, SM86 and A64

ScarletNX keeps three instruction sets in Sail: A64 (sail-arm's model, cut
to the instructions it recompiles, `src/common/cpu/aarch64/sail/a64.sail`
with its fixups `nx.sail`), and the Switch GPU's SM53 and SM86
(`src/nx/gpu/shader/sail/`). This note says how lisp-ps3 gets
`src/isa/sm53`, `src/isa/sm86` and `src/isa/a64` from them.

## What is generated and what is written by hand

The converter, `tools/sailscaf`, makes **scaffolds**, not semantics:

* `gen/enc.lisp`, committed and regenerated: one `def<isa>enc` per
  encoding, a `definsn` encoding string. This is data, as rvgen's
  `opcodes.lisp` is ([isa.md](isa.md), "Generating from a specification").
* `gen/stubs.lisp`, not loaded: one `def<isa>` per encoding, with the Sail
  of the instruction as a comment and `(todo)` as the body.

A person copies a stub into the ISA's semantics and writes the body in the
core vocabulary, in the PowerPC's style (`src/isa/ppc/alu.lisp`): ISA-local
macros for operands and tails, core forms for the meaning (`wrap`, `sext`,
`carry-out`, `add-overflow`, `b2i`, `mem-read`). The core gets no
high-level forms: no `AddWithCarry`, no `DecodeBitMasks`. Flags are writes
of their own, which symexec drops when nothing reads them.

Why not translate the bodies: Sail's helpers are polymorphic in width
(`bits('datasize)`), use tuples, mutable locals, loops and `undefined`, and
reach the whole architecture (sail-arm's A64 helpers call into exception
levels, the MMU and the debug state). A mechanical translation gives either
calls (opaque to isel) or huge inlined bodies that isel cannot match. The
GPU Sail is also not a full specification: it calls the translator's own
functions (`IntegerAdd`, `Right`, `GbufPointer`), whose meaning is C.

## How sailscaf reads Sail

It reuses ScarletNX's `tools/sailgen` front end: `parse.c` and `sailgen.h`
are copied unchanged (GPL-3.0-or-later, C99-clean), with the four helpers of
its `main.c` in `support.c`. The parse is the one sailgen uses for all three
Sail sources, so it reads them as they are.

On the parse, sailscaf walks each root's function once per encoding:

* The roots file (`sm53.roots`: `op FN OPCODE...`) gives each `execute_FN`
  and its encodings; `Form()` is the encoding's place on that line.
* The walk keeps the constants it knows: literals, `Form()`, and the
  arguments of a function the Sail defines, which it walks with them bound.
  An `if` on a constant keeps one branch. So `RightOf(Form())` of the
  register form names only `rb`.
* Each `Field(lo, n)` with constant arguments is a field. `Dst`, `RegA`,
  `RegB` and `Right(kind)` are fields with names (`rd`, `ra`, `rb`, `cbo`
  and `cbb`, `imm19` and `ineg`), as ScarletNX's decoder reads them.
* A function with no body (a `val`) is a primitive of the translator. The
  stub lists the ones each encoding reaches.

The encoding string is the decode file's fixed opcode bits, the guard
predicate (`pg:3 pgn:1` at 16), then the fields, first come first served; a
field that overlaps one already placed stays unnamed, and the stub says
`(bit-field insn lo n)` for it. Bits no one reads are `.`.

## Mapping, per source

| Sail | lisp-ps3 |
|---|---|
| a decode clause, or a roots `op` line's opcode | one `definsn` (an encoding with the size fields fixed: A64's `sf`, `size`, `Q` as separate instructions, so that each body has one width) |
| `Field(lo, n)`, a decode clause's `Slice(__opcode, lo, n)` | a field `name:n` of the encoding string |
| `bits('N)` with `'N` from a field | the definsn for each value; the body uses `(wrap N ...)` with a constant N |
| a register read or write (`X_read`, `R_read`, `V_read`) | the ISA's `(gpr n)`, `set-gpr`, `(vreg n)` macros |
| `PSTATE.N` ... `V`, CC | state slots, written beside the result |
| `undefined`, `UNKNOWN` | ScarletNX's choice (`nx.sail`: zeros), said in the file's header |
| a helper (`AddWithCarry`, `ShiftReg`, `DecodeBitMasks`, `Logic`) | written into the body by hand from core forms, or an ISA-local macro |
| a `val` with no body (`Mem_read`, `FPAdd`, `IntegerAdd`) | a core primitive if the meaning is primitive (below), else the body by hand |

A64's decode clauses already give the encodings in Sail
(`__DecodeA64_*` patterns: bit lists with `bitzero`, `bitone` and `_`, and
`Slice(__opcode, lo, n)` for each field). sailscaf's A64 mode reads them
from the clauses instead of a decode file, and walks the decode function
for the field names. SM86's words are 128 bits (`defisa sm86 :width 128`)
and its decode file gives the opcode's low bits and an operand form; its
Sail reads operands through `SrcBits(A|B|C)`, which sailscaf names by form,
as `Right` for SM53.

## Primitives the core vocabulary does not have

For SM53 and SM86 (the host is SPIR-V):

| Need | Why |
|---|---|
| f32 arithmetic with a rounding mode (`.RN .RM .RP .RZ`) and flush to zero | FADD, FMUL, FFMA have the mode in the word; CL floats round to nearest only |
| f16 arithmetic, f16x2 lanes | HADD2, HFMA2, HSET2 |
| approximate functions (MUFU: rcp, rsq, sin, cos, ex2, lg2) | the hardware's results are not IEEE; SPIR-V's GLSL.std are not exact either. A primitive with no exact meaning, which matches only itself |
| warp operations (SHFL, VOTE, BAR) | a thread's semantics alone cannot say them: a warp state |
| texture and surface operations | the abstract graphics state (`gfx.lisp`) or `defhost`s |

For A64 (the Switch 2's CPU: ARMv8.2-A and later features that it has):

| Need | Why |
|---|---|
| 64-bit guest addresses | `mem-read` takes 32-bit addresses; RV64 wraps them, which A64 code cannot accept |
| FP with FPCR: rounding mode, FZ, FZ16, DN, and the FPSR flags (IOC DZC OFC UFC IXC IDC) as outputs | `fadd` and the rest round by RMode and flush by FZ; the flags are cumulative state that code reads. PowerPC does this in ISA-local integer soft float (`sfp.lisp`), which isel cannot match to a host's FP |
| f16 arithmetic (FEAT_FP16) | the Switch 2 has it; the core has f16 conversions only |
| FP to integer with saturation and a rounding mode; round to integral | FCVTZS, FCVTAS, FRINTx |
| the exclusive monitor: load exclusive (mark), store exclusive (status) | LDXR, STXR, LDAXP, STXP: a host interface, not a formula |
| atomic read-modify-write and compare and swap (FEAT_LSE) | LDADD, SWP, CAS, CASP: one primitive with the operation as an argument |
| memory order: acquire load, release store, the barrier kinds | LDAR, STLR, LDAPR (FEAT_LRCPC), DMB, DSB, ISB |
| a host counter | CNTVCT_EL0 (a `defhost`) |
| carry-less multiply | PMULL, and CRC32 without loops (symexec does no loops) |
| bit reverse | RBIT (and CLS through `clz`) |
| little-endian lane order | the core numbers lanes big-endian; A64 lane 0 is the least significant. An ISA-local index helper, or a core variant |
| a trap to the system | SVC, BRK, UDF: `exc` plus the immediate, as `sc` does |

EL0 system registers (TPIDR_EL0, TPIDRRO_EL0, FPCR, FPSR, DCZID_EL0,
CTR_EL0, CNTFRQ_EL0) are state slots, not primitives.

## The prototype

`src/isa/sm53` on branch `a64-from-sail`: 252 encodings in `gen/enc.lisp`,
and IADD (R, C, I), LOP (R, C, I), MOV32I, LDG and STG written by hand.
`tests/isa/sm53/sem.lisp` (`sm53_sem`) checks them on sample values.

What the prototype showed:

* The Sail names only the bits the translator reads. LDG's `.E` (bit 45) is
  read by C, not by the Sail, so the scaffold does not name it.
* Two FFMA-family `Field`s (`sm53_float.sail` 375 and 378) have a place
  that is not constant for a form; sailscaf reports them.
* The register forms leave the constant forms' bits as `.`, so a field the
  manual gives but the Sail ignores is invisible: the decoder then accepts
  words that the hardware treats differently. The Maxwell manual
  (`scarletnx.github.io/manual`) is the check.

## Open questions

1. sailscaf reads a ScarletNX checkout (`LPS3_SCARLETNX_DIR`). Pin it in
   `cpmfile.json` as a commit with a hash, as riscv-opcodes is?
2. Field names: bit positions (`f48w2`) or names from the manual
   (`avg`, `x`, `cc`)? Names need a table per ISA in sailscaf.
3. SM53's state for one thread or for a warp of 32? Warp operations need
   the warp.
4. A64's FP: a core FP primitive with an environment argument (rounding
   mode, FZ, DN) and flag outputs, or ISA-local soft float as the PowerPC's?
5. A64's scope: the Switch 2's CPU feature list (which FEAT_* exactly) is
   needed for the profile that filters the decode clauses.
