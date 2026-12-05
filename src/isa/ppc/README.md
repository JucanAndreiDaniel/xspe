# src/isa/ppc: the PowerPC (64-bit + VMX), as the Cell's PPU and other models

Package `ISA.PPC`. One description of the PowerPC for every machine that
has one: what Book I-III leave to the implementation belongs to a CPU
model chosen at build time (`XSPE_PPC_MODEL`; the PS3 sets `cell`). The ISA
and its state keep the name `ppu`.

| File | Contents |
|---|---|
| `model/cell.lisp` | the Cell PPU, a core `defmodel` of the ISA `ppu` (docs/norm.md, topic 9): big-endian; features `:estimate-tables`, `:fctiw-sext`, `:vmx-left-right`; 128-byte cache line and reservation granule; 79.8 MHz timebase |
| `model/ppc64le.lisp` | a generic 64-bit little-endian PowerPC (POWER8 and later): no Cell features; 128-byte line and granule, 512 MHz timebase; VMX lanes still numbered big-endian |
| `state.lisp` | the `ppu` struct (HLE contract; slots added at the end only) and its `defregs ppu` (docs/norm.md): the files GPR, FPR, VR, the CR with its fields (`crf` the eight 4-bit fields, `crb` the 32 bits in the manual's MSB-0 numbering, `lt gt eq so` of CR0), XER (`so ov ca count`), LR, CTR, FPSCR, VSCR (`sat nj`), VRSAVE |
| `util.lisp` | `defisa ppu`, `defppu`, MSB-0 helpers (`msb-bit`, `msb-field`, `ppc-mask`, `rotl32x`), the CR and XER conveniences over core's `reg-field` (`cr-bit`, `cr-field`, `xer-ca` ..., `set-xer-ov`), CR0 updates, `defexceptions ppu` and `defcontrol ppu`; `gpr`, `fpr`, `vr` stay as deprecated aliases for code outside an instruction |
| `alu.lisp` | fixed-point arithmetic, logical, compare, trap, rotate, shift |
| `branch.lisp` | b/bc/bclr/bcctr, CR logical, mcrf, mfocrf/mtocrf, mfspr/mtspr/mftb (time base `defhost`), sc, sync and cache hints |
| `ldst.lisp` | integer loads/stores (all widths, update, indexed, byte-reversed, multiple, string), reservations, dcbz, FP loads/stores |
| `fpu.lisp` | scalar FP instructions and the FPSCR, on core's IEEE primitives (docs/float.md) |
| `vmx.lisp` | VMX integer and float lanes, VSCR, vector loads/stores |
| `exec.lisp` | `ppu-execute`, `ppu-decode`, `ppu-step`, `ppu-run` |
| `asm.lisp` | compile-time assembler from the `:asm` specs, extended mnemonics |

Tests: `tests/isa/ppc/*.lisp` (assembled programs run through `ppu-step`, ctil's
output against `tests/golden/`; ECL under `XSPE_ECL_ORACLE`).

## Conventions

* **Registers** are core's forms inside an instruction (`(reg gpr ra)`,
  `(reg0 gpr ra)`, `(set-reg fpr frt v)`, `(reg cr)`, `(reg-field xer ca)`):
  the ISA is in scope there. A function outside one (a test) wraps its
  body in `(with-isa (ppu) ...)`.

* **64-bit mode.** Results, CR0 and branch targets are 64-bit; effective
  addresses are 64-bit (`ea`) and memory takes them modulo 2^32.
