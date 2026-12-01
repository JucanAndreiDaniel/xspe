# RSX programs: vertex and fragment microcode

The RSX has an NV40-generation vertex engine and fragment engine with different
instruction formats. Neither is decoded on main yet: xspe records program
*identities* in the abstract state (`program vertex` = upload count and start slot,
`program fragment` = guest address) and plans to decode both to SPIR-V, emitted at run
time through the `src/isa/spirv` description. Facts here come from public NV40
documentation, the open-source nouveau/RPCS3 decoders (read as facts) and memory; the
bit-level layouts are marked *(unverified)* and must be confirmed against
`rpcs3/Emu/RSX/Program/RSXVertexProgram.h` / `RSXFragmentProgram.h` (facts only, never
copied) before an encoder or decoder is written.

## Contents

1. Vertex programs: storage, upload, execution
2. Vertex program instruction word
3. Fragment programs: storage, upload, constants
4. Fragment program instruction word
5. Shader control and the fragment/vertex interface
6. Writing the decoder in xspe
7. Pitfalls

## 1. Vertex programs

* The program lives **inside the RSX** in 544 instruction slots of 4 words (xspe:
  `rsx-program`, 2176 words). The game uploads it through the FIFO:
  `SET_TRANSFORM_PROGRAM_LOAD` (`0x1E9C`) picks the first slot, then
  `SET_TRANSFORM_PROGRAM` (`0x0B80`, 32 words per header, so 8 instructions) writes words;
  the slot advances after every fourth word. Programs are not read from memory.
* `SET_TRANSFORM_PROGRAM_START` (`0x1EA0`) selects the entry slot, so several programs
  can stay resident and a draw only switches the start.
* Constants: 468 vec4 of f32 (xspe `rsx-constants`, 1872 words), uploaded with
  `SET_TRANSFORM_CONSTANT_LOAD` (`0x1EFC`, the first index) then
  `SET_TRANSFORM_CONSTANT` (`0x1F00`, up to 32 words = 8 vec4). Constant changes between
  draws are frequent (matrices per object): treat them as data (a uniform buffer), never
  as part of the shader key.
* `SET_VERTEX_ATTRIB_INPUT_MASK` (`0x1FF0`) says which inputs the program reads,
  `_OUTPUT_MASK` (`0x1FF4`) which outputs it writes (the fragment program's inputs and
  clip distances depend on it).
* Resources *(unverified counts)*: 16 inputs (`v[0..15]`, matching the 16 vertex
  arrays), 32 temporaries (`R0..R31`), 468 constants with relative addressing through
  address registers (`A0`, `A1`), two condition-code registers, outputs `o[0..15]`
  (position, front/back diffuse and specular colours, fog, point size, texcoords
  0..7, plus user clip distances packed into spare output components). Vertex texture
  fetch (`TXL`) reads the 4 vertex texture units.

## 2. Vertex program instruction word *(unverified layout)*

128 bits, four 32-bit words D0..D3, big-endian as uploaded. Each instruction carries a
**vector op and a scalar op** that issue together, sharing up to three sources:

* D0: destination/address details: saturate, the condition test and swizzle, the
  address register used for relative constant addressing, which temporary receives the
  scalar result;
* D1: vector opcode, scalar opcode, the constant index (10 bits), the input index;
* D2/D3: three source operands (each: register type temp/input/constant, index, swizzle
  xyzw, negate, absolute), the destination temp and output with separate write masks
  for the vector and the scalar result; **D3 bit 0 is the end flag**.

Vector opcodes (NV40 VP): `NOP MOV MUL ADD MAD DP3 DPH DP4 DST MIN MAX SLT SGE ARL FRC
FLR SEQ SFL SGT SLE SNE STR SSG TXL`. Scalar opcodes: `NOP MOV RCP RCC RSQ EXP LOG LIT
BRA BRI CAL CLI RET LG2 EX2 SIN COS BRB CLB PSH POP`. Branches are by instruction slot;
there is a call stack. `RCC` is the clamped reciprocal; `EXP`/`LOG` are partial-precision
pairs; `ARL` loads an address register (floor).

## 3. Fragment programs

* The program lives **in guest memory** (local or main), at the location and offset of
  `SET_SHADER_PROGRAM` (`0x08E4`: location + 1 in bits 0..1, offset above). The RSX
  fetches it when drawing, so the same address can hold different code over time.
* Each instruction is 4 words; **each 32-bit word is stored with its 16-bit halves
  swapped** (read the big-endian word, then rotate by 16).
* **Constants are inline**: an instruction that reads a constant is followed by one
  16-byte vec4 (also halfword-swapped) that is not an instruction. A decoder must skip
  it; the program length is not known until the end flag.
* Games change constants by rewriting those inline vec4s in memory (inline transfers via
  NV308A, or PPU stores), often every draw. So: key the *code* by its instruction words
  with the constant slots masked out, and feed the constants as data per draw. Keying by
  address alone breaks when a game reuses a buffer; keying by full content explodes the
  cache.
