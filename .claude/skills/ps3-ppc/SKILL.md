---
name: ps3-ppc
description: The Cell PPU (64-bit big-endian PowerPC with VMX) for xspe, and how xspe describes it and translates it to x86-64. It covers registers, instruction forms and fields, rotates and masks, record and overflow forms, carry, the FPU, VMX, reservations, barriers and the timebase. Use it for a change to PPU semantics, a `defppu` form, the PPU assembler or its tests. Use it also for the PPU-to-x86 selection and the recompiler. Use it also when a guest bug looks like a CPU bug: `CR0`, carry, mask, rounding, saturation or atomics.
---

# Cell PPU for xspe

This skill is for the PPU side of **xspe**. xspe is a PS3 emulator. Its machine is a Common Lisp description of
behavior (`src/`), and `ctil` (`tools/ctil/`) lowers it to C99 at build time.

The areas of the PPU:

- `src/isa/ppc` (package `ISA.PPC`): the PPU description.
- `src/isel` (package `ISEL`): the PPU to x86-64 selection.
- `src/isa/x86` (package `ISA.X86`): the x86-64 host description.
- `src/rec` (package `REC`): the recompiler, which writes x86-64 code at run time.

Each ISA, guest or host, follows `docs/isa.md` (`Adding an ISA`). That file gives the encodings, the rules of
semantics for the match, the tiles, the cost models and the host interface of the recompiler. Read it before you add
a PowerPC model, another host for the PPU, or a pair file.

## Ground rules

These rules apply to all of the project. Do not bend them.

- **RPCS3 is a reference for facts only.** RPCS3 is GPL-2.0-only, and xspe is GPL-3.0-or-later. Use a checkout of
  RPCS3 to learn what the Cell does. Examples are an undefined result, the precision of an estimate, and a quirk that
  a game needs. Then write it yourself from the definitions of the PowerPC books, in the vocabulary of the project.
  Never translate or copy RPCS3 code into xspe, into a skill or into a commit message.
- **The primary sources** are these:
  - IBM's `PowerPC Architecture Book I-III` (PowerISA 2.02).
  - The `Cell Broadband Engine Programming Handbook`.
  - The `Cell BE PPU User's Manual`.
  - The `AltiVec Technology Programming Environments Manual`.
- **The Lisp stays readable.** Keep the macros (`defppu`, `xo-finish`, `rc-cr0`, `ppc-mask` and the others). When
  ctil cannot compile a form, write a minimal repro and fix ctil. Never flatten, inline by hand or remove a macro of
  the description to avoid a ctil bug.
- **Tests check ctil, not ECL.** The tests compare the output of ctil with the golden files (`tests/golden/`).
  After an intended change, accept the new output with `-DXSPE_ACCEPT=ON` (`ctest -L golden`). Then examine the
  diff. To compare CL semantics with ECL, use `-DXSPE_ECL_ORACLE=ON` (`ctest -L oracle`).
- **Cite sources.** Each fact, table or algorithm from a different source gets an entry in `docs/refs.md`. The entry
  gives the exact version: the edition, the order number, the tag or the commit. Cite the key of the entry where you
  use the fact. Mark a fact from memory *(unverified)* until you find its source.
- **CMake and ctest.** Keep a file name to 8 characters or less where possible. Use one CL package for each area.
- **Bit numbers.** The core numbers bits **LSB-0**, and the PowerPC manuals number them **MSB-0**. Convert only in
  the helpers of `src/isa/ppc/util.lisp` (`msb-bit`, `msb-field`). Never convert in a different place.

## The Cell PPU in one page

- **The CPU.** The PPU is a 64-bit PowerPC (a subset of PowerISA 2.02). It is **big-endian** and in order, with two
  hardware threads at 3.2 GHz and the VMX (AltiVec) unit. User code runs with `MSR[SF]` = 1 (64-bit mode). Thus GPR
  results, `CR0` comparisons, carries and branch targets are 64-bit. PS3 user effective addresses fit in 32 bits, and
  the ABI keeps 32-bit pointers in structs, in a process of 64-bit mode.
- **Registers.** 32 GPRs (64-bit), 32 FPRs (64-bit, IEEE double format) and 32 VRs (128-bit). The CR has 8 fields of
  4 bits (LT GT EQ SO), and `CR0` is the most significant field. XER holds SO, OV, CA and the string byte count.
  There are also LR, CTR, FPSCR, VSCR (NJ, SAT), VRSAVE and the time base (`TB`, `TBU`).
- **Records and overflow.** `Rc = 1` sets `CR0` from the signed comparison of the full 64-bit result with 0, and
  copies SO from XER. `OE = 1` sets OV (and the sticky SO) on signed overflow. The carry forms set CA from the
  unsigned 64-bit carry.
