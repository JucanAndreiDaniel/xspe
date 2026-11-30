<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# SM53: NVIDIA Maxwell shaders

The Switch's GPU (GM20B) runs SM53 shaders: 64-bit instruction words, one
thread's view here (no warp, no textures yet). See
[docs/a64-from-sail.md](../../../docs/a64-from-sail.md) for how the
description is made.

| File | Contents |
|---|---|
| `state.lisp` | `defisa sm53` (64-bit words), R0-R254 and RZ, P0-P6 and PT, CC, the constant buffers, the operand macros of the R, C and I forms |
| `defsm.lisp` | `defsm53enc` (a generated encoding) and `defsm53` (semantics on it) |
| `gen/enc.lisp` | every form's encoding, from ScarletNX's Sail and `sm53.decode` (`tools/sailscaf`, target `sm53-regen`) |
| `gen/stubs.lisp` | not loaded: each form's Sail as a comment and a `(todo)` body, to copy into the semantics |
| `int.lisp` | IADD (R, C, I), LOP (R, C, I), MOV32I |
| `ldst.lisp` | LDG, STG |
| `exec.lisp` | the executor, the decoder, one thread's step with the guard predicate |

Fields are named by the bits the Sail reads (`b47` one bit, `f48w2` two
bits from 48), or by the operand the Sail names (`rd`, `ra`, `rb`, `cbo`,
`cbb`, `imm19`, `ineg`, `pg`, `pgn`). A bit the Sail does not read stays
`.`, and a body reads it with `(bit-at insn n)` (LDG's `.E` at 45).

Sources: ScarletNX `src/nx/gpu/shader/sail/*.sail`, `sm53.decode` (its
encodings are Eden's `maxwell.inc`, GPL-2.0-or-later), and the translator
functions the Sail calls (`emit_int.c`, `registers.c`, `emit_memory.c`).
The Sail describes ScarletNX's translator, not the hardware: where they
can differ, a body says so (IADD's carry in of 2).
