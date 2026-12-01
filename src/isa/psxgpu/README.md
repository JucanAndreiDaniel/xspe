# src/isa/psxgpu: the PS1's GPU, described as an ISA

The PlayStation's GPU (CXD8514Q/CXD8561Q) takes 32-bit words on two ports:
GP0 (1F801810h), rendering and VRAM transfer commands of 1 to 12 words, and
GP1 (1F801814h), one-word display control commands ([PSXSPX] "Graphics
Processing Unit (GPU)"). Both command sets are described as ISAs with the
kit's `defisa`/`definsn` (`src/core/isa.lisp`), their semantics as effects
on the **abstract graphics state** (`src/core/gfx.lisp`) where it has the
concept, and on the GPU's own 1 MiB VRAM.

Package `ISA.PSXGPU` (uses `CL` and `CORE`). Pair name: `psxgpu`.

| File | Role |
|---|---|
| `package.lisp` | the package and its exports |
| `state.lisp` | the machine (`gpu`): VRAM, GPUSTAT, the command FIFO, transfers, the display registers; `gpu-status`, the display's size and format, `display-rgb`, `gpu-vram-hash` |
| `defgpu.lisp` | `defisa gp0`, `defgp0` (a command's first-word encoding and the number of words it takes), the generated `gp0-words` |
| `raster.lisp` | the reference rasterizer: triangles, lines, rectangles, fills, copies, pixel by pixel into VRAM |
| `gp0.lisp` | the GP0 commands, `gp0-execute`, the GP0 port (`gp0-write`, polylines, CPU-to-VRAM data), GPUREAD (`gpu-read`) |
| `gp1.lisp` | `defisa gp1`, the GP1 commands, `gpu-reset`, `gp1-write` |

## The command form

```lisp
(defgp0 polygon "001 iip:1 vtx:1 tme:1 abe:1 tge:1 color:24"
    (:words (+ 1 (* (if (= vtx 1) 4 3) (+ 1 tme)) (* iip (if (= vtx 1) 3 2))))
  (:doc "GP0(20h-3Fh) Render Polygon ...")
  ...)                                   ; (word i): parameter word i, CPU the GPU, GFX its state

(defgp0 draw-mode "11100001 .......... flip:2 tbx2:1 dfe:1 dtd:1 tpf:2 abr:2 tby:1 tbx:4" ()
  (gpu-set-texpage cpu insn) ...)        ; GP0(E1h): the abstract state's raster2d group and blend 0
```

The encoding is the first word's (MSB first, as every ISA's); `:words` is
a form over its fields. `gp0-write` collects that many words and runs the
command (`gp0-execute`, a decision tree like a CPU's decoder). Words
that match no encoding are the NOPs of "GP0(04h..1Eh,E0h,E7h..EFh)".
Polylines (after their first vertex) and CPU-to-VRAM data stream in two
modes of the port: each vertex draws a segment until the 5xxx5xxxh
terminator; each data word stores two pixels.

## The abstract graphics state

The drawing environment lives in the core's abstract graphics state, so
that a presenter (Vulkan) can match it as it matches the RSX's:

| PS1 | Abstract state |
|---|---|
| drawing area (E3h, E4h) | `scissor 0` (inclusive corners to x, y, width, height) |
| semi-transparency (E1h bits 5-6) | `blend 0` (0 B/2+F/2: constant 0.5 both; 1 B+F; 2 B-F: reverse subtract; 3 B+F/4: constant 0.25) and `raster2d semi-mode` |
| drawing offset (E5h) | `raster2d offset-x`, `offset-y` |
| dither, mask set/check, texture page and depth, texture window, drawing to the display area, texture disable | `raster2d ...` |
| the primitive's topology | `primitive topology` (triangle list, line list/strip, quad list for rectangles) |

`raster2d` is the group added to `src/core/gfx.lisp` for a 2D rasterizer
drawing into its own frame buffer; it is a binding group (a presenter holds
it per draw, no pipeline does).

## The reference rasterizer (`raster.lisp`)

Every drawing command draws at once into VRAM, by the rules of [PSXSPX]
"GPU Render Polygon/Line/Rectangle Commands" and "GPU Rendering
Attributes": top-left fill (right and bottom edges excluded), no draw past
1023x511 extents, quads as triangles 1-2-3 and 2-3-4, nearest texels
through the texture window and the 4/8-bit CLUT or 15-bit direct, texel
0000h transparent, modulation texel x colour / 128, the 4x4 dither matrix
on shaded and modulated pixels, the four semi-transparency modes on 5-bit
channels (textured pixels only with bit 15), the mask bits, lines with
both ends. Colours and texture coordinates are interpolated over the
triangle's plane in 20.12 fixed point, as [XPS1EMU]'s gpu_raster.c does:
the two compare exactly (test `psxgpu_rastdiff`). The hardware's own
interpolator differs from both in the last bit at places (not modelled).

Fills ignore the drawing area, offset and mask; copies and CPU-to-VRAM
transfers honour the mask bits and wrap at VRAM's edges ("Wrapping",
"Masking for COPY Commands parameters"). xps1emu clips copies at the
edges and does not apply the mask bits to them: the differential test
avoids those cases.

## GPUSTAT and GP1

`gpu-stat` keeps GPUSTAT's stored bits; `gpu-status` adds the computed
ones: 26 (ready for a command) and 28 (ready for a DMA block) always set
between commands (commands complete at once), 27 while a VRAM-to-CPU
transfer has data, 25 by the DMA direction (GP1(04h)), 24 IRQ1 (GP0(1Fh)
to GP1(02h)). The machine adds 31 (odd line) and 13 (interlace field)
from its video timing (src/sys/ps1/bus.lisp). GP1(05h) counts a change of
the display start as a flip (`gpu-flips`). GP1(10h) answers 2-5 (texture
window, drawing area, offset) and 7 (version 2).

## Tests (`tests/isa/psxgpu`)

| Test | What |
|---|---|
| `psxgpu_cmd` | hand-made cases: transfers (wrapping, the download's packing), fills (masking, rounding), copies with the mask bits, GPUSTAT's bits, GP1(10h), display modes, IRQ1, the words of every command |
| `psxgpu_rastdiff`, `lower_psxgpu_rastdiff` | random command streams (every polygon, line and rectangle flag; environment commands; fills; copies) from `rastdiff.c`, run on xps1emu's GPU built on the host from `XSPE_XPS1EMU_DIR` and through `gp0-write`; all of VRAM compared at checkpoints. Larger runs: `rastdiff N SEED EVERY` (2000 commands over five seeds, a checkpoint after each, match) |

## Not described yet

The GPU's timing (commands take no time; GPUSTAT's busy bits are never
set), the texture cache (GP0(01h) does nothing, so self-modifying textures
show at once), interlaced drawing (GP1(08h) bit 5 does not skip lines),
24-bit drawing, the v2 GPU's 2 MiB VRAM and texture flips, PS1 texel
formats as `texfmt.lisp` codes (the texture page is in `raster2d`), and
a Vulkan rasterization of the primitives (the presenter shows VRAM,
src/sys/ps1/present.lisp).