- **Rotates.** `rlwinm`, `rlwnm` and `rlwimi` rotate the low word *doubled into the two halves* (ROTL32). Then they
  mask with `MASK(mb+32, me+32)`. When `mb > me`, the mask wraps and includes the high word, which then holds the
  rotated low word. The `rld*` instructions rotate 64 bits.
- **Memory.** Big-endian. The CPU accepts unaligned scalar accesses. The cache line and the reservation granule are **128
  bytes**, and `dcbz` sets 128 bytes to zero. `lwarx` and `ldarx` take a reservation. `stwcx.` and `stdcx.` store
  only if the reservation still holds, and they report the result in `CR0[EQ]`.
- **Order.** The memory order is weak. `sync` is a full barrier, and `lwsync` orders all pairs except store then
  load. `eieio` orders stores (and I/O). `isync` is a context barrier for the instruction fetch. On an x86-64 host
  (TSO), only `sync` needs a real fence.
- **Time base.** 79.8 MHz: `sys_time_get_timebase_frequency` gives 79800000. Read it with `mftb` (TBR 268) and
  `mftbu` (269). `mfspr` 268 and 269 also read it.
- **FPU.** IEEE double, with single-precision operations (opcode 59) that round their results to single. The
  `fmadd` family does fused operations (one rounding). `fres` and `frsqrte` are estimates.
- **VMX.** VMX floats round to nearest and have no exceptions. `NJ` sets denormals to zero, and the PS3 runs with NJ
  = 1. The integer operations with saturation set the sticky `VSCR[SAT]`. The Cell adds `lvlx`, `lvrx`, `stvlx` and
  `stvrx` (and their `l` forms) for unaligned vector access.

The references give the details. Read the reference that the task needs:

| Reference | Read it for |
| --- | --- |
| [references/isa.md](references/isa.md) | instruction forms and fields, opcodes, and integer semantics: CR, XER, rotates, shifts, multiply and divide, loads and stores, branches, SPRs, reservations, barriers |
| [references/fpvmx.md](references/fpvmx.md) | the FPU (FPSCR, rounding, NaN, conversions, estimates, single precision) and VMX (lanes, saturation, NJ, float operations, permutes, the loads and stores of the Cell) |
| [references/recomp.md](references/recomp.md) | the PPU to x86-64 path: symexec, the pair files, tiles, proofs, the register map of the recompiler, blocks, the pitfalls of the host |

## How xspe describes the PPU

| File | Contents |
| --- | --- |
| `src/isa/ppc/README.md` | the description of the area and its conventions. Read it first. |
| `src/isa/ppc/model/cell.lisp` | the Cell PPU, a core `defmodel` of the ISA `ppu`. The build selects the model with `XSPE_PPC_MODEL` (the PS3 sets `cell`). Its features are `:estimate-tables`, `:fctiw-sext` and `:vmx-left-right`. It also gives the 128-byte cache line and reservation granule, and the 79.8 MHz timebase. |
| `src/isa/ppc/model/ppc64le.lisp` | a generic 64-bit little-endian PowerPC (POWER8 and later): no Cell features, a 512 MHz timebase. Its VMX lanes are still big-endian. |
| `src/isa/ppc/state.lisp` | the `ppu` struct and its `defregs ppu`. The struct is the **HLE contract**: you can add a slot at the end, but never rename a slot. |
| `src/isa/ppc/util.lisp` | `defisa ppu`, `defppu`, `cell-choice`, the MSB-0 helpers (`msb-bit`, `msb-field`, `ppc-mask`, `rotl32x`), `defexceptions ppu`, `defcontrol ppu`, `defmem ppu`, the CR and XER helpers over core's `reg-field`, `update-cr0`, `rc-cr0`, `set-xer-ov`. `gpr`, `fpr` and `vr` stay as deprecated aliases for code outside an instruction. |
| `src/isa/ppc/alu.lisp` | integer arithmetic, logic, compare, trap, rotate and shift (`xo-finish`, `ra-finish`, `md6`) |
| `src/isa/ppc/branch.lisp` | the branches (`b`, `bc`, `bclr`, `bcctr`), CR logic, `mcrf`, `mfocrf`, `mtocrf`. The SPRs: `mfspr`, `mtspr`, `mftb` (`host-timebase`). `sc` (it calls `lv2-syscall`), opcode 1 `hletrap` (it calls `hle-trap`), `sync` and the cache hints. |
| `src/isa/ppc/ldst.lisp` | loads and stores of all widths: update, indexed, byte-reversed, multiple and string forms. Also reservations, `dcbz`, and the FP loads and stores. |
| `src/isa/ppc/fpu.lisp` | the scalar FP instructions and the FPSCR, on core's IEEE primitives (`src/core/float.lisp`) |
| `src/isa/ppc/vmx.lisp` | the VMX integer and float lanes, VSCR, and the vector loads and stores with `lvlx` and `lvrx` |
| `src/isa/ppc/exec.lisp` | `ppu-execute` (`define-executor`), `ppu-decode` (`define-decoder`), `ppu-step`, `ppu-run` |
| `src/isa/ppc/asm.lisp` | the assembler at compile time, from the `:asm` specs, and the extended mnemonics (`def-ppu-alias`) |
| `src/core/isa.lisp` | `defisa`, `definsn`, `define-executor`, `define-decoder`, `isa-encode`, `isa-fields-of`, `with-isa` |
| `src/core/bits.lisp` | `wrap`, `sext`, `bit-field`, `bit-at`, `b2i`, `rotl`, `rotr`, `bswap`, `clz`, `ctz`, `popcnt`, `ones`, `carry-out`, `add-overflow`, `saturate`, `mulh` |
| `src/core/vec.lisp` | `v128`, `vmap`, `vsplat`. `lane-le`, `set-lane-le` and `vlanes-le` are the canonical forms (lane 0 is the least significant). `lane-be`, `set-lane-be` and `vlanes-be` are the big-endian view. `lane`, `set-lane` and `vlanes` are the old big-endian names, which you must not use in new code. |
| `src/core/float.lisp`, `src/core/mem.lisp` | the IEEE primitives and float bit casts, `mem-read` and `mem-write` |

