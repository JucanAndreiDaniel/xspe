# AArch32 from the Sail: A32, T32 and T16

xspe describes AArch32's three instruction sets as it describes A64
([a64-from-sail.md](a64-from-sail.md)): the encodings are generated from
the Sail, and the semantics are written by hand from it in the normalized
vocabulary ([norm.md](norm.md)). This note says what differs.

## The source

The Sail is sail-arm's Armv9.4-A model (`arm-v9.4-a/src/instrs32.sail`,
BSD-3-Clause-Clear, copyright Arm Limited and its authors), at the commit
that ScarletNX's `src/common/cpu/arm/sail/README.md` names
(`5416ef6b43e9527c38dc71fb752259c1d01a47e1`). ScarletNX's own `a32.sail` is
a copy of that file cut to what its block compiler generates (T16, and
A32's data processing and branches), so it is not the input here: the
other groups are not in it.

The pipeline, the `a32-regen` target of `tools/sailscaf/CMakeLists.txt`:

1. ScarletNX's `tools/sailgen --extract` copies, from `instrs32.sail`, the
   decode functions that `tools/sailscaf/a32.roots` names, the decode
   clauses that call them and the execute functions they call. Only
   `instrs32.sail` is read: the helpers of `v8_base.sail` (`AddWithCarry`,
   `Shift_C`, `A32ExpandImm_C`) are not copied, so the stubs list them as
   primitives, with the form each takes here. (`tools/sailscaf`'s parser,
   ScarletNX's, does not read all of `v8_base.sail`.)
2. `sailscaf --arm32` reads that copy and writes `src/isa/a32/gen/enc.lisp`
   (one `defa32enc` for each root's clause) and, where none is,
   `gen/stubs.lisp` (the decode and execute functions as comments).

`a32.roots` takes every decode function of the integer instruction sets
that a program at EL0 runs: 508 encodings, 221 A32, 206 T32 and 81 T16.
It leaves out the FP and Advanced SIMD (V*), the crypto and CRC32, the
coprocessor transfers (MRC p15's TPIDRURO among them), the exclusives and
the acquire and release forms, the barriers, SETEND, and what a privileged
mode or a debugger does (CPS, ERET, HVC, SMC, SRS, RFE, the LDM and STM
forms of the banked registers, DCPS, HLT). Each of these needs a part of
the state or a primitive that the description does not have yet (below).

## The encodings

sail-arm's decode clauses of `__DecodeA32_*` (a word), `__DecodeT32` (a
32-bit Thumb instruction, its first halfword the high bits, as the Arm ARM
draws it) and `__DecodeT16` (a halfword) give each encoding's fixed bits
and its fields, as A64's do. An encoding's name is its decode function's
without `decode_aarch32_instrs_` and `enc_A_txt`: `ADD_i_A1enc_A_txt` is
`add-i-a1`, `LDR_i_T4enc_A_txt` is `ldr-i-t4`. Each line says its set:

```lisp
(defa32enc add-i-a1 "cond:4 0010100 s:1 rn:4 rd:4 imm12:12" :set a32 :sail "decode_...")
```

The clauses are tried in their order in the Sail, and a decode function
that finds its encoding is another's (`Error_See`, "SEE ADR") goes on to
the next. xspe's decoder tries the most specific encoding first instead,
which is the same where the encoding the SEE names fixes more bits; where
it does not, the body handles the case (LDR (literal) with P 0 and W 1 is
LDRT with Rn 15, UNPREDICTABLE). Most A32 clauses also have the guard
`cond != 1111`, which the stubs quote: that space is the unconditional
instructions'.

## The state

`src/isa/a32/state.lisp`, one state for three ISAs (`defisa a32`, `t32`,
`t16`, each `:state arm`, as the MIPS models share theirs):

| Declaration | What |
|---|---|
| `defregs arm` | `gpr`, R0-R15 (slot 15 not used: R15 is the pc place); `cpsr` with its fields at their places: `n z c v q` (31-27), `it-lo` (26-25), `ge` (19-16), `it-hi` (15-10), `e`, `thumb` (T, 5), `m` |
| `defexceptions arm` | `:illegal` (UNDEFINED), `:unpredictable` (the Sail's `Error_Unpredictable`, an ISA kind of its own: the machine chooses), `:syscall` (SVC), `:breakpoint` (BKPT), `:alignment` (MemA and MemS, LDRD, LDM, and a fetch from an A32 address that is not word-aligned) |
| `defcontrol arm` | `:insn-bytes :variable`: the step says 2 or 4, and `link-address` is the next instruction's address |
| `defmem arm` | little-endian, 32-bit addresses |

What differs between A32 and Thumb is resolved at transpile time by the ISA
in scope: `(r 15)` is the pc plus 8 in A32 and plus 4 in Thumb (the Sail's
`R_read`), `alu-write-pc` interworks in A32 and branches in Thumb,
`branch-write-pc` aligns to 4 or 2.

The model is ARMv8-A's AArch32 at EL0, the 32-bit program of a Switch's
Cortex-A57: unaligned word and halfword accesses are allowed (SCTLR.A 0),
data is little-endian (CPSR.E 0), integer division by zero gives 0, and a
BX to an A32 address with bit 1 set keeps the bit (the
`Unpredictable_A32FORCEALIGNPC` choice false), so the next fetch raises
`:alignment`.

## The condition and the IT block

The Sail runs a decode function's body only `if ConditionPassed()`, its
UNPREDICTABLE checks included. `defa32`, `deft32` and `deft16` (defa.lisp)
say it once for each set:

* A32: an encoding with a cond field runs where `(condition-holds cond)`;
  cond 1111 is UNDEFINED for it (the unconditional space has encodings of
  its own, more specific, which the decoder tries first).
* Thumb: an encoding runs where the IT block's condition holds
  (`ITSTATE<7:4>`, or AL outside a block). B's T1 and T3 encodings, which
  carry a condition, test their own (`(:own-cond t)`).

The step (exec.lisp) fetches a halfword in Thumb state, and a second one
where the first's bits 15-11 are 11101, 11110 or 11111. After a Thumb
instruction that ran in an IT block it advances ITSTATE
(`AArch32_ITAdvance`). IT itself runs outside a block (in one it is
UNPREDICTABLE), so the step keeps the ITSTATE that IT writes; nothing else
at EL0 writes ITSTATE. An instruction that raises leaves it as it was.

## Sharing the semantics

An execute function of the Sail (`execute_aarch32_instrs_ADD_i_OpA_A_txt`)
is one macro here (`arith-op`), which every encoding of the instruction
calls, in each set: an encoding's body is only its decode function (the
operands and the UNPREDICTABLE cases). The Sail has an `OpA` and an `OpT`
execute function where A32 and Thumb differ (A32's data processing writes
the pc through `ALUWritePC`); the ISA in scope makes the difference here.

## Tests

`tests/isa/a32`: `a32_sem` runs words that llvm-mc encoded (`--triple
armv8a`, and `thumbv8a` for Thumb) through the step, on values worked out
by hand from the Arm ARM's rules (the Sail the stubs quote), with the edge
cases of each group: the shifter's amounts 0, 32 and above, RRX, the
rotated immediates' carry, the flags each form keeps, the pc as an
operand, the conditions, UNPREDICTABLE and UNDEFINED encodings, unaligned
and misaligned accesses, write-back, interworking, saturation and the GE
flags. `a32_prog` and `lower_a32` run a program, evaluated and lowered to
C, with the same output. There is no differential check: this host has no
qemu-arm (nor qemu-aarch64, which A64's tests also lack).

## What has no form yet

| Need | Why |
|---|---|
| the exclusive monitor | LDREX, STREX, CLREX (A64's gap too) |
| memory order | DMB, DSB, ISB, the acquire and release forms |
| the FP and Advanced SIMD state | the V* instructions, FPSCR, VMRS and VMSR |
| the coprocessor registers of EL0 | MRC p15's TPIDRURO and TPIDRURW, the generic timer's CNTVCT (MRRC) |
| a big-endian data mode | SETEND, CPSR.E: `defmem`'s order is a constant |
| hints with a meaning | YIELD, WFE, WFI, SEV, SEVL do nothing here; a machine gives them one |
