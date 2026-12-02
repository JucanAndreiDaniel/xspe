<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# SM86: NVIDIA Ampere shaders

The Switch 2's GPU runs SM86 shaders: 128-bit instruction words, one warp
of 32 lanes here. See [docs/a64-from-sail.md](../../../docs/a64-from-sail.md).
A scaffold so far: no semantics are written.

| File | Contents |
|---|---|
| `state.lisp` | `defisa sm86` (128-bit words), one warp: R0-R254 and RZ and P0-P6 and PT a lane, UR0-UR62 and URZ and UP0-UP6 a warp, constant buffers, shared and local memory; where the warp width is used |
| `defsm.lisp` | `defsm86enc` (a generated encoding) and `defsm86` (semantics on it) |
| `gen/enc.lisp` | 355 encodings: each opcode, and each ALU instruction's forms (`-rr -ri -rc -ir -cr -ur -ru`, the kinds of b and c), from ScarletNX's Sail and `sm86.decode` (`tools/sailscaf`, `tools/sailscaf/sm86.names`) |
| `gen/stubs.lisp` | not loaded: each form's Sail as a comment and a `(todo)` body |
| `exec.lisp` | the executor, the decoder, one warp's step with the guard predicate |

Sources ([SCARLETNX], [NAK], docs/refs.md): ScarletNX `src/nx/gpu/shader/sail/sm86.sail`, `sm86.decode` (its
encodings are Mesa NAK's, MIT, and CuAssembler's records), and the
operand decode of `sm86_decode.c`. The Sail describes ScarletNX's
translator, not the hardware.

## The normalized vocabulary

As SM53's: `defregs` (`gpr` and `ugpr` with RZ and URZ as zero
registers, `pr` and `upr` the predicates as one register each, PT and UPT
bit 7, always 1; `pred`, `set-pred`, `upred` and `set-upred` are SM86's own
macros over them), `defexceptions`, `defcontrol` (16-byte
instructions), `defmem` (little-endian). The candidates:

| Helper | Meaning |
|---|---|
| the slot macros `sm86-ur`, `sm86-up` | a register file that the warp shares, reached from a lane: `defregs` has no key for a file outside the state |