### Write an instruction

```lisp
;; (defppu name (pieces) options body): a piece is a string or (value width),
;; so extended opcodes stay in the manuals' decimal
(defppu add ((31 6) "rt:5 ra:5 rb:5 oe:1" (266 9) "rc:1") (:asm "add" rt ra rb) (:doc "Add")
  (let ((a (reg gpr ra)) (b (reg gpr rb)))
    (xo-finish (wrap 64 (+ a b)) (add-overflow 64 a b))))

(defppu addi ((14 6) "rt:5 ra:5 si:16") (:asm "addi" rt ra si) (:doc "Add Immediate")
  (set-reg gpr rt (wrap 64 (+ (reg0 gpr ra) (sext 16 si)))))
```

`defppu` is `definsn ppu` with an encoding string from the pieces. `(xo-finish v ov)` writes `v` to `rt`, sets OV
from `ov` when `oe = 1`, and sets `CR0` when `rc = 1`. `(ra-finish v)` writes `v` to `ra` and sets `CR0`.

The conventions (from `src/isa/ppc/README.md`):

- Write one `defppu` for each instruction. **Rc, OE, LK and AA are fields**, not separate instructions. The
  assembler maps the suffixes `.`, `o`, `l` and `a`. An instruction with a fixed Rc bit (`andi.`, `stwcx.`) has the
  dot in its name.
- **Registers** are core's forms in an instruction: `(reg gpr ra)`, `(reg0 gpr ra)`, `(set-reg fpr frt v)`,
  `(reg cr)`, `(reg-field xer ca)`. A function outside an instruction puts its body in `(with-isa (ppu) ...)`.
- The body binds `cpu` (the `ppu` struct), `insn` and each field as an unsigned integer of its width. The semantics
  function is `PPU/NAME`.
- **npc.** `ppu-step` sets `npc = pc + 4` (`step-begin`), runs the instruction, then sets `pc = npc` (`step-end`).
  Only a taken branch writes npc (`branch-to`, with `pc-rel` for a relative target). The link forms set LR to pc + 4
  (`link-address`).
- **xspe does not deliver exceptions.** An instruction calls `raise` with a kind (`:trap`, `:illegal`, or
  `:privileged` for an unknown SPR). The kind sets `(ppu-exc cpu)` to its code (`+exc-trap+`, `+exc-illegal+`,
  `+exc-spr+`). The pc stays on the instruction, and the caller decides and clears the code.
- **Undefined results** are core's `(undefined w)`. On the `cell` model, they are what a PS3 gives, with a citation
  (`cell-choice`, `[PS3AUTO]`). `src/isa/ppc/README.md` lists each choice. Write each new choice in the header
  comment of the file and in that README.
- Integers are exact CL integers. Wrap each register result explicitly (`wrap 64`). In the lowered C, an unwrapped
  value that overflows traps at run time, as safe CL does.
- `sc` calls `(lv2-syscall cpu)`, and opcode 1 calls `(hle-trap cpu index)`. `src/sys/ps3/lv2` defines the two. The
  PPU tests define a stub `lv2-syscall` in `tests/isa/ppc/harness.lisp`.

### Test

