# Denise (OCS bitplane picture)

The OCS Denise video chip's picture (`picture.lisp`) declared with `core:deflayers` (`src/core/layers.lisp`):

| File | Role |
|---|---|
| `package.lisp` | `:isa.denise` package exporting `picture`, `make-picture`, `picture-step` |
| `picture.lisp` | `deflayers picture`: 320x256, up to 5 bitplanes out of 1 MiB Chip RAM, 32 colours |

`sys.amiga` (`src/sys/amiga/custom.lisp`) binds Chip RAM, per-line bitplane pointers and palette entries with
`lib:define-layer-rows`; both the processor's picture and the graphics chip's graph (`core::denise-picture-nodes`)
come from the same description.
