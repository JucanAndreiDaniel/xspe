<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/symbian: Symbian OS 6.1 (EKA1)

Package `:os.symbian` (`:cl :core :lib :isa.a32`). The guest is an ARM program with the AAPCS. The layer names no
board: the board gives the screen, keypad, audio and clock as hooks ([src/os/README.md](../README.md)). No firmware
is read or needed.

| File | Contents |
| --- | --- |
| `package.lisp` | the package and where the call thunks are |
| `svc.lisp` | every implemented executive call, declared once with `defsvc-decl` |
| `hle.lisp` | the board's hooks, the chunk allocator, `defexec`, the calls and the SWI dispatch |

The SWI numbers are this description's, not EKA1's ordinals. A number with no declaration answers 0.

A board defines the `symbian-hw-*` functions of `hle.lisp`. It loads them after this layer
(`set(XSPE_MACHINE_OS symbian)`). The N-Gage does this in [src/sys/ngage](../../sys/ngage/README.md), `symbhw.lisp`.

The E32 and ELF32 loader is in the N-Gage's directory (`loader.lisp`).
