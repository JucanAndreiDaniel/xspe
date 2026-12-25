# Xilinx/AMD MicroBlaze (`src/isa/microblaze`)

## Index

* [Architecture and models](#architecture-and-models)
* [Encoding generation (`tools/isagen/microblaze.lisp`)](#encoding-generation-toolsisagenmicroblazelisp)
* [Files](#files)
* [Tests](#tests)

## Architecture and models

`ISA.MICROBLAZE` models the Xilinx/AMD MicroBlaze 32-bit RISC soft processor
architecture (`[MBREF]`), covering all 146 canonical 32-bit instruction
encodings across integer arithmetic, reverse subtraction with carry,
signed/unsigned compare, logical ops, pattern compare (`pcmpbf`, `pcmpeq`,
`pcmpne`, `clz`), barrel shifts and bitfield extract/insert (`bsefi`, `bsifi`),
1-bit shifts, byte/halfword swaps, 32x32 multiply (low and high signed,
unsigned, and signed-by-unsigned), integer divide, 16-bit `imm` prefix latch,
loads and stores (native, reversed-endian, extended-address, immediate, and
`lwx`/`swx` atomic LL/SC), MSR/SPR/FSL/barrier/cache ops, conditional and
unconditional branches (both with and without delay slot), software break and
delay-slot returns, and the 14 single-precision IEEE 754 FPU instructions.

Two endianness models are provided under `src/isa/microblaze/model/` (chosen
via `XSPE_MICROBLAZE_MODEL`, default `mbeb`):

| Model | Native byte order | Reversed ops (`l*r`/`s*r`) | Extensions |
|---|---|---|---|
| `mbeb` | Big-endian (`:be`) | Little-endian (`:le`) | `:base`, `:barrel`, `:mul`, `:div`, `:pcmp`, `:rev`, `:fpu` (146/146) |
| `mbel` | Little-endian (`:le`) | Big-endian (`:be`) | `:base`, `:barrel`, `:mul`, `:div`, `:pcmp`, `:rev`, `:fpu`, `:little-endian` (146/146) |

## Encoding generation (`tools/isagen/microblaze.lisp`)

`src/isa/microblaze/gen/opcodes.lisp` is generated, never hand-edited.
`tools/isagen/microblaze.lisp` parses QEMU's `target/microblaze/insns.decode`
(`LGPL-2.1-or-later`, pinned in `cpmfile.json`, `[QEMU]`):

* The `zero` fast-path alias (`000000 00000 00000 00000 00000000000`) is
  omitted so `add` owns all `000000` encodings cleanly with no decoder overlap.
* The combined `wdic` group is split into canonical `wdc` and `wic` forms.
* Every instruction's bitmask and field layout are emitted directly from the
  decodetree file into `defmbenc` declarations.

To regenerate `gen/opcodes.lisp` and verify no drift:

```sh
cmake -B build -DXSPE_REGEN=ON -DXSPE_ENABLE_TESTING=ON
cmake --build build --target microblaze-regen
ctest --test-dir build -R microblaze_regen
```

## Files

| File | Role |
|---|---|
| `package.lisp` | `:isa.microblaze` package exports |
| `model/mbeb.lisp`, `model/mbel.lisp` | Big-endian and little-endian CPU models |
| `state.lisp` | `defisa`, `microblaze` state struct, MSR/SPR/MMU/stack/vector state, IMM latch, endian-aware loads/stores |
| `mmu.lisp` | 64-entry UTLB MMU, ZPR zone protection, stack protection (`SLR`/`SHR`), virtual memory accessors, `MFS`/`MTS` SPR table |
| `exc.lisp` | Hardware exception/interrupt/break vector dispatch (`C_BASE_VECTORS + #x00/#x08/#x10/#x18/#x20`), ESR/EAR/BTR updates, PVR init and `mb-reset` |
| `defmb.lisp` | `defmbenc` registry and `defmb` macro |
| `gen/opcodes.lisp` | Generated 146 canonical 32-bit encodings (`tools/isagen/microblaze.lisp`) |
| `alu.lisp` | 52 integer ALU, compare, logic, pattern, barrel-shift, bitfield, swap, multiply and divide instructions |
| `mem.lisp` | 38 `imm`, load/store (normal, reversed, extended, LL/SC, immediate), MSR/SPR, FSL, barrier and cache instructions |
| `flow.lisp` | 42 conditional/unconditional branches (with and without delay slot), break and return instructions |
| `fpu.lisp` | 14 IEEE 754 single-precision arithmetic, comparison, conversion and square-root instructions |
| `exec.lisp` | `mb-execute`, `mb-decode`, `mb-fetch`, `mb-reset-pc`, `mb-step`, `mb-run` |
| `enc.lisp` | Run-time encoders (`mb-enc/*`) and `mb-emit32` |
| `asm.lisp` | Compile-time assembler (`mb-assemble`, `mb-load-program`) with label resolution |
| `cost.lisp` | Instruction pricing under `core`'s `generic-cpu` model |
| `files.cmake` | Model selection (`XSPE_MICROBLAZE_MODEL`) and file list |

## Tests

`tests/isa/microblaze/tests.cmake` registers:

* `microblaze_enc` — 146/146 generated encodings defined, hand-checked bit patterns, and full 146-instruction encoder-to-decoder round-trip
* `microblaze_sem` — ALU/carry chains, `imm` 32-bit prefix lifecycle, `cmp`/`cmpu`, barrel shifts & `bsefi`/`bsifi`, `pcmp*`/`clz`, `mul*`/`idiv*`, swaps, loads/stores/reverse/LL-SC, MSR/SPR/FSL, delay vs non-delay branches, `brlid`/`rtsd`, `brk`/`rtbd`, illegal opcode
* `microblaze_fpu` — all 14 single-precision FPU instructions, operand order (`rB - rA`, `rB / rA`, `rB <op> rA`), NaN handling and `FSR` flag accrual
* `microblaze_prog` / `lower_microblaze` — assembled program (32-bit `imm` constant, delay-slot loop, `brlid`/`rtsd` call, barrel shift, multiply, FP accumulate) verified identically in `ctil --eval` and lowered C99
* `microblaze_el` — little-endian model (`mbel`) native and reversed-endian memory verification
* `microblaze_cost` — 146/146 instructions priced under `generic-cpu`
* `microblaze_regen` (with `-DXSPE_REGEN=ON`) — checks `gen/opcodes.lisp` matches `tools/isagen/microblaze.lisp`
