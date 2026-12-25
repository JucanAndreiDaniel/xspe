# src/isa/pacvid: Namco Z80 arcade board picture

The 224 x 288 portrait picture of the Namco Z80 arcade board (package `:isa.pacvid`), described as layers and sprites (`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/pacman`.

## Files

| File | Role |
|---|---|
| `files.cmake` | Load order for `XSPE_PACVID` |
| `package.lisp` | `:isa.pacvid` package and exports |
| `picture.lisp` | `DEFLAYERS` description: 28 x 36 8 x 8 tilemap, 8 16 x 16 sprites, 256-entry colour table |
