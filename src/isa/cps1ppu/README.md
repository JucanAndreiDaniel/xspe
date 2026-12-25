<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/cps1ppu: the picture of the CPS-A/B PPU

The picture of the CPS-A/B arcade PPU (package `:isa.cps1ppu`), described as layers and sprites (`DEFLAYERS`,
`src/core/layers.lisp`). The machine is `src/sys/cps1`; its registers, memory map and interrupts are there.

| File | Role |
|---|---|
| `files.cmake` | Area file list |
| `package.lisp` | `:isa.cps1ppu` package and exports |
| `picture.lisp` | `deflayers picture`: Scroll1 (8x8), Scroll2 (16x16), Scroll3 (32x32) and 256 multi-tile OBJ sprites |

From the description come the instructions of a pixel (`defisa picture`), the registers of a line and the search for the
line's sprites (`DEFINE-LAYER-ROWS`, `src/lib/layerrows.lisp`). The processor's code (`picture-step`) and the graph that a
graphics chip runs come from the same instructions.
