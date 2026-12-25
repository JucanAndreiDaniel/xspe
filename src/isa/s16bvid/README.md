<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/s16bvid: System 16B Video Picture

The 320x224 picture of the System 16B video hardware (package `:isa.s16bvid`), described as dual 64x32 scrolling tilemap planes and 128 variable-size sprites (`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/segas16`; its memory map, default pattern init and 15-bit palette decoding are there.

| File | Role |
|---|---|
| `files.cmake` | Area file list |
| `package.lisp` | `:isa.s16bvid` package and exports |
| `picture.lisp` | `deflayers picture`: dual 64x32 8x8 4-bpp scrolling tilemap planes and 128 hardware sprites over a 2048-colour palette |

From the description come the instructions of a pixel (`defisa picture`), the registers of a line and the search for the line's sprites (`DEFINE-LAYER-ROWS`, `src/lib/layerrows.lisp`). The processor's code (`picture-step`) and the graph that a graphics chip runs come from the same instructions.
