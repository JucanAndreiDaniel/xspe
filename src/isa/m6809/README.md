<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/m6809: Motorola MC6809

The Motorola MC6809 / MC6809E 8/16-bit big-endian microprocessor (`package :isa.m6809`).

## Layout

| File | Role |
|---|---|
| `files.cmake` | Area file list (`XSPE_M6809`) |
| `package.lisp` | `:isa.m6809` package and exports |
| `state.lisp` | `m6809` struct (`A`, `B`, `X`, `Y`, `U`, `S`, `DP`, `CC`, `PC`, interrupt lines), `defisa`, `defregs`, `defcontrol`, `defmem` |
| `bus.lisp` | 16-bit big-endian `m6809-bus` (`m6809-bus-read8` / `m6809-bus-write8`, redefined by machines) |
| `alu.lisp` | Stacks (`S`/`U`), full indexed postbyte decoder (5/8/16-bit offsets, auto-inc/dec, accumulator/PCR/indirect), ALU flags, `MUL`, `DAA`, `SEX`, `TFR`/`EXG`, branch conditions |
| `sys.lisp` | Interrupt/trap delivery (`NMI`/`FIRQ`/`IRQ`/`TRAP #xFFF0`), HD6309 `MD` native 14-byte vs MC6809 12-byte & fast `FIRQ` stack frames, `W`/`Q` accessors, `DIVD`/`DIVQ` with `DIV0` trap |
| `exec.lisp` | Page 1, Page 2 (`10h`, incl. HD6309 `PSHSW`/`PULSW`/`PSHUW`/`PULUW`), Page 3 (`11h`, incl. HD6309 `LDMD`/`BITMD`/`DIVD`/`DIVQ`) opcode execution, `SWI`/`SWI2`/`SWI3`, `CWAI`/`SYNC`/`RTI`, `m6809-reset`, `m6809-reset-sys`, `m6809-step`, `m6809-run` |
| `asm.lisp` | Compile-time `m6809-assemble` helper |

## Tests

In `tests/isa/m6809/tests.cmake`:

- `m6809_sem`: evaluated unit tests covering 8/16-bit ALU & flags, `MUL`, `DAA`, `SEX`, `ABX`, `TFR`/`EXG`, `LEAX`/`LEAY`, all indexed addressing modes (5/8/16-bit, auto-inc/dec, `PCR`, indirect), `PSHS`/`PULS`/`PSHU`/`PULU`, short/long branches, `BSR`/`LBSR`/`JSR`/`RTS`, `SWI`/`SWI2`/`SWI3`, `IRQ`/`FIRQ`/`NMI`, `CWAI` and `SYNC`.
- `lower_m6809`: C99-lowered execution test verifying the same instruction/interrupt semantics compiled through `ctil`.
