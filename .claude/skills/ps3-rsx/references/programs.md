# RSX programs: vertex and fragment microcode

The RSX has a vertex engine and a fragment engine of the NV40 generation, with different instruction formats. The
project decodes both. `src/isa/rsx/vp.lisp` (`RSX-VPV`, `RSX-VPS`) and `src/isa/rsx/fp.lisp` (`RSX-FP`) describe them as
ISAs, with semantics on the machine of `src/core/shade.lisp` and an interpreter. The pair in `src/isel/rsxspv*.lisp`
translates them to SPIR-V, and `src/isel/rsxvkpg.lisp` makes shader modules from them. `docs/shade.md` tells how
the parts fit together.

The abstract state records the identity of each program. `program vertex` is the upload count and the start slot.
`program fragment` is the guest address. The bit layouts come from the `RSXVertexProgram.h` and
`RSXFragmentProgram.h` files of RPCS3 and its decompilers (facts only, never copied). The header comments of
`vp.lisp` and `fp.lisp` give the fields. A count or a rule with the mark *(unverified)* comes from memory.

## Contents

1. Vertex programs: storage, upload, execution
2. The instruction word of a vertex program
3. Fragment programs: storage, upload, constants
4. The instruction word of a fragment program
5. Shader control and the interface between the stages
6. The translation in xspe
7. Known problems

## 1. Vertex programs

* The program is **inside the RSX**, in 544 instruction slots of 4 words (xspe: `rsx-program`, 2176 words). The
  game uploads it through the FIFO. `SET_TRANSFORM_PROGRAM_LOAD` (`0x1E9C`) selects the first slot. Then
  `SET_TRANSFORM_PROGRAM` (`0x0B80`, 32 words for each header, thus 8 instructions) writes words. The slot moves
  forward after each fourth word. The RSX does not read vertex programs from memory.
* `SET_TRANSFORM_PROGRAM_START` (`0x1EA0`) selects the entry slot. Thus many programs can stay in the RSX, and a
  draw only changes the start.
* Constants: 468 vec4 of f32 (xspe: `rsx-constants`, 1872 words). The game sets the first index with
  `SET_TRANSFORM_CONSTANT_LOAD` (`0x1EFC`). Then it writes up to 32 words (8 vec4) with `SET_TRANSFORM_CONSTANT`
  (`0x1F00`). Games change constants between draws frequently (a matrix for each object). Use them as data (a
  uniform buffer), never as part of the shader key. `rsxvkpg.lisp` uploads them for each draw.
* `SET_VERTEX_ATTRIB_INPUT_MASK` (`0x1FF0`) gives the inputs that the program reads. `_OUTPUT_MASK` (`0x1FF4`)
  gives the outputs that it writes. The inputs of the fragment program and the clip distances depend on it.
* Resources *(unverified counts)*: 16 inputs (`v[0..15]`, one for each of the 16 vertex arrays) and 32 temporaries
  (`R0..R31`). Also 468 constants, with relative addresses through the address registers (`A0`, `A1`), and two
  condition registers. The outputs are `o[0..15]`: position, front and back diffuse and specular colours, fog,
  point size and texture coordinates 0..7. The user clip distances go into spare output components.
* A vertex texture fetch (`TXL`) reads the 4 vertex texture units.

## 2. The instruction word of a vertex program

An instruction has 128 bits, the four 32-bit words D0..D3, big-endian as the game uploads them. D0 bit 31 is bit 127
of the word. Each instruction has a **vector operation and a scalar operation**, which issue together and share up
to three sources. Thus `vp.lisp` describes the word as two ISAs on the same 128 bits. Each ISA ignores the opcode
of the other.

* D0: `vres` (the vector result goes to an output register), the condition updates `ccu0` and `ccu1`, and `sat`. It
  also has `ccs` (condition register 0 or 1), `ars` (address register 0 or 1), `abs0..2` and `dtmp` (the vector
  temporary, 63 for none). The remainder is `cct` (a conditional write), the condition (lt 1, eq 2, gt 4), the
  condition swizzle and `aswz` (the address component).
* D1: the scalar opcode (bits 27..31) and the vector opcode (bits 22..26). Then `csrc` (the constant index, 10
  bits), `isrc` (the input index, 4 bits) and the start of `src0`.
* D2: the end of `src0`, `src1` and the start of `src2`. Each source has 17 bits.
* D3: the end of `src2`, the scalar and vector write masks, and `stmp` (the scalar temporary, 63 for none). Also
  `dst` (the output register, 31 for none), `icst` (an address register indexes the constant), and **D3 bit 0, the
  end flag**.