A test is an assembled program. `ctil --eval` runs it through `ppu-step` and prints the result. The test compares
the result with `tests/golden/<test>.out`:

```lisp
(let ((cpu (run-prog '((lis 3 #x7FFF) (ori 3 3 #xFFFF) (addo. 6 3 3)))))
  (show-gprs cpu 3 6) (show-cr-xer cpu))
```

The operands are in assembler order: `(lwz 3 8 1)` is `lwz r3,8(r1)`. Labels are symbols. Add cases to these files
in `tests/isa/ppc/`:

| File | Test | Contents |
| --- | --- | --- |
| `int.lisp` | `ppu_int` | integer instructions |
| `flow.lisp` | `ppu_flow` | branches and control flow |
| `fpu.lisp` | `ppu_fpu` | the FPU |
| `vmx.lisp` | `ppu_vmx` | VMX |
| `decode.lisp` | `ppu_decode` | the decoder |
| `model.lisp` | `ppu_model` | the CPU models |
| `bytes.lisp` | `ppu_bytes`, `ppu_bytes_le` | one program under `cell` and under `ppc64le` |
| `undef.lisp` | `ppu_undef`, `ppu_undef_le` | the results that Book I does not define |

A golden file records what the description computed when someone accepted it. It does not record what the hardware
does. Before you accept new output, check the architecture yourself. Write the values that you calculated in a
comment. Or compare them with the pseudocode of the manual or a trace from a real PS3.

Then examine `git diff tests/golden`. A golden match or an ECL match shows only that ctil evaluates and lowers the
description correctly. It does not show that the description is correct.

```sh
cmake -S . -B build -G Ninja && cmake --build build
ctest --test-dir build -R 'ppu_|lower_ppu|isel_ppu|x86_' --output-on-failure
```

`lower_ppu` compiles all of the description to C (`-Wall -Wextra -Werror`) and compares its output with
`tests/golden/lower_ppu.out`. Run all of `ctest --test-dir build` before you say that the work is complete. Run only
one build at a time.

## Pitfalls

When a game does not work correctly and the PPU is a possible cause, check these items first. The references give
the details of each item.

1. The record forms of word instructions set `CR0` from the **64-bit** result. `add.` of two `0x7FFFFFFF` is
   positive, not negative.
2. `rlwinm` with `mb > me`, the insert masks of `rlwimi`, and the split 6-bit fields of `rldic*`. `sh5` is a separate
   bit, and the field stores `mb5` in its low bit.
3. Shift counts. `slw`, `srw` and `sraw` use 6 bits: a count of 32 or more gives 0 or the sign fill. `sld`, `srd` and
   `srad` use 7 bits. `sraw` and `srad` set CA only when the source is negative and a 1 bit goes out.
4. The carry of `subfc` and `subfe` means "no borrow": `subfc` sets CA = 1 when `rb` >= `ra` unsigned.
5. `stwcx.` and `stdcx.` must fail after a store to the granule by another thread, an SPU or a DMA. `CR0` is then
   `0 0 EQ SO`.
6. The FPU single operations round one time to single, and `fmadds` has one rounding. Check `frsp` of a value out of range,
   the saturation of `fctiw[z]`, and NaN to `0x80000000`.
7. A VMX float with NJ = 1 sets denormal inputs and outputs to zero. `vmaddfp` has one rounding. Compilers use `vmaddfp` with
   a -0.0 addend as a plain multiply. `vrefp` and `vrsqrtefp` are estimates, and games need them to be close, not
   exact.
8. The core numbers big-endian lanes from the most significant lane (`lane-be` 0). x86 numbers its lanes from the
   least significant lane.
9. The frequency and the monotonic increase of `mftb`. Loops that measure time divide by 79.8 MHz.
10. VSCR at the start of a thread. `ppu-thread-setup-cpu` (`src/sys/ps3/lv2/thread.lisp`) starts new threads with
    NJ = 1 (`vscr` = `#x10000`), as RPCS3 does. But `ldr-boot` leaves the `vscr` of the primary thread at 0 (NJ = 0).
    Make the two agree when someone confirms the real value.

## The current state

This skill does not record the state of the work. Read these files for it:

- `src/isa/ppc/README.md`: the conventions, the undefined results and the TODO list of the PPU.
- `docs/rec.md`: the recompiler `src/rec` (blocks, the register map, the coverage, the tests, the next steps).
- `docs/isel.md`: the selection and the list of the covered PPU instructions.
- `src/sys/ps3/lv2/README.md`: the PPU threads and the scheduler.

## When you are not sure

Say it. These are open questions (the TODO of the README):

- the estimate values of the Cell for `vrefp`, `vrsqrtefp`, `vexptefp` and `vlogefp`
- the initial values of VSCR and FPSCR.

Do not invent exact values.
