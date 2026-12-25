<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/vdlvid: 3DO VDL RGB555 scanout picture

The 320 x 240 picture of the 3DO Video Display List (VDL) scanout (package `:isa.vdlvid`), described as pixel instructions (`DEFISA`, `src/core/grvpixel.lisp`). The machine is `src/sys/threedo`.

## Files

| File | Role |
|---|---|
| `files.cmake` | Load order for `XSPE_VDLVID` |
| `package.lisp` | `:isa.vdlvid` package and exports |
| `pixel.lisp` | `defisa screen`: background fill, linear 16-bit big-endian RGB555, and two-row interleaved LRFORM through the 32-entry 24-bit CLUT |

From the same instruction bodies come the processor executor (`screen-step`) and the graphics chip graph (`DEFINE-PIXEL-NODES` via `XSPE_MACHINE_PIXELS vdlvid:screen`).
