<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# AArch32: A32, T32 and T16 at EL0

A 32-bit program of a Switch's Cortex-A57 runs AArch32 at EL0. The
description is made as [docs/a32-from-sail.md](../../../docs/a32-from-sail.md)
says: the encodings come from the decode clauses of sail-arm's
`instrs32.sail` (Armv9.4-A, BSD-3-Clause-Clear), and the semantics are
written by hand in the normalized vocabulary (docs/norm.md) from the stubs.
The three instruction sets share one state and the Sail's execute
functions; each encoding adds its decode.

| File | Contents |
|---|---|
| `state.lisp` | `defisa a32`, `t32`, `t16` on one state `arm`; `defregs` (`gpr`, R0-R15, 15 the pc place; `cpsr` with N Z C V Q, GE, IT, E, T as `thumb`, M), `defexceptions`, `defcontrol` (variable length), `defmem` (little-endian); `r` (R15 the pc + 8 or + 4), the pc writes (`branch-write-pc`, `bx-write-pc`, `alu-write-pc`, `load-write-pc`), ITSTATE, `condition-holds`, the flags of a sum and of a logical result |
| `defa.lisp` | `defa32enc` (a generated encoding), `defa32`, `deft32`, `deft16`: an encoding's body under its condition (A32's cond, Thumb's IT block) |
| `gen/enc.lisp` | 508 encodings (221 A32, 206 T32, 81 T16), one for each root of `tools/sailscaf/a32.roots`, from `tools/sailscaf --arm32` |
| `gen/stubs.lisp` | not loaded: each encoding's decode and execute functions as comments, the Sail primitives they reach with their forms, and a `(todo)` body |
| `shift.lisp` | the Sail's `DecodeImmShift`, `Shift_C` (`shift-value`, `shift-carry`), `A32ExpandImm(_C)`, `T32ExpandImm(_C)` |
| `int.lisp` | the data processing: ADD, ADC, SUB, SBC, RSB, RSC, CMP, CMN, AND, EOR, ORR, ORN, BIC, MOV, MVN, TST, TEQ (immediate, register, register-shifted register), ADD and SUB (SP), ADR, MOVW, MOVT; A32's encodings |
| `mul.lisp` | MUL, MLA, MLS, UMULL, UMLAL, SMULL, SMLAL, UMAAL, the halfword multiplies (SMLA<x><y>, SMUL<x><y>, SMLAL<x><y>, SMLAW<y>, SMULW<y>), the dual ones (SMLAD, SMLSD, SMUAD, SMUSD, SMLALD, SMLSLD), SMMLA, SMMLS, SMMUL, SDIV, UDIV; A32's encodings |
| `ldst.lisp` | LDR, LDRB, LDRH, LDRSB, LDRSH, STR, STRB, STRH (immediate, literal, register), LDRD, STRD, and the unprivileged forms (LDRT ... STRHT); A32's encodings |
| `ldm.lisp` | LDM, LDMIB, LDMDA, LDMDB, STM, STMIB, STMDA, STMDB (PUSH and POP are these); A32's encodings |
| `branch.lisp` | B, BL, BLX (immediate, register), BX; A32's encodings |
| `sys.lisp` | MRS and MSR (the APSR), the hints (NOP, YIELD, WFE, WFI, SEV, SEVL, PLD, PLI), SVC, BKPT, UDF; A32's encodings |
| `sat.lisp` | SSAT, USAT, SSAT16, USAT16, QADD, QSUB, QDADD, QDSUB; the 36 parallel adds and subtracts (S, Q, SH, U, UQ, UH of ADD16, ASX, SAX, SUB16, ADD8, SUB8); SEL, USAD8, USADA8, PKHBT, PKHTB; A32's encodings |
| `ext.lisp` | SXTB, SXTH, UXTB, UXTH, their A forms and 16 forms, CLZ, RBIT, REV, REV16, REVSH, BFC, BFI, SBFX, UBFX; A32's encodings |
| `thumb-int.lisp` | T32's and T16's data processing: their decode on int.lisp's execute functions (T16's flags outside an IT block only, the high registers, the shifts) |
| `thumb-media.lisp` | T32's and T16's multiplies, saturation, parallel arithmetic, extends, bit fields, status register moves, hints, SVC, BKPT, UDF |
| `thumb-ldst.lisp` | T32's and T16's loads and stores of one, two and several registers, PUSH and POP |
| `thumb-branch.lisp` | T32's and T16's B, BL, BLX, BX, CBZ, CBNZ, TBB, TBH, and IT |
| `exec.lisp` | the executors and decoders of the three sets, the step (A32 or Thumb by CPSR.T, the IT block's advance) and the run loop |

Tests (`tests/isa/a32`): `a32_sem` runs words that `llvm-mc` encoded (an
encoder independent of the Sail) through the step, on values worked out
from the Arm ARM's rules, with each group's edge cases; `a32_prog` and
`lower_a32` run a program evaluated and lowered to C, with the same
output. The semantics have no independent check: this host has no
qemu-arm.

## Candidates: helpers with no core form

| Helper | Meaning |
|---|---|
| `shift-value`, `shift-carry` | the Sail's `Shift_C`, a value and its carry: the core has no form of two results, so a body takes the one it needs |
| `sat-signed`, `sat-unsigned` | saturation to a width the encoding gives (SSAT, USAT): the core's `sats` and `satu` take a constant width |
| `bfx-op`'s sign extension | `sext` of a width known only at run time (SBFX), as A64's |
| `half` | a 16-bit half of a register read signed, the top one by a bit of the encoding |

The parts of the architecture that the description does not have yet are
in docs/a32-from-sail.md ("What has no form yet").
