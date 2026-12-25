# src/isa/townsvid: the picture of the FM Towns Marty

The picture of the FM Towns Marty graphics hardware (package `:isa.townsvid`), described as layers and sprites
(`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/towns`.

| File | Contents |
| --- | --- |
| `package.lisp` | `:isa.townsvid` package and exports |
| `files.cmake` | Area file list (`XSPE_TOWNSVID`) |
| `pixel.lisp` | `(deflayers picture ...)`: 320 x 240 two-layer VRAM compositor (4bpp, 8bpp, 15-bit GRB555, programmable priority) and 16 x 16 sprites (indexed 4bpp + GRB555 colour tables and direct 15-bit GRB555) |

`deflayers` generates the processor's pixel executor (`picture-step`) and the graphics chip's graph
(`core::townsvid-picture-nodes`, `XSPE_MACHINE_PIXELS townsvid:picture`); `define-layer-rows` in
`src/sys/towns/video.lisp` binds the 512 KiB VRAM, 128 KiB Sprite RAM, video/sprite registers, and palette/GRB555 table.
