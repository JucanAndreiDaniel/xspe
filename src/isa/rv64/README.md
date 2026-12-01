# src/isa/rv64: RISC-V RV64 (a skeleton)

Package `ISA.RV64`. This is the worked example of [docs/isa.md](../../../docs/isa.md),
"Adding an ISA". It is small and real. It is not a complete RISC-V.

* **Encodings:** every RV64G encoding (I, M, A, F, D, Zicsr, Zifencei: 156
  instructions) is generated from riscv-opcodes [RVOPC] by `tools/rvgen`
  into `gen/opcodes.lisp`, which is committed.
* **Semantics:** written from the unprivileged manual [RVUNPRIV], for ten
  RV64I instructions so far: `addi add sub and or xor sll ld sd bne`.
  Every other encoding decodes as illegal.
* **Both roles from the one description.** As a guest it has an executor,
  a decoder, a step function, a run loop and an assembler. As a host it has
  run-time encoders, plus isel tiles in `src/isel/rv64.lisp`. The identity
  pair `src/isel/rv64rv64.lisp` covers each guest instruction with host
  tiles and checks each covering on random inputs.
* **Missing for a complete host:** a cost model (`cost/`), a recompiler
  layer (`src/rec`) and pairs with the PS3's guests. `-DXSPE_HOST=rv64`
  configures, warns about each of these, and does not build the emulator
  binary.

| File | What |
|---|---|
| `package.lisp` | `ISA.RV64` and its exports |
| `state.lisp` | `defisa rv64` (32-bit words, little-endian), the `rv64` struct (`x`, `pc`, `npc`, `exc`), and docs/norm.md's declarations: `defregs rv64` (x0 hard-wired: core's `reg`/`set-reg`), `defexceptions rv64` (`:illegal`), `defcontrol rv64` (core's `branch-to`, `pc-rel`), `defmem rv64` (little-endian, `mem`/`set-mem`; `rv-load`/`rv-store` for code outside an instruction); `i-imm`, `s-imm`, `b-imm` |
| `model/rv64i.lisp` | the model RV64I, a core `defmodel` whose features are its extensions (`:i`); `XSPE_RV64_MODEL` picks the build's |
| `defrv.lisp` | `defrvenc` (the generated table), `(defrv name ...)`: `definsn` with the generated encoding and `(:feature ext)` (the model must have the extension) |
| `gen/opcodes.lisp` | the encodings (generated, do not edit) |
| `rv64i.lisp` | the semantics, each quoting the manual |
| `exec.lisp` | `rv64-execute`, `rv64-decode`, `rv64-fetch`, `rv64-step`, `rv64-run` |
| `enc.lisp` | `(rv64-enc/<name> field...)` (fields MSB first), `rv64-emit32` |
| `asm.lisp` | `rv64-assemble`, `rv64-load-program` (compile time) |

Fields keep riscv-opcodes' names (`rd rs1 rs2 imm12 imm12hi imm12lo
bimm12hi bimm12lo ...`).

## Adding instructions

1. Check that the encoding is in `gen/opcodes.lisp`. If its extension is
   missing, add it to `XSPE_RVGEN_ARGS` in `tools/rvgen/CMakeLists.txt` and
   regenerate (below).
2. Write `(defrv name (:asm "mnemonic" operand...) (:doc "...") body)` in the
   extension's file (`rv64i.lisp`, `rv64m.lisp` ...), quoting [RVUNPRIV].
   Load the file in `files.cmake` before `exec.lisp`.
3. Add sample values to `tests/isa/rv64/sem.lisp` and an LLVM word to
   `tests/isa/rv64/enc.lisp`. If the instruction writes one register, or
   memory and nothing else, `isel_rv64` covers and verifies it without
   further changes.

## Regenerating

```sh
CPM_SOURCE_CACHE=$HOME/.cache/cpm cmake -S . -B build -DXSPE_REGEN=ON
cmake --build build --target rv64-regen && git diff src/isa/rv64/gen
```

The test `rv64_regen` (REGEN mode only) requires the committed file to match
a fresh run.
