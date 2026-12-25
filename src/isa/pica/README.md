<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# PICA: the 3DS's GPU (the DMP PICA200)

Package `ISA.PICA`. The PICA200 has two parts that xspe describes here:

- its **shader units**, which run the vertex shader and the geometry
  shader: 32-bit instruction words over vec4 registers of floats, one
  vertex (or one primitive) per run;
- its **command processor**, which reads command lists of register writes
  from memory: the registers are the GPU state, and some writes act (a draw,
  an upload, a jump to another list).

Sources ([SCARLETNX], [AZAHAR], [NIHSTRO], [3DBREW], `docs/refs.md`):
ScarletNX's `src/3ds/gpu` (pica.decode, pica.c, shader.c, its port of
Azahar's PICA core and shader interpreter, with nihstro's instruction
formats). No document of DMP is used. What no source gives is marked
*(unverified)* in the files; what is from memory is cited [3DBREW] and
marked *(unverified)*.

| File | What |
|---|---|
| `state.lisp` | `defisa pica`, one shader unit: the program memory (4096 words), 128 operand descriptors, 96 float uniforms, 16 bool and 4 int uniforms, the inputs, temporaries, the two output banks, a0.x a0.y aL, the conditional codes, the IF/CALL/LOOP stacks, the emitter's fields; `defregs`, `defexceptions`, `defcontrol` |
| `float.lisp` | float24, float16, float20, float31 to f32 (Azahar's `Float<M,E>::FromRaw`); the PICA's multiply (`pica-mul-lane`: 0 * inf = +0, a `deflane`); MOVA's conversion (`pica-to-s32`, a `deflane`) |
| `ops.lisp` | `defpica`; the operands: the registers a source field reaches, the uniforms through an address register (`pica-addr-index`, a `deflane`), the operand descriptor's swizzles, negations (`pica-neg-lane`, a `deflane`) and mask (`pica-operand-value`, a `defvec`); `pica-src`, `pica-write`; format 2's conditions (`*pica-cond-ref-forms*`, `*pica-cond-forms*`) and CMP's comparisons (`*pica-compare-forms*`) as declarative forms shared by interpreter and translator |
| `sem.lisp` | the 39 instructions of pica.decode: arithmetic (formats 1, 1i, 1c, 5, 5i) and flow control (formats 2, 3) |
| `exec.lisp` | the decoder, the executor, `pica-step` with the scopes' closing, `pica-run` |
| `asm.lisp` | `pica-assemble`, `pica-opdesc-word`, `pica-disassemble` |
| `frag.lisp` | the fragment units: the TEV operation, its scale and the blend as declared expressions (`*pica-tev-op-expr*`, `*pica-tev-scale-expr*`, `*pica-blend-expr*`) and the functions made from them; the operand modifiers, the six stages (`pica-tev`), fog, the comparisons, stencil actions, logic ops |
| `raster.lisp` | the reference PICA200: a batch's triangles clipped, rasterized at pixel centres in 12.4 and coloured into the buffers in memory (`pica-raster-batch`) |
| `splan.lisp` | the state planner: wanted abstract gfx state to register values, by inverting `pica-derive` with core's probes (`pica-state-plan`); what no register value gives is refused by name |
| `cost.lisp` | the `:role :gpu` cost model `pica200` (pixel, shader instruction, setup, register write); every figure an open gap (refs.md [PICAGAPS]) |
| `list.lisp` | the command list writer, the inverse of `cmd.lisp`'s reader (`pica-list-put`, `pica-list-head`, `pica-list-finish`); a GPU-host file only |
| `host.lisp` | the platform's defhosts for the PICA as a GPU host (linear memory, flush, submit, wait for P3D, display transfer); the resolute `tools/ctil/resolute/pica` answers "no GPU" on unix; a GPU-host file only |

## The choice: committed Lisp, written from pica.decode

The encodings are committed Lisp (the DEFPICA strings), written from
ScarletNX's `pica.decode` by hand, not scaffolded with `tools/sailscaf`
(the reasons are those of `src/isa/usse`):

- `pica.decode` is a QEMU decodetree file (formats, argument sets), which
  sailscaf does not read, and it has 39 patterns: a generator is more code
  than the table.
- ScarletNX's `sail/pica.sail` describes its SPIR-V translator (variables,
  `IfBegin`, `CallSub`, `Untranslated`), not the unit's state: its
  operations are the translator's back end (`pica_spirv.h`), so
  sailscaf's stubs would give nothing that `shader.c` does not give
  better.
- A build-time table needs `XSPE_SCARLETNX_DIR` in every build.

`pica_sem` checks every opcode against nihstro's table and that each
encoding decodes to itself.

## The model

A value is core's VEC4 (four f32 lanes, x in lane 0). The registers are
stored as four words, x first, as `src/core/shade.lisp` stores them.

Choices *(unverified)*, which the maintainer can change:

