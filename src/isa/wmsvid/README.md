# src/isa/wmsvid: Williams 6809 arcade board picture

The 304 x 256 4-bpp column-major bitmap picture of the Williams 1st-generation MC6809 arcade board (package `:isa.wmsvid`), described via `DEFLAYERS` (`src/core/layers.lisp`). The machine is `src/sys/williams`.

## Files

| File | Role |
|---|---|
| `files.cmake` | Load order for `XSPE_WMSVID` |
| `package.lisp` | `:isa.wmsvid` package and exports |
| `screen.lisp` | `DEFLAYERS` description: 304 x 256 4-bpp column-major bitmap, 16-entry palette |
