<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/lspc2: the picture of the LSPC2 video processor

The picture of the LSPC2 video processor (package `:isa.lspc2`), described as layers and sprites (`DEFLAYERS`,
`src/core/layers.lisp`). The machine is `src/sys/neogeo`; its registers, VRAM/palette banks and interrupts are there.

| File | Role |
|---|---|
| `files.cmake` | Area file list |
| `package.lisp` | `:isa.lspc2` package and exports |
| `picture.lisp` | `deflayers picture`: 380 sticky 16-wide sprites (up to 96/line) and the 40x28 8x8 fix layer |

From the description come the instructions of a pixel (`defisa picture`), the registers of a line and the search for the
line's sprites (`DEFINE-LAYER-ROWS`, `src/lib/layerrows.lisp`). The processor's code (`picture-step`) and the graph that a
graphics chip runs come from the same instructions.
