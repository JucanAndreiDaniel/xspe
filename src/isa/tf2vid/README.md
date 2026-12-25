<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/tf2vid: Taito F2 Video Picture

The 320x224 picture of the Taito F2 TC0100SCN and TC0200OBJ chips (package `:isa.tf2vid`), described as three tilemap layers and 256 16x16 sprites (`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/taitof2`; its memory map, control registers and palette RAM are there.

| File | Role |
|---|---|
| `files.cmake` | Area file list |
| `package.lisp` | `:isa.tf2vid` package and exports |
| `picture.lisp` | `deflayers picture`: TC0100SCN BG0/BG1/FG0 tilemaps and 256 TC0200OBJ 16x16 sprites over a 4096-colour palette |

From the description come the instructions of a pixel (`defisa picture`), the registers of a line and the search for the line's sprites (`DEFINE-LAYER-ROWS`, `src/lib/layerrows.lisp`). The processor's code (`picture-step`) and the graph that a graphics chip runs come from the same instructions.