* **Byte order** is the model's (`defmem ppu :order (model-value
  :endian)`, docs/norm.md topic 8): `mem`/`set-mem` read and write in it,
  instruction fetches too; byte-reversed accesses are `(bswap n (mem n
  a))` in either. The Cell is big-endian; `ppc64le` little-endian
  (`tests/isa/ppc/bytes.lisp` runs one program under both).
* **npc.** `ppu-step` sets `npc = pc + 4` (`step-begin`), executes, then
  `pc = npc` (`step-end`). Only a taken branch writes npc (core's
  `branch-to`, relative targets `pc-rel`). Link forms set LR to pc + 4
  (`link-address`).
* **Exceptions.** Not delivered: an instruction raises a kind (core's
  `raise`: `:trap`, `:illegal`, `:privileged` for an unknown SPR), which
  sets `(ppu-exc cpu)` to its code (`+exc-trap+`, `+exc-illegal+`,
  `+exc-spr+`); pc stays at it, the caller decides and clears it.
* **Rc / OE / LK / AA** are fields of a single `definsn`; the assembler maps
  the suffixes `.`, `o`, `l`, `a`. Instructions with a fixed Rc bit
  (`andi.`, `stwcx.`) carry the dot in their name.
* **Undefined results** are core's `(undefined w)` (any value; the
  reference gives 0), or on the cell model what a PS3 gives, cited
  ([PS3AUTO]; `cell-choice` in util.lisp, `model-choice`): divide by zero
  -> 0, `divd`'s overflow -> 0, `divw`/`divwu`'s high word 0,
  `mulhw`/`mulhwu`'s the sign/zero extension, `fctiw`'s the sign extension
  (`:fctiw-sext`). Undefined on every model: `divw`'s overflow, `mfocrf`'s
  other bits, `mffs`'s high word. Two are fixed choices nobody has seen on
  a PS3: element loads leave the other elements unchanged, and `stfs` of a
  double below the single range stores a zero of its sign.
* **Reservations** hold address and value; a store conditional succeeds if
  the model's reservation granule (the Cell's 128 bytes) matches and
  memory still holds the value.
* **CPU models.** Everything model-specific goes through core's model
  forms (`model-case`, `feature-case`, `model-value`; an instruction of
  one model only takes `(:feature ...)`), so the generated C holds only
  the selected model's code. A new model is a file `model/<name>.lisp`
  with its `(defmodel name :family ppc :isa ppu ...)` (gekko and broadway
  would add paired singles under `(model-case ((:gekko :broadway) ...))`);
  tests: `tests/isa/ppc/model.lisp`.
* **Floats** are core's IEEE primitives (`fadd`, `ffma`, `fcvt`, `fflags`
  ..., docs/float.md) with PowerPC's rules written around them: NaN
  results, the VX* kinds, FR, single precision through round to odd.
* **FPSCR** is exact with exceptions disabled: VX*, OX, UX (tiny before
  rounding and inexact), ZX, XX, FR, FI, FPRF, FX/VX/FEX summaries; NaN
  results per Book I (first NaN of A, B, C, quieted). An hle build computes
  the values only (docs/design.md, the HLE row): what an arithmetic
  instruction, a conversion or a compare records there is left out
  (`fp-flags`), the bits stay as mtfsf, mtfsfi, mtfsb0, mtfsb1 and mcrfs
  put them, and RN and the enables are state in every build. Rc = 1 then
  copies those bits as they stand (`ppu_fpu_hle`, `ppu_fpsum_hle`).
* **The float arithmetic is macros** over an instruction's operands, not
  functions, so that instruction selection reads what the instruction
  writes as one expression of the core primitives (symexec reads no
  function of this package).
* **VMX floats**: round to nearest, no flags, NJ flushes denormal operands
  and results to zero of the same sign (`fdaz`, `fftz`), NaN = first NaN of
  vA, vB, vC quieted, invalid -> 0x7FC00000. SAT is sticky in VSCR.
* **Assembler**: `(ppu-assemble program org)` / `(ppu-load-program program
  org)`; labels are symbols, branch operands labels or byte displacements,
  operands in assembler order (`(lwz 3 8 1)` is `lwz r3,8(r1)`).

## TODO

* FP with exceptions enabled (no FRT update, scaled results, interrupts),
  NI mode.
* `vrefp`, `vrsqrtefp`: the Cell's estimate values (now correctly rounded;
  a model feature once known); `vexptefp`, `vlogefp`. (`fres` and
  `frsqrte` give the Cell's estimates under `:estimate-tables`.)
* The timebase frequency is the model's (`:timebase-hz`), but the unix
  resolute's `host-timebase` counts at the Cell's 79.8 MHz; a second model
  needs the frequency passed to the host. `mftb` reads `ppu-timebase`, the
  host's unless a system defines it again (LV2: its virtual clock's).
* Privileged instructions (`mfmsr`, `rfid`, `mtmsr`, SLB/TLB), `eciwx`/`ecowx`.
* `mcrxr` (not in 64-bit PowerISA) and other SPRs (CTRL, PIR, ...) as needed by
  the HLE.
