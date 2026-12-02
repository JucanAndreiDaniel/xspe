---
name: xspe-isa
description: "Add an ISA or an instruction to xspe, as a guest or a host, in the normalized vocabulary of core. It covers the directory and package, the encodings from a specification, the semantics, the checks of the semantics, and the host parts. Use it when you add or change a definsn, a state, a register file or an ISA."
---

# Add an ISA or an instruction

`docs/isa.md` is the full procedure, with `src/isa/rv64` as its example. `docs/norm.md` gives the vocabulary. Read
the `README.md` of the ISA first. This skill holds the steps that sessions get wrong.

## Rules that the maintainers enforce

- One description for each ISA. Guest and host are roles of a build, not two copies.
- Write the semantics in the forms of core (`docs/lisp.md`, "The core vocabulary"). One meaning has one form, so
  that the matcher can find it on the host too. Do not shadow a symbol of core in the ISA package.
- Use the normalized forms (`docs/norm.md`):
  - registers and flags: `defregs`, `reg`, `reg0`, `set-reg`, `reg-field`, `set-reg-field`. A flag is a field of a
    register, not a global.
  - exceptions: `defexceptions` and `raise`. An instruction does not deliver an exception. The caller decides.
  - control flow: `defcontrol`, `branch-to`, `pc-rel`, `link-address`.
  - memory: `defmem` with the byte order and the address width of the ISA, `mem`, `set-mem`.
  - models: `defmodel`, `model-case`, `feature-case`, `model-value`. Never a test at run time.
  - lanes: `lane-le`, `set-lane-le`, `vlanes-le` (lane 0 is least significant), or the `-be` forms. Do not use the
    old `lane`.
  - undefined results: `undefined`, `undefined-behavior` or `model-choice`, with the choice in the file header.
- Bit numbers in core are LSB-0. An MSB-0 ISA (PowerPC, SPU) converts in its own helpers. Its encoding strings
  still list the word MSB first.
- Wrap each register result at its width (`wrap 64`). An exact result that does not fit traps in the C.
- A flag is a write of its own. Write it only where the manual writes it. `symexec` drops a flag that nothing reads.
- Do not add a high-level form to core for one ISA (no `AddWithCarry`, no `DecodeBitMasks`). Write a helper or a
  macro in the ISA. Move a helper to core only when a second ISA needs the same meaning (`docs/norm.md`, topic 7).
- Cite each manual in `docs/refs.md` with an exact version, and give the key in the file that uses it.

## Steps for a new ISA

1. Make `src/isa/<isa>/` with `package.lisp` (`ISA.<NAME>`, uses `CL` and `CORE`), `files.cmake` (load order,
   `package.lisp` first), `state.lisp` and `README.md`. Each file starts with `;;;; name.lisp - one line` and the
   SPDX line. File names have 8 characters at most where possible.
2. Get the encodings from a machine-readable source where one exists (`docs/isa.md` gives the
   procedure for a generator). Pin the input in `cpmfile.json`, write `tools/<x>gen/` in C99, commit `gen/`, and add a
   `<isa>_regen` test. For an ISA in Sail, use the `xspe-sail` skill.
3. Write `defisa` (`:width`, `:endian`, `:state`) and the state, then the semantics. Put `define-executor` and
   `define-decoder` after all the semantics (`exec.lisp`).
4. Write an assembler from the `:asm` specs, for the tests.
5. Add the tests in `tests/isa/<isa>/tests.cmake` (below).
6. Add one line to `docs/design.md` ("Layout"), one row to `docs/lisp.md` ("Packages"), and the references to
   `docs/refs.md`.

`src/files.cmake` finds the ISA by itself. It sets `XSPE_<ISA>` to the files, and the tests of each ISA run in each
build. Only the ISAs of the build go into the binary.

## Steps for one instruction

1. Read the manual entry and the stub or the generated encoding. Quote the manual in a comment where the meaning
   is not obvious.
2. Write the body with the macros of the ISA (`defppu`, `defa64`, `defa64w` and the others). Check each field width
   and each sign extension against the encoding.
3. Add the cases of the instruction to the semantics test. Include the edge cases:
   - the zero register, an overflow, a shift by 0 and by the width.
   - the sign of an immediate, the byte order, an undefined encoding.
4. Run the tests of the ISA and of the pairs that load it (`isel_`, `rec_`). A new instruction can change the
   coverings of a pair.

## Check the semantics

A golden file only records what ctil computed. Get the expected values from a source that is independent of your
description:

| Source | Example |
| --- | --- |
| an independent assembler for the words | `llvm-mc --triple=... -show-encoding` (`[LLVMMC]` in `docs/refs.md`) |
| values from the manual, computed by hand | `tests/isa/rv64/sem.lisp`, `tests/isa/a64/sem.lisp` |
| an emulator in user mode | `qemu-aarch64 -cpu cortex-a57` (`a64_qemu`) |
| a second decoder from another source | PCSX2's tables for the R5900 (`mips_eeenc`) |
| real hardware | `ps3autotests` (`auto_*`), the GPU tests |

Each ISA starts with these tests:

- `<isa>_enc`: the words against the independent assembler, and random round trips.
- `<isa>_sem`: each instruction on manual values.
- `<isa>_prog` and `lower_<isa>`: a program evaluated and lowered, with the same output.
- `<isa>_regen`: the committed `gen/` against a new run of the generator.

Run the ECL oracle one time on a new ISA.

## As a host

A host needs more than a guest (`docs/isa.md`, "As a host"):

- encoders from the same encodings, tested against an independent assembler.
- a host layer `src/isel/<host>.lisp`: tiles made from the semantics of the host, never by hand.
- a cost model (`src/isa/<host>/cost/<model>.lisp` with `:role :cpu`), or `cost.lisp` that prices the forms with the
  generic model of core.
- the recompiler parts in `src/rec/`, and a pair (the `xspe-isel` skill).

Configure then gives no `XSPE_HOST=<isa> is incomplete` line.

## Traps

- An unread field or a field that overlaps another one in a generated encoding is usually a generator bug. Fix the
  generator, not `gen/`.
- A `case` on a field must cover the reserved values. A reserved value is an undefined encoding, not a fall through.
- A helper that another area defines again (a machine hook) needs `(declaim (notinline ...))` in its own file.
- A change to `state.lisp` of the PPU changes the HLE contract. Add slots at the end only.