- **f32, not float24.** The values are f32, as Azahar and ScarletNX compute.
  The hardware computes with float24 (a 16-bit mantissa) [3DBREW]
  *(unverified)*: uploads and immediate attributes in float24 are converted
  to f32 exactly, but no result is rounded to float24. Rounding each result
  (with `fround-parts` to 17 bits of precision and 7 of exponent) is a
  change of `pica-write`; it would make the reference interpreter differ
  from the SPIR-V translation, which computes in f32.
- the PICA's multiply (0 * inf = +0, in MUL, DP*, MAD) [SCARLETNX];
- MAX is `a > b ? a : b`, MIN `a < b ? a : b` (the NaN results ScarletNX
  says the hardware gives);
- a dot product sums from +0 in order, each step rounded;
- RCP, RSQ, EX2 and LG2 compute on x and write every enabled component;
  RSQ is `1 / sqrt(x)`, rounded twice;
- the scopes close in the order CALL, IF, LOOP; the stacks drop their
  oldest entry when full; a fourth CALL closing at once leaves the pc;
- a word of no instruction does nothing (counted in `pica-unknown`).

## The command processor

`regs.lisp`, `cmd.lisp`, `draw.lisp`, `format.lisp` and `derive.lisp`
describe the PICA's register command lists and the registers as GPU state
[SCARLETNX] (pica.c, draw.c, raster.c, texture.c, transfer.c) [AZAHAR]:

- `pica-cmd-run g address size`: a list at a physical address. Headers
  (register, byte enable, count, consecutive bit), the byte masks, and the
  writes that act: the P3D interrupt and its autostop, the command buffer
  jumps, the shader units' uniforms (float24 or f32), programs and
  descriptors (the vertex unit's shared with the geometry unit), the LUTs,
  the default attributes and immediate mode, the draws.
- A draw runs the vertex loaders, the index buffer, the vertex shader (this
  interpreter) and the primitive assembler on the CPU, as Azahar's software
  path. The triangles go to `pica-triangles g batch` with the abstract
  state `pica-derive` sets: the viewport, scissor, culling, texture units
  0-2, the six TEV stages (gfx `env-stage`, `env-buffer`), fog by the LUT
  (`fog-lut`), alpha, stencil, depth, blending or a logic op, the colour
  and depth buffers.
- Formats: texfmt codes #x17000 (textures 0-13), #x17100 (colour buffers,
  the transfers' numbering), #x17200 (depth); the 8x8 tile layout (gfx
  `tile8`); ETC1, ETC1A4, I4 and A4 as codecs no host has, decoded by
  `pica-texel`.
- Guest memory: `pica-read32` and `pica-write32` (physical addresses), which
  the machine defines again.

## Not done

- The geometry shader's emitter is a hook (`pica-emit`). A draw through
  the geometry shader is refused by name and counted (`pica-refuse`).
- The procedural texture's mipmap levels (level 0's table offset only)
  and the noise's exact fixed-point arithmetic (proctex.lisp computes in
  floats).
- A shadow cube texture (drawn as a 2D texture), the shadow rendering mode, gas fog and
  W-buffering: the state is derived without them, each counted and
  named once. On Vulkan, a D24S8 depth buffer's stencil is cleared to its
  first pixel's when it is loaded, and not written back. A cube face's
  orientation (which row is up) is not checked against hardware.

## Tests

| Test | What |
|---|---|
| `pica_sem` | the decoder, the opcodes against nihstro's, the float formats, each instruction on hand-computed values, the flow control (IF, LOOP, BREAKC, CALL, CALLU, JMPU), the address registers |
| `pica_cmd` | a command list of our own: uploads, uniforms, a loader, a draw, byte masks, consecutive writes, the interrupt's autostop, the derived state; tiles, pixel codecs, ETC1, a texel |
| `pica_prog`, `lower_pica` | a vertex shader of our own (a matrix transform, a colour, a loop), evaluated and lowered to C: the same output |

## In the machine