* Registers *(unverified counts)*: full-precision `R0..R47` (f32) aliased with
  half-precision `H0..H95` (two halves per R); inputs `WPOS`, `COL0`, `COL1`, `FOGC`,
  `TEX0..TEX9`, `SSA` (facing); two condition-code registers.
* Output: colour in `R0` (or `H0`), extra render targets in `R2`/`R3`/`R4` (or
  `H4`/`H6`/`H8`), depth in `R1.z` when depth export is on. Whether outputs are 16- or
  32-bit is set by `SET_SHADER_CONTROL`.

## 4. Fragment program instruction word *(unverified layout)*

After the halfword swap:

* word 0 (destination): end flag (bit 0), destination register (6 bits), half-precision
  destination flag, set-condition flag, write mask x y z w, input attribute index (4
  bits), texture unit (4 bits), `_bx2` expansion, precision (fp32 / fp16 / fx12),
  opcode (6 bits), no-destination flag, saturate;
* word 1 (source 0): register type (temp / input / constant), index, swizzle, negate,
  half flag, plus the condition test (mask, swizzle, register) and absolute flags;
* word 2 (source 1) and word 3 (source 2): the same operand layout; word 3 also carries
  branch targets and scale bits for some ops.

Opcodes include `NOP MOV MUL ADD MAD DP3 DP4 DST MIN MAX SLT SGE SLE SGT SNE SEQ FRC FLR
KIL PK4 UP4 DDX DDY TEX TXP TXD RCP RSQ EX2 LG2 LIT LRP STR SFL COS SIN PK2 UP2 POW PKB
UPB PK16 UP16 BEM PKG UPG DP2A TXL TXB TEXBEM TXPBEM BEMLUM REFL TIMESWTEX DP2 NRM DIV
DIVSQ LIF FENCT FENCB BRK CAL IFE LOOP REP RET`. Pack/unpack ops reinterpret bits between
formats; `KIL` discards; `IFE`/`LOOP`/`REP`/`CAL` give structured flow.

## 5. Shader control and the interface

* `SET_SHADER_CONTROL` (`0x1D60`): `0x0E` = the program exports depth, `0x40` = 32-bit
  colour exports (else 16-bit `H` registers), the temp register count in the high byte
  *(unverified)*. It is part of the fragment shader key.
* `SET_TEX_COORD_CONTROL` (`0x0B40 + 4i`): per texcoord, 2D texture treated as 3D, and
  centroid sampling.
* `SET_POINT_SPRITE_CONTROL`, `SET_TWO_SIDE_LIGHT_EN` (back-facing colour selection),
  fog (`SET_FOG_MODE`/`PARAMS`), alpha test and the window origin/pixel centre
  (`SET_SHADER_WINDOW`) all change what the fragment stage must compute. Vulkan has no
  fixed function for most of them, so they become shader-key bits (xspe's plan turns an
  alpha-test change into a pipeline switch for this reason).
* Texture "shadow" compares, unnormalised coordinates (`UN`), sign/gamma/remap bits and
  cube/3D dimensions come from texture registers, not from the program: they too are
  shader-key inputs or sampler state.

## 6. Writing the decoder in xspe

The project's direction (docs/isel.md, src/isa/rsx/README.md): decode the microcode into
SPIR-V by matching, as the SPU's code is. In practice:

* Describe the instruction formats with the core ISA machinery (`defisa` / `definsn` with
  encoding strings, `src/core/isa.lisp`) in a new RSX program area (keep names ≤ 8
  characters, e.g. `src/isa/rsx/vp.lisp`, `src/isa/rsx/fp.lisp`), with semantics in the core
  vocabulary (`vmap`, `lane`, `f32-bits`, ...) so the matcher can tile them with SPIR-V
  operations described in `src/isa/spirv`.
* The halfword swap and the inline constant skip belong in the fragment decoder's fetch,
  not in the instruction semantics.
* Test every instruction's semantics on random inputs against the SPIR-V plan, in ctil
  (golden output; ECL under `XSPE_ECL_ORACLE`), the way `tests/isel/tile.lisp` checks SPU coverings.
* Keep a hand-checked set of real programs (captured from a game's command stream) as
  golden inputs for the decoder.

## 7. Pitfalls

* NV40 arithmetic differs from IEEE in places: `RCP`/`RSQ` of 0 give infinities,
  `0 · inf` in `MUL`/`DP*` gives 0 in some precisions (games rely on it), `fx12`
  precision clamps to [-2, 2). Mismatches show as NaN speckles or black pixels.
* Half-precision (`H`) registers alias halves of `R` registers; writing `H1` changes
  `R0.zw`'s storage. A decoder that keeps them apart breaks programs that mix them.
* Fragment programs may end without writing `R0`: the output is whatever the register
  holds (0 at program start on hardware *(unverified)*).
* The vertex program's position output is pre-viewport; the RSX's viewport scale and
  offset and the window origin apply afterwards. Y flips and half-pixel offsets must be
  composed correctly for Vulkan's conventions.