A source operand: type (bits 0..1: 1 temporary, 2 input, 3 constant), temporary (2..7), swizzle (8..15: w z y x,
two bits each), negate (16). A branch takes its target slot from `src2` and `abs2`: slot = `abs2 << 9 | src2
bits 11..16 << 3 | src2 bits 8..10`. BRB and CLB test the transform branch bit (`src2` bits 2..6) against `src2`
bit 7.

Vector opcodes: `NOP MOV MUL ADD MAD DP3 DPH DP4 DST MIN MAX SLT SGE ARL FRC FLR SEQ SFL SGT SLE SNE STR SSG TXL`.
Scalar opcodes: `NOP MOV RCP RCC RSQ EXP LOG LIT BRA BRI CAL CLI RET LG2 EX2 SIN COS BRB CLB PSH POP`. Branches use
instruction slots, and there is a call stack. `RCC` is the clamped reciprocal. `EXP` and `LOG` are pairs with
partial precision. `ARL` loads an address register (floor).

`vp.lisp` marks these items as unverified on hardware:

* the order of the two slots (xspe runs the vector slot first, and the scalar operation sees its result)
* `EXP` and `LOG` (as `NV_vertex_program` defines them)
* the `TXL` level (the w of the coordinates)
* `PSH` and `POP` (not done).

## 3. Fragment programs

* The program is **in guest memory** (local or main). `SET_SHADER_PROGRAM` (`0x08E4`) gives its location + 1 in
  bits 0..1, and its offset above them. The RSX reads it when it draws. Thus the same address
  can hold different code at different times.
* Each instruction has 4 words. **The RSX keeps each 32-bit word with its 16-bit halves swapped.** Read the
  big-endian word, then rotate it by 16 (`fp-fetch` in `fp.lisp`).
* **Constants are inline.** After an instruction that reads a constant comes one vec4 of 16 bytes (with the same
  swap), which is not an instruction. A decoder must skip it. A decoder knows the length of the program only at the end
  flag.
* Games change constants when they write the inline vec4 values in memory again, often for each draw. They use
  inline transfers through NV308A, or PPU stores. Thus make the key of the *code* from its instruction words, with
  the constant slots masked out. Give the constants as data for each draw. A key from the address only fails when
  a game uses a buffer again. A key from the full content makes too many cache entries.
* `rsxvkpg.lisp` does this. It keeps 64 modules for each stage, by the hash of the code (without the fragment
  constants) and of the key.
* Registers: `R0..R47` (f32 vec4), with `H0..H95` (f16 vec4) on the same storage. `H2n` holds the x and y words of
  `R n`, and `H2n+1` holds its z and w. In `H2n`, x is the low half of `R.x`, y its high half, and z and w are in
  `R.y`. Inputs: 0 `WPOS`,
  1 `COL0`, 2 `COL1`, 3 `FOGC`, 4..13 `TEX0..9`, 14 `SSA` (the side of the face: 1 or −1). The RSX clamps `COL0` and `COL1` to
  [0, 1] when it reads them. There are two condition registers.
* Output: the colour is in `R0` (or `H0`). The extra render targets are in `R2`, `R3` and `R4` (or `H4`, `H6` and
  `H8`). The depth is in `R1.z` when the depth export is on. `SET_SHADER_CONTROL` selects 16-bit or 32-bit outputs.

## 4. The instruction word of a fragment program

After the halfword swap, the 128-bit word has W0 (the destination) as its most significant word.

* W0: `sat`, `nodst` (no register write, only the condition) and the opcode (6 bits, bit 6 is W2 bit 31). The
  precision is 0 f32, 1 f16, 2 fixed12 or 3 fixed9. Then `bx2` (texture expand), `tex` (the
  texture unit, 4 bits) and `attr` (the input, 4 bits). Then the write mask w z y x, `setcc` and `dh` (a half
  register as the destination). Last are `dreg` (6 bits) and **the end flag in bit 0**.
* W1: source 0, and the condition. The condition fields are `ccr` (the register that the RSX tests), `ccm` (the
  register that it sets), `abs0`, the condition swizzle and `egt eeq elt`.
* W2: source 1, `ophi`, the scale (x2, x4, x8, /2, /4, /8), the precision modifiers `p0 p1 p2` of the sources, and
  `abs1`.
* W3: source 2, `persp` (the RSX multiplies an input by 1/w), `idx` (the input is `TEX(areg` + the loop counter`)`),
  `areg` and `abs2`.

A source has 18 bits: type (0 temporary, 1 input, 2 constant), index, `fp16` (a half register), swizzle and
negate (17). The swizzle has x in bits 9..10, up to w in 15..16. `IFE` has the else and end offsets in W2 and W3. `LOOP` and `REP` have
the count, the start and the increment in W2, and the end in W3. The offsets are in units of 4 words (slots).

