# Signetics 2637 UVI (tile, UDG and 4-sprite picture)

The Signetics 2637 UVI picture (`picture.lisp`) declared with `core:deflayers` (`src/core/layers.lisp`):

| File | Role |
|---|---|
| `package.lisp` | `:isa.s2637` package exporting `picture`, `make-picture`, `picture-step` |
| `picture.lisp` | `deflayers picture`: 128x208, 8 colours, 16x13/26 tile/UDG grid and 4 hardware sprites |

`sys.arcadia` (`src/sys/arcadia/uvi.lisp`) binds UVI RAM (plus the 256-byte built-in font) and control registers
with `lib:define-layer-rows`.
