# src/isa/gs: the PS2's Graphics Synthesizer, described as an ISA

The GS is driven by 64-bit writes to its general registers (through the
GIF's packets) and by the EE's accesses to its privileged registers. Its
instructions are those register writes, as the RSX's are method writes
(`src/isa/rsx`). Package `ISA.GS` (uses `CL` and `CORE`).

| File | Role |
|---|---|
| `package.lisp` | the package and its exports |
| `state.lisp` | the machine (`gsm`): 4 MiB local memory, registers, the vertex queue, transfers, the CLUT, counters; `gs-reset`; the PSM codes |
| `lmem.lisp` | local memory: pages, blocks, columns; `gs-addr32/16/8/4`, `gs-read-pixel`, `gs-write-pixel`, `gs-color32` |
| `regs.lisp` | `defgsreg`: every general register's address(es), fields and semantics; `gs-write`, generated from the table |
| `draw.lisp` | the vertex kick, primitives, the reference rasterizer and pixel pipeline, the CLUT load |
| `xfer.lisp` | transfers: host to local (HWREG), local to host, local to local |
| `gif.lisp` | GIF packets: GIFtags, PACKED, REGLIST, IMAGE (`gif-qword`) |
| `priv.lisp` | privileged registers (PMODE ... BGCOLOR, CSR, IMR, SIGLBLID), VSYNC, the interrupt, the picture the display circuits read |

## The register form

```lisp
(defgsreg TEST (#x47 #x48) ((ate 0 1) (atst 1 3) (alpha-ref 4 8) (afail 12 2) ...)
  "Pixel tests: alpha, destination alpha, depth"
  (let ((gfx (gsm-gfx g)))
    (setf (gs alpha-test enable) ate (gs depth compare) (gs-ztst-compare ztst) ...)))
```

A register has one address, or two for the drawing contexts' pairs
(`_1`, `_2`: `ctx` is bound to 0 or 1); its fields are `(name lsb size)`
and are bound in the body, with `g` the GS and `value` the 64 bits. The
value is stored in `(gsm-reg g address)` before the body runs, so
`(greg NAME [ctx])` reads any register's last value (drawing decodes the
context's registers once per primitive, `gs-setup`). `gs-reg-name`,
`gs-reg-fields` and `gs-reg-addresses` give the table at compile time.

Where the abstract graphics state (`src/core/gfx.lisp`) has the concept,
the semantics say it there too: `PRIM` the topology, shading and blend
enable; `SCISSOR` the scissor; `TEST` the alpha test and depth compare;
`ZBUF` the depth write. The GS's own concepts (its blend equation `((A -
B) * C >> 7) + D`, the destination alpha test, the sprite primitive,
FBA, PABE, fog) are not in the abstract state yet: nothing consumes it
for the GS until its primitives are drawn through Vulkan (TODO; then
they are added there, in a marked section).

## Local memory (`lmem.lisp`)

512 pages of 8 KiB, 32 blocks of 256 bytes a page. A buffer starts at a
block and is a number of 64-pixel units wide; the pixel's block depends on
the format's page and block shape, its place in the block on the column
layout ([GSUM]). The block numbers and column layouts are written as bit
interleavings (bit i of the result from bit j of x or y) and were checked
against PCSX2's tables ([PCSX2] `pcsx2/GS/GSTables.cpp`) for every
position; the Z formats' block numbers are those xor `#x18`. PSMT8H /
PSMT4HL / PSMT4HH live in the top bits of a PSMCT32 word. Memory is
kept exact: transfers, reads back and drawing share it byte for byte.

## Drawing (`draw.lisp`)

The reference rasterizer: coverage at pixels' top-left corners in the
12.4 coordinates less XYOFFSET, top-left fill rule; sprites cover `[x0,
x1)` rounded up. The pixel pipeline: scissor, SCANMSK, texture (all
PSMs, CLAMP's four wrap modes, CLUT CSM1/CSM2, TEXA), the four texture
functions, nearest or (TEX1.MMAG) bilinear texels, fog, alpha test with
AFAIL, destination alpha test, depth test (Z32/24/16/16S), blending with
PABE, DIMX dithering on 16-bit buffers, COLCLAMP, FBA, FBMSK. Not yet:
minification by the LOD and mipmaps (MMAG's filter serves every size), AA1, the
hardware's exact texel and line rules.

## Tests

`gs_gs` (`tests/isa/gs/gs.lisp`): known addresses of each layout, every
format's page a permutation of its bytes, round trips of all 13 formats;
GIF PACKED, REGLIST and IMAGE packets; transfers each way; a sprite, two
triangles sharing an edge (each pixel drawn once, counted by additive
blending), a CLUT texture, alpha and depth tests; the display size and
pixel, VSYNC and IMR.
