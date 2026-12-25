<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/cavevid: CAVE 1st-Generation Video Picture

The 320x240 picture of the CAVE 1st-Generation board (package `:isa.cavevid`), described as a scrolling tilemap layer and 256 16x16 sprites (`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/cave`; its memory map, registers and palette RAM are there.

| File | Role |
|---|---|
| `files.cmake` | Area file list |
| `package.lisp` | `:isa.cavevid` package and exports |
| `picture.lisp` | `deflayers picture`: one 64x64 8x8 4-bpp scrolling tilemap and 256 16x16 4-bpp sprites over a 16384-colour palette |

From the description come the instructions of a pixel (`defisa picture`), the registers of a line and the search for the line's sprites (`DEFINE-LAYER-ROWS`, `src/lib/layerrows.lisp`). The processor's code (`picture-step`) and the graph that a graphics chip runs come from the same instructions.
