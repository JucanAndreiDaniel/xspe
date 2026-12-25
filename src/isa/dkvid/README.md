# src/isa/dkvid: TKG4 arcade board picture

The 224 x 256 portrait picture of the TKG4 arcade board (package `:isa.dkvid`), described as layers and sprites (`DEFLAYERS`, `src/core/layers.lisp`). The machine is `src/sys/dkong`.

## Files

| File | Role |
|---|---|
| `files.cmake` | Load order for `XSPE_DKVID` |
| `package.lisp` | `:isa.dkvid` package and exports |
| `picture.lisp` | `DEFLAYERS` description: 28 x 32 8 x 8 tilemap, 128 16 x 16 sprites, 256-entry RGB PROM |