`src/sys/ctr/gpu.lisp` and `gpulcd.lisp` (package SYS.CTR) are the 3DS's
side: `ctr-gpu-io-read32`/`-write32` (the registers at physical #x1EF00000),
`ctr-gx-run` (GSP's GX commands: command lists, fills, display transfers,
texture copies, cache flushes), `ctr-gpu-take-irq`, `ctr-lcd-set-fb` and
`ctr-gpu-vblank` (both screens as one 400 x 480 picture). They replaced
the ctr branch's stand-ins (`gpustub.lisp`).
`gpuvk.lisp` binds the two hooks to the pair PICA -> Vulkan
(`src/isel/picavk.lisp`): `isa.pica:pica-triangles` draws each batch with
`picavk:present-pica-draw`, and `ctr-gpu-sync` (before a transfer, a fill
or a vblank) calls `picavk:present-pica-sync` with the physical range.
Without `gpuvk.lisp` the lists run and the triangles are only counted.

## On Vulkan

`src/isel/picavk.lisp` (package PICAVK) draws a batch: its words as one
vertex binding, the fragment shader of the texture-environment stages
(`src/present/envshade.lisp`, with the fragment lighting: the lights, their
colours and the lighting tables in the draw's data block), units 0-2 decoded with `pica-texel` into
RGBA8 images, the colour buffer as an RGBA8 image and the depth buffer in
its own format. Before the CPU reads or writes GPU memory, a colour target
drawn since its last write-back goes back to memory in its format and 8x8
tiles; a target the CPU may have changed is loaded again from memory
before the next draw; a depth target's depth bytes go both ways too,
in its format (a D24S8 pixel's stencil byte stays). A texture's levels
(down to 8 x 8) are decoded one after another from its address, with
the LOD register's levels and bias. The file's header has the full contract.

The shader programs have a host-neutral `core:grv` front end lowered to SPIR-V
via `grvspv`, not yet used by the draw (the vertex shader runs on the CPU,
question D). `src/isel/picagrv.lisp` derives every instruction's role, fields,
and source descriptors from `src/isa/pica` `DEFINSN` bodies, covers the 16
lane-wise operations with `core:grv` node kinds at build time (including MUL,
MAD and MADI with the PICA's multiply 0 * inf = +0 via `*grv-op-rewrites*`),
and derives SAT-proved `core:grv` plans via `grv-op-plan` for operand negation,
address-register indexing, `MOVA`, `CMP`, and format-2 conditions directly from
`src/isa/pica`'s `deflane`s and declarative tables. `picagrv-vs-graph` lifts a
shader unit's program and descriptors into a structured RVSDG graph (IF/JMP as
γ, CALL inlined, LOOP as θ), as Azahar's GLSL decompiler does [AZAHAR].
`src/isel/grvspv.lisp` (`grvspv-compile-vs`) lowers that graph to SPIR-V.
Tests: `isel_picaspv`, `lower_picaspvt`, `isel_picaspvt_val`,
`isel_picaspvt_gpu` (against the interpreter on the device; with
SignedZeroInfNanPreserve, which the pinned limits do not declare, the 0 * inf
lanes agree too).

## As a GPU host (`-DXSPE_GPU=pica`)

The same semantics serve the other direction: another machine's graphics
planned onto the PICA. The parts:

| Part | File | What it does |
|---|---|---|
| tiles | `src/isel/guest-pica.lisp`, `src/isel/pica.lisp` | each lane-map instruction is a tile; its body is the instruction's lane semantics (`pica-lane-map`), never written by hand; `pica-cover` covers an f32 lane expression, `pica-program` assembles the plan |
| blend | `frag.lisp`, `format.lisp`, `src/isel/pica.lisp` | `pica-blend-match`: a guest's stored channel (its combine equation) against the declared blend (`*pica-blend-expr*`, `*pica-blend-factor-expr*`) between the buffer's read and write (`*pica-c5to8-expr*`, `*pica-c8to5-expr*`): the equation, the factors and the constant searched (`config-match`, src/isel/prove.lisp, shared with the SGX), the find proved by SAT |
| state | `splan.lisp` | `pica-state-plan`: wanted gfx state to register values, by inverting `pica-derive`; refusals by name |
| costs | `cost.lisp` | `pica200`, `:role :gpu`; every figure an open gap ([PICAGAPS]) |
| list | `list.lisp` | the command list writer, run back through `cmd.lisp` in `pica_list` |
| platform | `host.lisp`, `tools/ctil/resolute/pica` | the GSP calls (open, alloc, flush, submit, wait, display); "no GPU" on unix |
| reference | `raster.lisp` | with no PICA, the presenter's lists run in its own memory and the reference rasterizes |
| presenter | `src/present/pc*.lisp`, `bake.lisp` | the PS1's primitives (`src/present/pcraster.lisp`) |

Only the PS1 is planned so far (`src/sys/ps1/machine.cmake` lists `pica`
in `XSPE_MACHINE_GPUS`). The NDS, the N64 and the PS2 are not.
What the presenter does not yet plan goes to the CPU side, counted by
reason: textures, the blend equations that no PICA blend equals (the
PS1's B/2+F/2 and B+F/4, and every blend on a Gouraud source: the
source's low 3 bits carry), dithering and lines. Two differences
are accepted and counted, each said in the presenter's summary as an
"approx" reason: an edge pixel (the PICA's edge rule at pixel centres
against the PS1's spans), and a Gouraud colour one 5-bit step from the
PS1's (the PICA interpolates in floats, the PS1 in fixed point; the
maintainer chose (a): accepted, named and counted).
`present_pcraster` counts the pixels one step apart in each group
(155 of the 164 of its Gouraud triangles). The open
gaps are in `src/present/pcraster.lisp`'s header.
