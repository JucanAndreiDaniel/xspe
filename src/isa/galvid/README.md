# src/isa/galvid: Galaxian-class arcade board picture

The 224 x 256 portrait picture of the Galaxian-class arcade board (package `:isa.galvid`), described as layers and sprites (`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/galaxian`.

## Files

| File | Role |
|---|---|
| `files.cmake` | Load order for `XSPE_GALVID` |
| `package.lisp` | `:isa.galvid` package and exports |
| `picture.lisp` | `DEFLAYERS` description: scrolling starfield, column-scrolled tilemap, 8 sprites, 8 bullets |
