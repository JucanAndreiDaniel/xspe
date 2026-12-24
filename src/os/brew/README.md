<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/brew: BREW

Package `:os.brew` (`:cl :core :lib :isa.a32`). The guest is an ARM program with the AAPCS. The layer names no board:
the board gives the memory, display, audio and clock as hooks ([src/os/README.md](../README.md)). No firmware is read
or needed.

| File | Contents |
| --- | --- |
| `package.lisp` | the package, where the interfaces are and their class ids |
| `svc.lisp` | every implemented method, declared once with `defsvc-decl` |
| `hle.lisp` | the board's hooks, the vtables, the heap, `defmethod-brew`, the methods and the SWI dispatch |

The SWI numbers are this description's, not BREW's. A number with no declaration answers -1.

A board defines the `brew-hw-*` functions of `hle.lisp`. It loads them after this layer
(`set(XSPE_MACHINE_OS brew)`). The Zeebo does this in [src/sys/zeebo](../../sys/zeebo/README.md), `brewhw.lisp`.

The `.MOD` and ELF32 loader is in the Zeebo's directory (`loader.lisp`).
