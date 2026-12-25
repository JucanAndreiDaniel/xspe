<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/dafbvid: Quadra 800 DAFB framebuffer picture

The 640 x 480 picture of the Quadra 800 DAFB video controller (package `:isa.dafbvid`), described as pixel instructions (`DEFISA`, `src/core/grvpixel.lisp`). The machine is `src/sys/mac/quadra800`.

## Files

| File | Role |
|---|---|
| `files.cmake` | Load order for `XSPE_DAFBVID` |
| `package.lisp` | `:isa.dafbvid` package and exports |
| `pixel.lisp` | `defisa screen`: blank, 1bpp monochrome, 8bpp CLUT, 16bpp big-endian RGB555, and 32bpp big-endian RGB |

From the same instruction bodies come the processor executor (`screen-step`) and the graphics chip graph (`DEFINE-PIXEL-NODES` via `XSPE_MACHINE_PIXELS dafbvid:screen`).