Opcodes: `NOP MOV MUL ADD MAD DP3 DP4 DST MIN MAX SLT SGE SLE SGT SNE SEQ FRC FLR KIL PK4 UP4 DDX DDY TEX TXP TXD RCP
RSQ EX2 LG2 LIT LRP STR SFL COS SIN PK2 UP2 POW PKB UPB PK16 UP16 BEM PKG UPG DP2A TXL TXB TEXBEM TXPBEM BEMLUM REFL
TIMESWTEX DP2 NRM DIV DIVSQ LIF FENCT FENCB BRK CAL IFE LOOP REP RET`. The pack and unpack operations change the bit
format of values. `KIL` discards the fragment. `IFE`, `LOOP`, `REP` and `CAL` give structured flow.

## 5. Shader control and the interface

* `SET_SHADER_CONTROL` (`0x1D60`): `0x0E` = the program exports depth, `0x40` = 32-bit colour exports (else 16-bit
  `H` registers). The temporary register count is in the high byte *(unverified)*. It is part of the key of the
  fragment shader.
* `SET_TEX_COORD_CONTROL` (`0x0B40 + 4i`): for each texture coordinate, a 2D texture as 3D, and centroid sampling.
* Some registers change the work of the fragment stage. They are `SET_POINT_SPRITE_CONTROL`,
  `SET_TWO_SIDE_LIGHT_EN` (the colour of back faces) and fog (`SET_FOG_MODE`/`PARAMS`). Also the alpha test, and
  the window origin and pixel centre (`SET_SHADER_WINDOW`). Vulkan has no fixed function for most of them, so they become bits of the shader key. For this reason, the
  plan of xspe changes the pipeline when the alpha test changes.
* The texture registers, not the program, give shadow compares, unnormalized coordinates (`UN`), the sign, gamma
  and remap bits, and the cube and 3D dimensions. These are also inputs to the shader key or the sampler state.

The key of `rsxvkpg.lisp` is an `RSX-SHADE-KEY` of `src/isel/rsxspvt.lisp`. It holds the output mask, the clip
planes, the shader control and the texture kinds. It also holds two-sided colour, flat shade, the colour targets,
the alpha test and the window origin.

## 6. The translation in xspe

The project translates the microcode into SPIR-V by a match, as it does for the code of the SPU (`docs/isel.md`,
`docs/shade.md`):

* `vp.lisp` and `fp.lisp` describe the instruction formats with the core ISA forms (`defisa` and `definsn` with
  encoding strings, `src/core/isa.lisp`). Their semantics use the words of the core (`fmap`, `vmap`, the IEEE
  primitives of `src/core/float.lisp`). Thus the matcher can cover them with the SPIR-V operations of
  `src/isa/spirv`.
* At build time, `src/isel/rsxspv.lisp` covers the lane map of each operation with SPIR-V tiles. The cheapest cover
  becomes a branch of a generated emitter (`define-rsxspv-emitters`).
* At run time, `src/isel/rsxspvt.lisp` translates each instruction. It reads the sources, writes the operation
  through the matched emitter, and writes the result back (masks, saturation, precision, condition codes). Where no
  plan exists, it uses an emitter that a person wrote.
* `src/isel/rsxspvshape.lisp` runs a straight fragment program symbolically, so that the cover can match a shape of
  many instructions with one host form.
* The halfword swap and the skip of the inline constants are in the fetch of the fragment decoder, not in the
  semantics of the instructions.
* The tests are `rsx_vp` and `rsx_fp` (decoders, listings, interpreters), and `isel_rsxspv` and `isel_rsxspvlane`
  (covers against their meaning). The others are `isel_rsxshape`, `isel_rsxspv_val` (each module through
  `spirv-val`), `lower_rsxspv` and `isel_rsxspv_gpu` (the interpreters against the device).
* `tests/isa/rsx/gta.lisp` holds real programs from the command stream of one game, as golden inputs.

## 7. Known problems

* NV40 arithmetic is different from IEEE in some places. `RCP` and `RSQ` of 0 give infinities. `0 · inf` in `MUL`
  and `DP*` gives 0 in some precisions, and games need this. The `fx12` precision clamps to [−2, 2). A mismatch
  shows as NaN dots or black pixels.
* The half-precision (`H`) registers use halves of the `R` registers. A write to `H1` changes the storage of
  `R0.zw`. A decoder that keeps them separate breaks the programs that use both.
* A fragment program can end with no write to `R0`. Then the output is the value in the register (0 at the start
  of the program on hardware *(unverified)*).
* The position output of the vertex program comes before the viewport. The viewport scale and offset and the
  window origin of the RSX apply after it. The Y flips and the half-pixel offsets must agree with the conventions
  of Vulkan.
