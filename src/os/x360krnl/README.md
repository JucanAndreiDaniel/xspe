<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/x360krnl: the Xbox 360's kernel and XAM

Package `:os.x360krnl` (`:cl :core :lib :isa.ppc`). The guest is a 64-bit PowerPC title. The layer names no board: the
board gives the guest's clock, the display, the pad and the physical memory as hooks
([src/os/README.md](../README.md)). No firmware is read or needed.

| File | Contents |
| --- | --- |
| `package.lisp`, `consts.lisp` | the package, the libraries, status codes and the addresses of the thunks and data |
| `svc.lisp` | every implemented `xboxkrnl.exe` and `xam.xex` call, declared once with `defsvc-decl` |
| `mm.lisp` | the virtual heap and the physical pool |
| `hle.lisp` | the board's hooks, the thunks, the exported data, `defxboxkrnl`, the calls and the dispatch |

A board defines `x360-phys-translate` and the `x360-hw-*` functions of `hle.lisp`. It loads them after this layer
(`set(XSPE_MACHINE_OS x360krnl)`). The Xbox 360 does this in [src/sys/x360](../../sys/x360/README.md), `krnlhw.lisp`.

The XEX2 and ELF64 loader is in the Xbox 360's directory (`loader.lisp`).
