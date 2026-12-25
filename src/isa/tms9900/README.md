<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/tms9900: Texas Instruments TMS9900 / TMS9995 / TMS99000

The Texas Instruments TMS9900 / TMS9995 / TMS99000 16-bit big-endian memory-to-memory workspace-register microprocessor family (`package :isa.tms9900`), with TIM99610 (SN74LS610) memory mapper and Macrostore support.

## Layout

| File | Role |
|---|---|
| `files.cmake` | Area file list (`XSPE_TMS9900`) |
| `package.lisp` | `:isa.tms9900` package and exports |
| `state.lisp` | `tms9900` struct (`WP`, `PC`, `ST` with TMS9995/99000 `P`/`M`/`W`/`OVIE` bits, `IDLE`, 16-level IRQ mask, Decrementer, Macrostore, TIM99610 2x16 map registers), `defisa`, `defregs`, `defcontrol`, `defmem` |
| `bus.lisp` | 8/16-bit big-endian memory, 24-bit physical memory (`tms9900-phys-*`), 64 KiB Macrostore (`*tms9900-macrostore*`), and 4096-bit CRU serial I/O callbacks |
| `mmu.lisp` | TIM99610 (SN74LS610) 2-file × 16-page 4 KiB memory mapper (16-bit VA -> 24-bit PA with write-protect/valid checks and `LDS`/`LDD` cross-map-file override), TMS99000 User/Supervisor privilege enforcement (`ST.P`, CRU privilege) |
| `exec.lisp` | Complete Formats I–IX decoder/executor plus TMS9995/99000 `LST`/`LWP`/`BIND`/`DIVS`/`MPYS`/`LDS`/`LDD`, workspace-in-RAM addressing, `BLWP`/`RTWP`/`XOP`/`X`, CRU `SBO`/`SBZ`/`TB`/`LDCR`/`STCR`, legacy `tms9900-step`/`tms9900-run` |
| `sys.lisp` | Full 16-level priority interrupt controller (Levels 0..15), TMS9995 Decrementer (Level 3), Level 2 MID/Privilege/Overflow/Mapper traps, TMS99000 Macrostore entry/exit (`#x0800`), `tms9900-reset-sys`, `tms9900-step-sys`, `tms9900-run-sys` |
| `asm.lisp` | Compile-time `tms9900-assemble` helper |

## Tests

In `tests/isa/tms9900/tests.cmake`:

- `tms9900_sem`: evaluated unit tests covering workspace-in-RAM registers (`WP + 2*r`), all addressing modes including auto-increment, byte & word ALU + parity/carry/overflow flags, `MPY`/`DIV` (including overflow), `SRA`/`SRL`/`SLA`/`SRC` (including R0 dynamic count), `BL`/`BLWP`/`RTWP`/`XOP`, CRU `SBO`/`SBZ`/`TB`/`LDCR`/`STCR`, and priority interrupts.
- `lower_tms9900`: C99-lowered execution test verifying the same TMS9900 instruction and context-switch semantics compiled through `ctil`.
