<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/m6800: Motorola MC6800 / MC6801 / MC6803

The Motorola MC6800 / MC6801 / MC6803 8/16-bit big-endian microprocessor family (`package :isa.m6800`).

## Layout

| File | Role |
|---|---|
| `files.cmake` | Area file list (`XSPE_M6800`) |
| `package.lisp` | `:isa.m6800` package and exports |
| `state.lisp` | `m6800` struct (`A`, `B`, `X`, `SP`, `CC`, `PC`, interrupt lines, `WAI`), `defisa`, `defregs`, `defcontrol`, `defmem` |
| `bus.lisp` | 16-bit big-endian `m6800-bus` (`m6800-bus-read8` / `m6800-bus-write8`, redefined by machines) |
| `alu.lisp` | Pre-write/post-decrement `SP` stack (`PUSH`/`PULL`/`TSX`/`TXS`), 8/16-bit ALU & shift flags, `DAA`, `MUL`, `ASLD`/`LSRD`, branch conditions |
| `exec.lisp` | Full MC6800 + MC6801/MC6803/HD6303 opcode execution (`XGDX`, `SLP`, `SWI`/`WAI`/`RTI`), `NMI`/`IRQ`/`ICF`/`OCF`/`TOF`/`SCI`/`TRAP` vectors, `m6800-reset`, `m6800-step`, `m6800-run` |
| `sys.lisp` | MC6801/MC6803/HD6303 internal I/O register page (`#x0000..#x001F`), 16-bit Free-Running Counter/OCR/ICR timer, SCI, HD6303 `#xFFEE` TRAP, `m6800-reset-sys`, `m6800-step-sys`, `m6800-run-sys` |
| `asm.lisp` | Compile-time `m6800-assemble` helper |

## Tests

In `tests/isa/m6800/tests.cmake`:

- `m6800_sem`: evaluated unit tests covering 8-bit and 16-bit ALU & flags, `DAA`, `ABA`/`SBA`/`CBA`, `TAB`/`TBA`/`TAP`/`TPA`, `TSX`/`TXS`/`INS`/`DES`/`INX`/`DEX`, unsigned indexed addressing (`X + u8`), MC6801/MC6803 `LDD`/`STD`/`ADDD`/`SUBD`/`ASLD`/`LSRD`/`ABX`/`MUL`/`PSHX`/`PULX`/`JSR dir`/`BRN`, branches, `BSR`/`JSR`/`RTS`, `SWI`, `WAI`, `IRQ`, `OCF` and `NMI`.
- `lower_m6800`: C99-lowered execution test verifying instruction and interrupt semantics compiled through `ctil`.
