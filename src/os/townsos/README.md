<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/townsos: Towns OS / Phar Lap and TBIOS

Package `:os.townsos` (`:cl :core :lib :isa.i386`). The guest is a flat 32-bit protected-mode IA-32 program. The
layer names no board: the board gives memory, console, screen and pads as hooks
([src/os/README.md](../README.md)). No firmware is read or needed.

| File | Contents |
| --- | --- |
| `package.lisp` | the package and where the trap page is |
| `svc.lisp` | every implemented `INT 21h` and `INT 90h` service, declared once with `defsvc-decl`; the `INT 21h` numbers and error codes are [`src/os/dos`](../dos/README.md)'s |
| `hle.lisp` | the board's hooks, the GDT and IDT, `deftowns-int`, the services and the dispatch |

A board defines the `towns-hw-*` functions of `hle.lisp`. It loads them after this layer
(`set(XSPE_MACHINE_OS townsos)`). The FM Towns does this in [src/sys/towns](../../sys/towns/README.md),
`doshw.lisp`.

The `.EXP` and ELF32 loader is in the FM Towns' directory (`loader.lisp`).
