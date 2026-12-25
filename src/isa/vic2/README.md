# src/isa/vic2: the picture of the MOS 6569 VIC-II

The picture of the C64 MOS 6569 VIC-II video controller (package `:isa.vic2`), described as layers and sprites
(`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/c64`.

| File | Contents |
| --- | --- |
| `package.lisp` | `:isa.vic2` package and exports |
| `files.cmake` | Area file list (`XSPE_VIC2`) |
| `pixel.lisp` | `(deflayers picture ...)`: 384 x 272 display with border, Standard/Multicolour Text and Bitmap modes, and 8 hardware sprites |

`deflayers` makes the instructions of a line's program from it: the border backdrop, the active 320 x 200 background layer,
the 8 hardware sprites (24 x 21 with X/Y expansion and hires/multicolour), and the 16-colour lookup. The processor's code
(`picture-step`) and the graph that a graphics chip runs (`core::vic2-picture-nodes`, `XSPE_MACHINE_PIXELS vic2:picture`)
come from the same description; `define-layer-rows` in `src/sys/c64/vic.lisp` binds the VIC-II's 16 KiB view, Color RAM,
registers, and palette.
