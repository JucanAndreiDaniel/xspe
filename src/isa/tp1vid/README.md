<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/tp1vid: Toaplan 1 Video Picture

The 320x240 picture of the Toaplan 1 arcade board (package `:isa.tp1vid`), described as four scrolling tilemap layers and 128 16x16 sprites (`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/toaplan1`; its memory map, scroll registers and palette RAM are there.

| File | Role |
|---|---|
| `files.cmake` | Area file list |
| `package.lisp` | `:isa.tp1vid` package and exports |
| `picture.lisp` | `deflayers picture`: four 64x64 8x8 4-bpp scrolling tilemaps and 128 16x16 4-bpp sprites over a 1024-colour palette |

From the description come the instructions of a pixel (`defisa picture`), the registers of a line and the search for the line's sprites (`DEFINE-LAYER-ROWS`, `src/lib/layerrows.lisp`). The processor's code (`picture-step`) and the graph that a graphics chip runs come from the same instructions.
