# Intel 8244 / 8245 VDC (grid, characters and sprites)

The Intel 8244/8245 VDC picture (`picture.lisp`) declared with `core:deflayers` (`src/core/layers.lisp`):

| File | Role |
|---|---|
| `package.lisp` | `:isa.i8244` package exporting `picture`, `make-picture`, `picture-step` |
| `picture.lisp` | `deflayers picture`: 160x200, 16 colours, programmable grid, 12 foreground characters and 4 sprites |

`sys.odyssey2` (`src/sys/odyssey2/vdc.lisp`) binds the 256-byte VDC register/pattern memory and internal 8x8 glyph
ROM with `lib:define-layer-rows`.
