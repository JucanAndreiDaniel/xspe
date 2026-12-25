<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/isa/huc6261: the picture of the HuC6261 VCE and dual HuC6270 VDCs

The picture of the HuC6261 VCE priority compositor over dual HuC6270 VDCs (package `:isa.huc6261`), described as layers
and sprites (`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/pcfx`; its registers, DMA and interrupts are
there.

| File | Role |
|---|---|
| `files.cmake` | Area file list |
| `package.lisp` | `:isa.huc6261` package and exports |
| `picture.lisp` | `deflayers picture`: VDC-A/VDC-B backgrounds and 64-sprite tables composited by HuC6261 priority |

From the description come the instructions of a pixel (`defisa picture`), the registers of a line and the search for the
line's sprites (`DEFINE-LAYER-ROWS`, `src/lib/layerrows.lisp`). The processor's code (`picture-step`) and the graph that a
graphics chip runs come from the same instructions.
