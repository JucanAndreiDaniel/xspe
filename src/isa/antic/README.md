# ANTIC / GTIA (display-list picture)

The ANTIC/GTIA scanline picture (`picture.lisp`) declared with `core:deflayers` (`src/core/layers.lisp`):

| File | Role |
|---|---|
| `package.lisp` | `:isa.antic` package exporting `picture`, `make-picture`, `picture-step` |
| `picture.lisp` | `deflayers picture`: 320x192, 128 GTIA colours, Modes 2, D/E, F and blank lines |

`sys.atari800` (`src/sys/atari800/antic.lisp`) walks the Display List per scanline and binds 64 KiB RAM and per-line
mode/scan/colour registers with `lib:define-layer-rows`.
