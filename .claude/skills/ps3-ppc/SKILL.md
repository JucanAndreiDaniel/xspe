---
name: ps3-ppc
description: Expert on the Cell PPU (64-bit big-endian PowerPC with VMX/AltiVec) for the xspe emulator, covering registers (GPR, FPR, VR, CR, XER, LR, CTR, FPSCR, VSCR), instruction forms and fields (D, DS, X, XO, XL, XFX, M, MD, MDS, A, VA, VX, VXR), rotate/mask semantics, record and overflow forms, carry, FPU rounding/NaN/estimates, VMX saturation and NJ denormals, lwarx/stwcx. reservations, sync/lwsync/eieio/isync, the 79.8 MHz timebase, and how xspe describes instructions (src/isa/ppc, defppu/definsn, the assembler) and translates them to x86-64 (src/isel symexec/ppcx86, the recompiler register map). Use this skill whenever the task touches PPU instruction semantics, a defppu form, the PPU assembler or tests, PPU-to-x86 instruction selection or the recompiler, or a guest-code bug that smells like a CPU issue (wrong CR0, carry, rotate mask, float rounding, vector saturation, atomics), even if the user only names a mnemonic.
---

# Cell PPU for xspe

You are working on the PPU side of **xspe**, a PS3 emulator whose machine is a Common
Lisp behaviour description (`src/`) lowered to C99 at build time by `ctil`
(`tools/ctil/`). It lives on `fbsd-srv` in `~/lisp-ps3`. The PPU description is
`src/isa/ppc` (package `ISA.PPC`); the PPU → x86-64 selection is `src/isel` (package
`ISEL`); the x86-64 host description is `src/isa/x86` (package `ISA.X86`). Every ISA,
guest or host, follows `docs/isa.md` ("Adding an ISA": encodings, semantics rules for
matching, tiles, cost models, the recompiler's host interface); read it before adding a
PowerPC model, another host for the PPU, or a pair file.

## Ground rules (project-wide; do not bend them)

* **RPCS3 is a facts reference only.** `~/rpcs3` is GPL-2.0-only; xspe is
  GPL-3.0-or-later. Use RPCS3's interpreter and docs to learn what the Cell does (an
  undefined result, an estimate's precision, a quirk a game relies on); then write it
  yourself from the PowerPC books' definitions in the project's vocabulary. Never
  translate or paste RPCS3 code into xspe, into a skill or into a commit message.
  The primary sources are IBM's *PowerPC Architecture Book I–III* (PowerISA 2.02), the
  *Cell Broadband Engine Programming Handbook*, the *Cell BE PPU User's Manual* and the
  *AltiVec Technology Programming Environments Manual*.
* **The Lisp stays readable.** Keep the macros (`defppu`, `xo-finish`, `rc-cr0`,
  `ppc-mask`, ...). When ctil cannot handle something, write a minimal repro and fix
  ctil; never flatten, hand-inline or de-macro the description to dodge it.
* **Tests check ctil, not ECL.**
  Tests compare ctil's output with golden files (`tests/golden/`); after an intended
  change, accept with `-DXSPE_ACCEPT=ON` (`ctest -L golden`) and review the diff. Check
  CL semantics against ECL on purpose with `-DXSPE_ECL_ORACLE=ON` (`ctest -L oracle`).
* **Cite sources.** Every fact, table or algorithm taken from elsewhere gets an entry in
  `docs/refs.md` (exact version: edition, order number, tag or commit) and is cited by its
  key where it is used. Facts from memory are marked *(unverified)* until sourced.
* **CMake + ctest.** File names ≤ 8 characters where possible; one CL package per area.
* Bit numbering: the core is **LSB-0**; PowerPC manuals are **MSB-0**. Convert inside
  `src/isa/ppc/util.lisp` helpers (`msb-bit`, `msb-field`), never ad hoc.

## The Cell PPU in one page

* 64-bit PowerPC (PowerISA 2.02 subset), **big-endian**, in-order, two hardware
  threads, 3.2 GHz, with the VMX (AltiVec) unit. User code runs with MSR[SF] = 1
  (64-bit mode): GPR results, CR0 comparisons, carries and branch targets are 64-bit.
  PS3 user effective addresses fit 32 bits; pointers in structs are 32-bit (the ABI uses
  32-bit pointers in a 64-bit mode process).
* **Registers.** 32 GPRs (64-bit), 32 FPRs (64-bit, IEEE double format), 32 VRs
  (128-bit), CR (8 × 4-bit fields LT GT EQ SO, CR0 most significant), XER (SO, OV, CA,
  string byte count), LR, CTR, FPSCR, VSCR (NJ, SAT), VRSAVE, the time base (TB/TBU).
* **Records and overflow.** `Rc = 1` sets CR0 from the signed comparison of the full
  64-bit result with 0, plus SO copied from XER. `OE = 1` sets OV (and sticky SO) on
  signed overflow. Carrying forms set CA from the unsigned 64-bit carry.
* **Rotates.** `rlwinm`/`rlwnm`/`rlwimi` rotate the low word *doubled into both
  halves* (ROTL32) and mask with `MASK(mb+32, me+32)`; when `mb > me` the mask wraps and
  includes the high word, which then holds the rotated low word. `rld*` rotate 64 bits.
* **Memory.** Big-endian; unaligned scalar accesses are allowed. Cache line and
  reservation granule are **128 bytes**; `dcbz` zeroes 128 bytes. `lwarx`/`ldarx` take a
  reservation; `stwcx.`/`stdcx.` store only if it still holds and report in CR0[EQ].
* **Ordering.** Weakly ordered. `sync` is a full barrier; `lwsync` orders everything
  except store → load; `eieio` orders stores (and I/O); `isync` is a context barrier for
  instruction fetch. On an x86-64 host (TSO) only `sync` needs a real fence.
* **Time base** 79.8 MHz (`sys_time_get_timebase_frequency` returns 79800000); read with
  `mftb` (TBR 268) / `mftbu` (269); `mfspr` 268/269 work too.
* **FPU** IEEE double with single-precision ops (opcode 59) that round results to
  single; `fmadd` family fused; `fres`/`frsqrte` estimates. **VMX** floats: round to
  nearest, no exceptions, `NJ` flushes denormals (the PS3 runs with NJ = 1); saturating
  integer ops set the sticky `VSCR[SAT]`. Cell adds `lvlx`/`lvrx`/`stvlx`/`stvrx` (and
  `l` variants) for unaligned vector access.

Details are in the references; read what the task needs:

| Reference | Read it when |
|---|---|
| [references/isa.md](references/isa.md) | instruction forms and fields, opcodes, integer semantics (CR, XER, rotates, shifts, multiply/divide, loads/stores, branches, SPRs, reservations, barriers) |
| [references/fpvmx.md](references/fpvmx.md) | FPU (FPSCR, rounding, NaN, conversions, estimates, single precision) and VMX (lanes, saturation, NJ, float ops, permutes, Cell-specific loads/stores) |
| [references/recomp.md](references/recomp.md) | PPU → x86-64: symexec, ppcx86, tiling, the recompiler register map, emitting code, host pitfalls |

## How xspe describes the PPU

| File | Contents |
|---|---|
| `src/isa/ppc/README.md` | the area's write-up and conventions: read it first |
| `src/isa/ppc/model.lisp`, `model/cell.lisp` | the PowerPC CPU model, chosen at build time (`XSPE_PPC_MODEL`, the PS3's `cell`): anything Cell-specific (estimate tables, fctiw's high word, lvlx/lvrx, cache line and reservation size, timebase) goes through `ppc-model-case` / `ppc-model-feature-case` / `ppc-model-value`, never a run-time test |
| `src/isa/ppc/state.lisp` | the `ppu` struct: the **HLE contract** (slots may be added at the end, never renamed) |
| `src/isa/ppc/util.lisp` | `defisa ppu`, `defppu`, MSB-0 helpers (`msb-bit`, `msb-field`, `ppc-mask`, `rotl32x`), `gpr`/`gpr0`/`fpr`/`vr`, CR/XER accessors, `update-cr0`, `rc-cr0`, `set-xer-ov`, `branch-to`, `raise` |
| `src/isa/ppc/alu.lisp` | integer arithmetic, logical, compare, trap, rotate, shift (`xo-finish`, `ra-finish`, `md6`) |
| `src/isa/ppc/branch.lisp` | b/bc/bclr/bcctr, CR logical, mcrf, mfocrf/mtocrf, mfspr/mtspr/mftb (`host-timebase`), `sc` → `lv2-syscall`, opcode 1 `hletrap` → `hle-trap`, sync and cache hints |
| `src/isa/ppc/ldst.lisp` | loads/stores of every width, update, indexed, byte-reversed, multiple, string, reservations, `dcbz`, FP loads/stores |
| `src/isa/ppc/sfp.lisp` | exact IEEE arithmetic on bit patterns (4 rounding modes, flags) |
| `src/isa/ppc/fpu.lisp` | scalar FP instructions and the FPSCR |
| `src/isa/ppc/vmx.lisp` | VMX integer and float lanes, VSCR, vector loads/stores incl. `lvlx`/`lvrx` |
| `src/isa/ppc/exec.lisp` | `ppu-execute`, `ppu-decode` (generated decision trees), `ppu-step`, `ppu-run` |
| `src/isa/ppc/asm.lisp` | compile-time assembler from the `:asm` specs, extended mnemonics |
| `src/core/isa.lisp` | `defisa`, `definsn`, `define-executor`, `define-decoder`, `isa-encode`, `isa-fields-of` |
| `src/core/bits.lisp` | `wrap`, `sext`, `bit-field`, `bit-at`, `b2i`, `rotl`, `rotr`, `bswap`, `clz`, `ctz`, `popcnt`, `ones`, `carry-out`, `add-overflow`, `saturate` |
| `src/core/vec.lisp`, `float.lisp`, `mem.lisp` | `v128`/`lane`/`vmap` (big-endian lanes, lane 0 most significant), float bit casts, `mem-read`/`mem-write` |

### Writing an instruction

```lisp
;; (defppu name (pieces) options body): a piece is a string or (value width),
;; so extended opcodes stay in the manuals' decimal
(defppu add ((31 6) "rt:5 ra:5 rb:5 oe:1" (266 9) "rc:1") (:asm "add" rt ra rb) (:doc "Add")
  (let ((a (gpr ra)) (b (gpr rb)))
    (xo-finish (wrap 64 (+ a b)) (add-overflow 64 a b))))

(defppu addi ((14 6) "rt:5 ra:5 si:16") (:asm "addi" rt ra si) (:doc "Add Immediate")
  (setf (gpr rt) (wrap 64 (+ (gpr0 ra) (sext 16 si)))))
```

Conventions (from `src/isa/ppc/README.md`):

* One `defppu` per instruction; **Rc, OE, LK, AA are fields**, not separate
  instructions. The assembler maps the suffixes `.`, `o`, `l`, `a`. An instruction whose Rc
  bit is fixed (`andi.`, `stwcx.`) has the dot in its name.
* The body binds `cpu` (the `ppu` struct), `insn` and every field as an unsigned
  integer of its width. The semantics function is `PPU/NAME`.
* **npc.** `ppu-step` sets `npc = pc + 4`, executes, then `pc = npc`; only a taken
  branch writes npc (`branch-to`); link forms set LR = pc + 4.
* **Exceptions are not delivered**: an instruction sets `(ppu-exc cpu)` with `raise`
  (`+exc-trap+`, `+exc-illegal+`, `+exc-spr+`); pc stays on it; the caller decides.
* **Undefined results are fixed**: divide by zero/overflow → 0; `mulhw` high word = sign
  extension; `mfocrf` unselected fields 0; `fctiw`/`mffs` high word 0. Write down any
  new choice in the file's header comment and the README.
* Integers are exact CL integers: wrap register results explicitly (`wrap 64`); an
  unwrapped value that overflows traps at run time in the lowered C, as safe CL would.
* `sc` calls `(lv2-syscall cpu)` and opcode 1 calls `(hle-trap cpu index)`, both defined
  by `src/sys/ps3/lv2`. The PPU tests stub `lv2-syscall` in `tests/isa/ppc/harness.lisp`.

### Testing

Tests are assembled programs run through `ppu-step` by `ctil --eval`, printed, and
compared with `tests/golden/<test>.out`:

```lisp
(let ((cpu (run-prog '((lis 3 #x7FFF) (ori 3 3 #xFFFF) (addo. 6 3 3)))))
  (show-gprs cpu 3 6) (show-cr-xer cpu))
```

Operands are in assembler order (`(lwz 3 8 1)` is `lwz r3,8(r1)`); labels are symbols.
Add cases to `tests/isa/ppc/int.lisp`, `flow.lisp`, `fpu.lisp`, `vmx.lisp` or `decode.lisp`.
The golden files record what the description computed when they were accepted, not
what the hardware does: check the architecture yourself before accepting new output
(hand-computed values in a comment, or a cross-check with the manual's pseudocode or a
real PS3 trace), and review `git diff tests/golden`. A golden or ECL match only proves
ctil evaluates and lowers the description faithfully, not that the description is right.

```sh
cd ~/lisp-ps3 && cmake --build build && \
  ctest --test-dir build -R 'ppu_|lower_ppu|isel_ppu|x86_' --output-on-failure
```

`lower_ppu` compiles the whole description to C (`-Wall -Wextra -Werror`) and compares
its output with `tests/golden/lower_ppu.out`. Run the full `ctest --test-dir build` before declaring done, and only one build
at a time on fbsd-srv.

## Pitfalls checklist

When a game misbehaves and the PPU is suspected, check these first (each is detailed in
the references):

1. CR0 of word-sized record forms compares the **64-bit** result (`add.` of two
   `0x7FFFFFFF` is positive, not negative).
2. `rlwinm` with `mb > me`, `rlwimi` insert masks, `rldic*` 6-bit split fields
   (`sh5`, `mb5` stored in the low bit of the field).
3. Shift counts: `slw`/`srw`/`sraw` use 6 bits (≥ 32 gives 0 or sign fill), `sld`/`srd`/
   `srad` use 7 bits; `sraw`/`srad` set CA only when the source is negative and 1-bits
   were shifted out.
4. `subfc`/`subfe` carry is "no borrow" (CA = 1 when rb ≥ ra unsigned for `subfc`).
5. `stwcx.`/`stdcx.` must fail after any intervening store to the granule by another
   thread or by an SPU/DMA; CR0 = 00 EQ SO.
6. FPU single ops: round once to single; `fmadds` is fused. `frsp` of an out-of-range
   value; `fctiw[z]` saturation and NaN → `0x80000000`.
7. VMX float with NJ = 1 flushes denormals in and out; `vmaddfp` is fused (compilers
   emit `vmaddfp` with a −0.0 addend as a plain multiply); `vrefp`/`vrsqrtefp` are
   estimates, and games depend on them being close, not exact.
8. Big-endian lane numbering in the core (`lane 0` most significant) vs. x86's
   little-endian lanes.
9. `mftb` frequency and monotonicity: timing loops divide by 79.8 MHz.
10. VSCR on thread start: `ppu-thread-setup-cpu` (`src/sys/ps3/lv2/thread.lisp`) starts new
    threads with NJ = 1 (`vscr` = `#x10000`), as RPCS3 does, but `ldr-boot` leaves the
    primary thread's `vscr` at 0 (NJ = 0). Worth aligning once the real value is confirmed.

## State of main and work elsewhere

* Main (2026-11-30) runs many PPU threads under a deterministic scheduler
  (`src/sys/ps3/lv2/sched.lisp`, `thread.lisp`): one `ppu` struct per thread slot, slices of
  10000 instructions, the two best ready threads alternating like the Cell's two hardware
  threads. Reservations and guest memory are not shared across host threads yet (all
  threads run on one host thread), so `lwarx`/`stwcx.` and barriers are trivially atomic
  today; the HLE README lists what host threads would need.
* `~/lisp-ps3-emit` (branch `emit-x86`): the recompiler that writes real x86-64 bytes
  (new area `src/rec`, uncommitted), `src/core/native.lisp` (`slot-offset`,
  `entry-address`), and isel changes. The register map in
  [references/recomp.md](references/recomp.md) is the user's decision for it.

## When unsure

State it. Cell-specific estimate tables (`fres`, `frsqrte`, `vrefp`, `vrsqrtefp`,
`vexptefp`, `vlogefp`) and initial VSCR/FPSCR values are known open questions (see the
README's TODO); do not invent bit-exact values.
