---
name: xspe-sail
description: "Get the encodings of an ISA from the Sail with tools/sailscaf (A64, A32, SM53, SM86). Then write its stubs as semantics in the normalized vocabulary. Use it when you regenerate gen/enc.lisp from the Sail, or add roots or field names. Use it also when you write a body from a stub of gen/stubs.lisp."
---

# An ISA from the Sail

`docs/a64-from-sail.md` and `docs/a32-from-sail.md` give the design. `tools/sailscaf` makes scaffolds, not
semantics:

- `src/isa/<isa>/gen/enc.lisp`: one encoding for each root, committed and regenerated. This is data.
- `src/isa/<isa>/gen/stubs.lisp`: one stub for each encoding, with the Sail as a comment and `(todo)` as the body.
  The build does not load it.

A person writes each body by hand, from its stub, in the forms of core. Do not translate the Sail mechanically. A
mechanical body gives calls that isel cannot see, or large inlined bodies that it cannot match.

## The inputs and the targets

| ISA | Input | Target | Needs |
| --- | --- | --- | --- |
| A64 | ScarletNX `src/common/cpu/aarch64/sail/a64.sail`, `nx.sail`, `a64.roots` | `a64-regen` | `XSPE_SCARLETNX_DIR` |
| SM53 | ScarletNX `src/nx/gpu/shader/sail/*.sail`, `sm53.decode`, `sm53.roots` | `sm53-regen` | `XSPE_SCARLETNX_DIR` |
| SM86 | ScarletNX `src/nx/gpu/shader/sail/sm86.sail`, `sm86.decode`, `sm86.roots` | `sm86-regen` | `XSPE_SCARLETNX_DIR` |
| A32, T32, T16 | sail-arm `arm-v9.4-a/src/instrs32.sail`, through the `--extract` of ScarletNX's `tools/sailgen` | `a32-regen` | `XSPE_SAIL_ARM_DIR`, `XSPE_SAILGEN` |

The xspe side of each input is in `tools/sailscaf/`: `a64.roots` (more roots, B and BL), `a32.roots`, and the names
files `a64.names`, `sm53.names`, `sm86.names`.

```sh
cmake -S . -B build -G Ninja -DXSPE_REGEN=ON -DXSPE_SCARLETNX_DIR=<a ScarletNX checkout>
cmake --build build --target a64-regen
git diff --stat src/isa/a64/gen
```

- CMake builds `sailscaf` only with `-DXSPE_REGEN=ON`. Without `XSPE_SCARLETNX_DIR`, the targets do not exist.
- Nothing pins the ScarletNX checkout. The description goes its own way after the scaffold. When a regen changes
  `gen/enc.lisp`, write the new ScarletNX commit in the `[SCARLETNX]` entry of `docs/refs.md`.
- sailscaf writes `gen/stubs.lisp` only when the file is not there. To get new stubs, move the old file away first,
  and keep the bodies that people wrote.
- `tools/sailscaf/parse.c` and `sailgen.h` are the front end of ScarletNX's `tools/sailgen`, unchanged. Change them
  in ScarletNX first, then copy them again. `support.c` holds the four helpers of its `main.c`.

## Read the output

- An encoding string has the fixed bits, then the guard predicate (`pred:3 pred-not:1` on the GPUs), then the
  fields. A field that overlaps a field that sailscaf placed first stays unnamed. The stub then reads it with
  `(bit-field insn lo n)`.
- A64 fixes its size fields: `sf`, `size` and `Q` give separate instructions (`-32`, `-64`), so that each body has
  one width. `defa64w` writes one body for the two widths.
- A field with no good name: add a line to the names file. Use the names of the manual at
  `scarletnx.github.io/manual` (Rd, Ra, Rb, imm), with `-` in place of `.`. A line `+KEY lo:n name` adds a field
  that the Sail does not read.
- A function of the Sail with no body (a `val`) is a primitive. The stub lists the primitives that each encoding
  reaches.

## Write a stub as a body

1. Copy the stub from `gen/stubs.lisp` into the semantics file of its group (`int.lisp`, `ldst.lisp`). Add the file
   to `files.cmake` if it is new.
2. Write the body in the style of `src/isa/ppc/alu.lisp`. Use the macros of the ISA for operands and tails. Use the
   forms of core for the meaning (`wrap`, `sext`, `carry-out`, `add-overflow`, `b2i`, `mem`).
3. Map each Sail helper:

   | Sail | xspe |
   | --- | --- |
   | `X_read`, `X_write`, register 31 | `xreg` (31 is ZR), `xreg-sp` (31 is SP), `set-x`, `set-x-sp` (A64) |
   | `PSTATE.N` ... `V` | the fields of `nzcv`, written next to the result |
   | `AddWithCarry`, `ShiftReg`, `DecodeBitMasks` | a helper of the ISA (`shift-reg`, `logic-imm`), never a form of core |
   | `undefined`, `UNKNOWN` | the choice of ScarletNX (`nx.sail`: zeros), written in the file header |
   | a `val` with a primitive meaning (`Mem_read`) | the form of core (`mem`, `set-mem`) |

4. A primitive that core does not have (FP with FPCR, the exclusive monitor, f16, warp operations): do not invent a
   form in core. Leave the instruction as a stub. Add it to the table of needs in the README of the ISA and in
   `docs/a64-from-sail.md`. Ask the maintainer about a new form of core.
5. Remove the instruction from the "not yet" list of the README.

## Check the bodies

- Get the words from `llvm-mc` (`--triple=aarch64`, `armv8a`, `thumbv8a`), not from sailscaf. The encodings must
  agree with an encoder that is independent of the Sail.
- Compute the results by hand from the rules of the Arm ARM. Include the edge cases of the group:
  - a shift by 0 and by the width minus 1.
  - `INT_MIN / -1` and a division by 0.
  - NZCV after each conditional compare, and the limits of a branch offset.
- Run `a64_qemu` where `qemu-aarch64` is on the PATH. It runs one routine of each group in `qemu-aarch64 -cpu
  cortex-a57` and in the interpreter, and compares x0 to x28. On a host without qemu, the test skips. Say so in the
  PR.
- `a64_sem`, `a64_ldst`, `a64_sys`, `a64_prog`, `lower_a64`. For A32: `a32_sem`, `a32_prog`, `lower_a32`.
  For SM53: `sm53_sem`, `sm53_fp`, `sm53_prog`. For SM86: `sm86_enc`.

## License

The Sail of sail-arm is BSD-3-Clause-Clear (`[SAILARM]`). ScarletNX is GPL-3.0-or-later (`[SCARLETNX]`). The
encodings of `sm53.decode` come from Eden (GPL-2.0-or-later, `[EDEN]`), and those of `sm86.decode` from Mesa's NAK
(MIT, `[NAK]`). Each regenerated file names its generator and its input in its header.
