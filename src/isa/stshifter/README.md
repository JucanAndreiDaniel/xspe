# src/isa/stshifter: the picture of the ST Shifter

The picture of the ST Shifter (package `:isa.stshifter`), described as layers (`DEFLAYERS`,
`src/core/layers.lisp`). The machine is `src/sys/st`.

| File | Contents |
| --- | --- |
| `package.lisp` | `:isa.stshifter` package and exports |
| `files.cmake` | Area file list (`XSPE_STSHIFTER`) |
| `pixel.lisp` | `(deflayers picture ...)`: 640 x 400 display decoding Mode 0 (320 x 200 x 16, 4 interleaved planes), Mode 1 (640 x 200 x 4, 2 planes), and Mode 2 (640 x 400 mono) |

Each active scanline latches its 80 big-endian 16-bit DMA words into `dma`; `deflayers` generates the processor's pixel
executor (`picture-step`) and the graphics chip's graph (`core::stshifter-picture-nodes`, `XSPE_MACHINE_PIXELS stshifter:picture`).
`define-layer-rows` in `src/sys/st/shifter.lisp` binds `dma`, the resolution/polarity registers, and the 9-bit colour palette.
