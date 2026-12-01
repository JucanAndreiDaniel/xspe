<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# SM53: NVIDIA Maxwell shaders

The Switch's GPU (GM20B) runs SM53 shaders: 64-bit instruction words, one
warp of 32 lanes here (no textures yet). See
[docs/a64-from-sail.md](../../../docs/a64-from-sail.md) for how the
description is made.

| File | Contents |
|---|---|
| `state.lisp` | `defisa sm53` (64-bit words), one warp: R0-R254 and RZ, P0-P6 and PT, CC and local memory a lane, the constant buffers and shared memory a warp, the operand macros of the R, C and I forms; where the warp width is used |
| `defsm.lisp` | `defsm53enc` (a generated encoding) and `defsm53` (semantics on it) |
| `gen/enc.lisp` | every form's encoding, from ScarletNX's Sail and `sm53.decode` (`tools/sailscaf`, `tools/sailscaf/sm53.names`, target `sm53-regen`) |
| `gen/stubs.lisp` | not loaded, committed: each form's Sail as a comment and a `(todo)` body, to copy into the semantics |
| `int.lisp` | IADD, IADD32I, IADD3, LOP, LOP32I, LOP3, MOV, MOV32I, SEL, ISETP, ISET, IMNMX, SHL, SHR, BFE, BFI, ISCADD, ISCADD32I, POPC, FLO (60 forms with LDST's) |
| `ldst.lisp` | LDG, STG, LDS, STS, LDL, STL, LDC |
| `exec.lisp` | the executor, the decoder, one warp's step with the mask and the guard predicate |

Field names are the manual's where it has them (`rd`, `ra`, `rb`,
`cbuf-bank`, `cbuf-offset`, `imm`, `imm-sign`, `pred`, `pred-not`), else
the Sail's comment's word (`cc`, `x`, `avg`, `lut`), else the place (`b47`
one bit, `f48w2` two bits from 48). A field the Sail does not read but the
translator's C does is added by the names file (`+LDG 45:1 e`).

Sources: ScarletNX `src/nx/gpu/shader/sail/*.sail`, `sm53.decode` (its
encodings are Eden's `maxwell.inc`, GPL-2.0-or-later), and the translator
functions the Sail calls (`emit_int.c`, `registers.c`, `emit_memory.c`).
The Sail describes ScarletNX's translator, not the hardware: where they
can differ, a body says so (IADD's carry in of 2).

## The normalized vocabulary

The description uses docs/norm.md's forms: `defregs` (`gpr` with RZ as
its zero register, `pr`, and `cc` as a flags register with the fields
`zf sf cf of`), `defexceptions` (`:illegal`), `defcontrol` (8-byte
instructions, a branch from the next one), `defmem` (little-endian,
64-bit addresses), and in the bodies `reg`, `set-reg`, `reg-field`,
`set-reg-fields`, `mem`, `set-mem`, `raise`, `bitrev`, `bit-field`.

Helpers with no core form yet, the candidates:

| Helper | Meaning | Where |
|---|---|---|
| `pred`, `set-pred` | a register that reads 1 and drops writes (PT): a `defregs` key, as `:zero` is for 0 | state.lisp |
| `not32` | the 32-bit complement, `(wrap 32 (lognot x))` | int.lisp |
| `umin` | the smaller of two integers | int.lisp |
| `bits-s` | a field of a run-time width, sign extended: `sext` takes a constant width | int.lisp |
| `bits-insert` | `(dpb v (byte w p) x)` with a run-time width, which ctil lowers only with a constant one | int.lisp |
| `subword-get`, `subword-put` | the byte or halfword of a word that a byte address picks | ldst.lisp |

The ISA's own helpers (their meaning is Maxwell's): `int-add`,
`int-compare`, `combine`, `cc-logic`, `lut3`, `half3`, `size-words`,
`pred-neg`, `cbuf`, `shared-word`, `local-word`, `b-reg`, `b-cbuf`,
`b-imm`, `ldg-address`, `shared-address`.
