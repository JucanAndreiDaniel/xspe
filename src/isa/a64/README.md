<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# A64: AArch64 at EL0

The Switch 2's CPU runs A64 code at EL0. The description is made as
[docs/a64-from-sail.md](../../../docs/a64-from-sail.md) says: the encodings
come from the decode clauses of ScarletNX's `a64.sail` ([SCARLETNX] in
docs/refs.md: sail-arm's Armv9.4-A model, [SAILARM], BSD-3-Clause-Clear,
with ScarletNX's `nx.sail` fixups for EL0), and
the semantics are written by hand in the normalized vocabulary
(docs/norm.md) from the stubs.

| File | Contents |
|---|---|
| `state.lisp` | `defisa a64`; `defregs` (`gpr`, 32 registers of 64 bits, 31 the SP; `nzcv`, a flags register), `defexceptions`, `defcontrol`, `defmem` (little-endian); register 31 as ZR or SP (`xreg`, `xreg-sp`, `set-x`, `set-x-sp`); the flags of a sum and of a logical result |
| `defa.lisp` | `defa64enc` (a generated encoding), `defa64`, `defa64w` (the 32-bit and 64-bit encodings of one body) |
| `gen/enc.lisp` | 412 encodings, one for each root decode clause of ScarletNX's `a64.roots` and of `tools/sailscaf/a64.roots` (B and BL), two where `sf` is free (`-32`, `-64`), from `tools/sailscaf --a64` |
| `gen/stubs.lisp` | not loaded: each encoding's decode and execute functions as comments, the Sail primitives they reach with their norm forms, and a `(todo)` body |
| `int.lisp` | ADD, ADDS, SUB, SUBS (immediate, shifted register, extended register), AND, ANDS, ORR, EOR (immediate), AND, ANDS, ORR, EOR, BIC, ORN (shifted register), LSLV, LSRV, ASRV, RORV |
| `move.lisp` | MOVZ, MOVN, MOVK; SBFM, BFM, UBFM (LSL, LSR, ASR, SBFX, UBFX, BFI, BFXIL, SXTB, UXTH ... are these); EXTR (ROR immediate) |
| `cond.lisp` | CSEL, CSINC, CSINV, CSNEG (CSET, CSETM, CINC, CNEG ... are these); CCMP, CCMN (register, immediate); ConditionHolds |
| `mul.lisp` | MADD, MSUB (MUL, MNEG), SMADDL, UMADDL, SMULH, UMULH (the core's `mulh`), SDIV, UDIV (a divisor of 0 gives 0, INT_MIN / -1 gives INT_MIN) |
| `branch.lisp` | B, BL, BR, BLR, RET, B.cond, CBZ, CBNZ, TBZ, TBNZ (`branch-to`, `pc-rel`, `link-address`), ADR, ADRP |
| `ldst.lisp` | the integer loads and stores in every addressing form (LDR, STR, LDRB, LDRH, LDRSB, LDRSH, LDRSW: post-indexed, pre-indexed, unsigned offset, unscaled LDUR/STUR, unprivileged LDTR/STTR, register offset; literal), the pairs (LDP, STP, LDPSW, LDNP, STNP), the prefetches (PRFM, PRFUM: nothing), the exclusives (LDXR, LDAXR, STXR, STLXR of each size, LDXP, LDAXP, STXP, STLXP, CLREX) on a value-based monitor, the ordered accesses (LDAR, STLR, LDLAR, STLLR, LDAPR, LDAPUR, STLUR, LDAPURS*), SVC, BRK and HLT. A field the decode clause fixes in part is fixed by `defa64x`, one instruction for each value |
| `sys.lisp` | MRS and MSR of the EL0 system registers (NZCV, FPCR, FPSR, TPIDR_EL0, TPIDRRO_EL0 read only, CTR_EL0, DCZID_EL0, CNTFRQ_EL0, CNTVCT_EL0 and CNTPCT_EL0 from `host-a64-counter`), SYS (DC ZVA; IC IVAU, DC CVAC, CVAU, CVAP, CIVAC do nothing), HINT (NOP, YIELD...), DMB, DSB, ISB; any other register or SYS is undefined at EL0 |
| `exec.lisp` | the executor, the decoder, the step and the run loop |

Tests (`tests/isa/a64`): `a64_sys` runs the system instructions,
`a64_ldst` runs the loads, stores and
exclusives the same way, on memory it fills first. `a64_sem` runs words that `llvm-mc` encoded (an
encoder independent of the Sail) on values worked out from the Arm ARM's
rules, with the edge cases of each group (shifts by 0 and by the width
minus 1, INT_MIN / -1 and division by 0, NZCV after each conditional
compare, branch offsets at their limits), and the undefined encodings;
`a64_prog` and `lower_a64` run a program with a loop, a call and a
return, evaluated and lowered to C, with the same output. `a64_qemu`
(`qemu/`) is the independent check: one routine of every group run in
qemu-aarch64 -cpu cortex-a57 and in the interpreter, x0-x28 compared. It
is skipped where qemu-aarch64 is missing, as it is on the host the groups
were written on, so it has not run yet.

## Candidates: helpers and primitives with no core form

The ISA's own helpers in `int.lisp`: `shift-reg` (ShiftReg), `extend-reg`
(ExtendReg), `bit-mask`, `logic-imm` and `logic-imm-undefined` (DecodeBitMasks),
`movewide`, `bitfield`, `extr-body`, and
these, which another ISA can use:

| Helper | Meaning |
|---|---|
| `replicate` | a field of WIDTH bits repeated through W bits (the Sail's Replicate) |
| `xreg`, `set-x` | register 31 as a zero register in some operand places only: `reg0` tests register 0 |
| `extend-reg`'s sign extension | `sext` of a width known only at run time |
| `bit-mask`'s rotation | `rotr` of a width known only at run time (DecodeBitMasks' element) |
| EXTR's two words | ctil does not lower a shift of a 128-bit value by a run-time amount, so EXTR joins the two words' parts instead of shifting Rn:Rm (a ctil gap, not a missing form) |

The Sail primitives that the 378 stubs reach and that the core cannot
express yet:

| Sail primitives | What is missing |
|---|---|
| `GuestLoadExclusive`, `GuestStoreExclusive`, `GuestExclusiveValue`, `GuestExclusiveStatus`, `ClearExclusiveLocal` | an atomic compare-and-swap for the monitor (ldst.lisp keeps it as state and compares with plain accesses, enough for one guest thread at a time) |
| `GuestAtomicAdd`, `And`, `Or`, `Xor`, `Swap`, `SMin`, `SMax`, `UMin`, `UMax`, `GuestCompareSwap` | atomic read-modify-write and compare and swap (FEAT_LSE) |
| `DataMemoryBarrier`, `DataSynchronizationBarrier`, `InstructionSynchronizationBarrier`, `SpeculativeStoreBypassBarrierToVA`, `ToPA`, `ConsumptionOfSpeculativeDataBarrier` | memory order: a fence with its kind, acquire and release |
| `Hint_Yield`, `Hint_WFE`, `Hint_WFI`, `SendEvent`, `SendEventLocal`, `Hint_DGH`, `Hint_CLRBHB` | hints, which a machine gives a meaning (a yield to the scheduler) |
| `FPToFixedJS` | FJCVTZS's JavaScript conversion (a rule around `fcvt-to-int`) |
| `FPRoundIntN` | FRINT32 and FRINT64 (FEAT_FRINTTS): `fround-int` with a range rule |
| `FPRoundingMode`, the FPCR and FPSR | the FP state: registers and fields (no core gap, not declared yet) |

The others map to core forms (the stubs say which): `mem`, `set-mem`,
`raise`, `branch-to`, `model-has`, `lane-le`, `cls`, `clz`, the FP
primitives of docs/float.md. The rest are features that EL0 on the
Switch 2 does not reach, which nx.sail removes: SPE, BRBE, GCS, TME,
SError, `ProcessorID`.
