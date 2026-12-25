<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/huc6270: the picture of the HuC6270 VDC

The picture of the HuC6270 VDC and HuC6260 VCE (package `:isa.huc6270`), described as layers and sprites (`DEFLAYERS`,
`src/core/layers.lisp`). The machine is `src/sys/pce`; its registers, VRAM/SATB DMA and interrupts are there.

| File | Role |
|---|---|
| `files.cmake` | Area file list |
| `package.lisp` | `:isa.huc6270` package and exports |
| `picture.lisp` | `deflayers picture`: 8x8 4-bpp planar background map and 64 SATB sprites over 512 colours |

From the description come the instructions of a pixel (`defisa picture`), the registers of a line and the search for the
line's sprites (`DEFINE-LAYER-ROWS`, `src/lib/layerrows.lisp`). The processor's code (`picture-step`) and the graph that a
graphics chip runs come from the same instructions.
