# RSX formats: surfaces, textures, remap, swizzle, tiling, zcull, vertex attributes

The facts come from the project (`src/isa/rsx/format.lisp`, `texture.lisp`, `nv4097.lisp`) and from the files
`gcm_enums.h` and `RSXTexture.cpp` of RPCS3. Read RPCS3 as facts, and never copy it. The mark *(unverified)* shows a
detail from memory only.

## Contents

1. Byte order
2. Colour surface formats
3. Depth formats
4. Surface type: pitch or swizzle
5. Texture registers
6. Texture formats
7. The remap word (CONTROL1)
8. Swizzled (Morton) layout
9. Tiling and compression
10. Zcull
11. Vertex attribute formats

## 1. Byte order

All the data that the PPU writes is big-endian: vertex data, indices, texels, program words and constants. A 32-bit
`A8R8G8B8` texel is in memory as the bytes `A R G B`. Read it as a little-endian u32 and swap its bytes, and you get
the bytes `B G R A`. That is the memory order of `VK_FORMAT_B8G8R8A8_UNORM`. You must swap 16-bit components (half
floats, `X16`, `Y16_X16`, depth16) and 32-bit floats *for each component*, not for each texel.

The formats in `format.lisp` are core texel formats (`deftexfmt`). They give the words of a format as they are in
guest memory (big-endian), its fields, and what a texture fetch gives. The host derives its formats and conversions
from them (`src/isa/vk/format.lisp`, `docs/texfmt.md`). The plan of the host does the byte swap. For example,
`src/core/gfx/input.lisp` swaps the bytes of each component when it uploads a vertex array.

## 2. Colour surface formats (`SET_SURFACE_FORMAT` bits 0..4)

`rsx-color-format-code` gives the code `#x12000` + the value. The host gets a Vulkan format from the `:color` plan
of the format.

| Value | GCM name | xspe format (`format.lisp`) |
|---|---|---|
| 1 | `X1R5G5B5_Z1R5G5B5` | `rsx-surf-x1r5g5b5-z` |
| 2 | `X1R5G5B5_O1R5G5B5` | `rsx-surf-x1r5g5b5-o` |
| 3 | `R5G6B5` | `rsx-surf-r5g6b5` |
| 4 | `X8R8G8B8_Z8R8G8B8` | `rsx-surf-x8r8g8b8-z` |
| 5 | `X8R8G8B8_O8R8G8B8` | `rsx-surf-x8r8g8b8-o` |
| 8 | `A8R8G8B8` | `rsx-surf-a8r8g8b8` |
| 9 | `B8` | `rsx-surf-b8` *(unverified as a render target)* |
| 10 | `G8B8` | `rsx-surf-g8b8` *(unverified as a render target)* |
| 11 | `F_W16Z16Y16X16` | `rsx-surf-f-w16z16y16x16` (four 16-bit floats) |
| 12 | `F_W32Z32Y32X32` | `rsx-surf-f-w32z32y32x32` (four 32-bit floats) |
| 13 | `F_X32` | `rsx-surf-f-x32` (one 32-bit float) |
| 14 / 15 / 16 | `X8B8G8R8_Z8B8G8R8` / `X8B8G8R8_O8B8G8R8` / `A8B8G8R8` | `rsx-surf-x8b8g8r8-z` / `rsx-surf-x8b8g8r8-o` / `rsx-surf-a8b8g8r8` |

The pairs `X..._Z...` and `X..._O...` tell if the RSX writes the unused X bits as zero or as one. A read of the
surface as a texture must obey that. At this time, xspe writes the X fields as the alpha of the shader (TODO in
`format.lisp`: 0 or 1 on write-back).

## 3. Depth formats (`SET_SURFACE_FORMAT` bits 5..7)

`Z16` = 1, `Z24S8` = 2. With `SET_CONTROL0` bit 12, the depth buffer holds floats (`D16_FLOAT`, `D24_FLOAT`). The
24-bit float depth has an unusual encoding, *an 8-bit exponent and a 16-bit mantissa (unverified)*.

`rsx-depth-format-code` gives the code `#x12100` + depth + 4·float:

| Code | xspe format | Fields |
|---|---|---|
| `#x12101` | `rsx-surf-z16` | 16-bit unorm depth |
| `#x12102` | `rsx-surf-z24s8` | 24-bit unorm depth, 8-bit stencil |
| `#x12105` | `rsx-surf-z16-float` | 16-bit float depth *(unverified)* |
| `#x12106` | `rsx-surf-z24s8-float` | 24-bit float depth, 8-bit stencil *(unverified)* |

The host picks a Vulkan depth format from the `:depth` plan of the format. The spec build has only one depth format,
and a device build uses the formats of the device. For `D24_UNORM_S8_UINT`, the plan can use `D32_SFLOAT_S8_UINT`
in its place. Some hosts (some AMD devices) do not have `D24_UNORM_S8_UINT`. Then they need `D32_SFLOAT_S8_UINT`
and a conversion on readback. The test `lower_depth24` sends each 24-bit depth through a 32-bit float and back.

Textures can sample depth surfaces as `DEPTH24_D8` (0x90), `DEPTH24_D8_FLOAT` (0x91), `DEPTH16` (0x92) and
`DEPTH16_FLOAT` (0x93). With a compare function in `SET_TEXTURE_ADDRESS` bits 28..31, they become shadow lookups.
Games also read a depth surface as an `A8R8G8B8` texture, to get the raw Z24S8 bits. Then an emulator must give the
packed bits, not a depth value.

## 4. Surface type

`SET_SURFACE_FORMAT` bits 8..11:

* `CELL_GCM_SURFACE_PITCH` = 1: linear rows, with the pitch in the PITCH registers. The offsets have an alignment
  of 64.
* `CELL_GCM_SURFACE_SWIZZLE` = 2: Morton order. Bits 16..23 and 24..31 give the log2 width and the log2 height. The
  offset has an alignment of 128. Games use it to render into swizzled textures.

Bits 12..15 hold the antialias mode. The modes are `CENTER_1` 0, `DIAGONAL_CENTERED_2` 3, `SQUARE_CENTERED_4` 4
and `SQUARE_ROTATED_4` 5. The project gives 2 samples for 3, and 4 samples for 4 and 5 (`rsx-derive-surface`). A multisampled
RSX surface keeps its samples in memory as wider pixels (2 or 4 times the width or area), not as separate planes.

## 5. Texture registers (for texture unit i, base `0x1A00 + 0x20·i`)

| Word | Bits |
|---|---|
| OFFSET | the byte offset in the location (bit 31 ignored) |
| FORMAT | location + 1 in 0..1 (1 local, 2 main), cubemap 2, border 3, dimension 4..7 (1, 2, 3). Also format 8..15 (with `LN` 0x20 and `UN` 0x40 in it) and mipmap count 16..31. |
| ADDRESS | wrap S 0..3, anisotropic bias 4..7, wrap T 8..11, unsigned remap 12..15, wrap R 16..19. Also gamma (sRGB for each channel) 20..23, signed remap 24..27, depth compare function 28..31. |
| CONTROL0 | enable 31, min LOD 19..30 and max LOD 7..18 (unsigned 4.8 fixed point), max anisotropy 4..6, alpha kill 2 |
| CONTROL1 | the remap (below). Vertex units do not have it. |
| FILTER | LOD bias 0..12 (signed 4.8), convolution 13..15, min filter 16..18, mag filter 24..26, the signs of A, R, G and B 28..31 |
| IMAGE_RECT | width 16..31, height 0..15 |
| BORDER_COLOR | A8R8G8B8 |
| CONTROL3 (`0x1840 + 4i`) | pitch 0..19, depth 20..31 (3D textures) |

The border bit 3 of FORMAT is 0 when the texels include a border.

Wrap modes: `WRAP` 1, `MIRROR` 2, `CLAMP_TO_EDGE` 3, `BORDER` 4, `CLAMP` 5, `MIRROR_ONCE_CLAMP_TO_EDGE` 6,
`MIRROR_ONCE_BORDER` 7, `MIRROR_ONCE_CLAMP` 8.

Min filters 1..6 are nearest, linear, nearest-mip-nearest, linear-mip-nearest, nearest-mip-linear and
linear-mip-linear. Min filter 7 is the convolution filter (`CONVOLUTION_MIN`). FILTER bits 13..15 give its kind:
quincunx 1, gaussian 2, quincunx-alt 3. Mag filters: 1 nearest, 2 linear, 4 convolution.

`UN` (0x40) gives unnormalized coordinates (texel units, as `texRECT` does). `LN` (0x20) gives linear rows, with the
pitch in CONTROL3. Without `LN` (`SZ`), the texture is in swizzled order. Compressed (DXT) textures are never in
swizzled order. Their blocks have a linear layout also without `LN`.

## 6. Texture formats (FORMAT bits 8..15 without LN and UN)

`rsx-texture-format-code` gives the code `#x10000` + the value (0 for an unknown format). The xspe names are
`rsx-tex-*` in `format.lisp`.

| Value | Name | Note |
|---|---|---|
| 0x81 | `B8` | one channel, in the B slot and copied to R and G (channels B B B 1) |
| 0x82 | `A1R5G5B5` | |
| 0x83 | `A4R4G4B4` | |
| 0x84 | `R5G6B5` | |
| 0x85 | `A8R8G8B8` | the usual case |
| 0x86 / 0x87 / 0x88 | `COMPRESSED_DXT1` / `DXT23` / `DXT45` | BC1, BC2, BC3. The blocks are little-endian *inside* (no swap). |
| 0x8B | `G8B8` | channels G B G B |
| 0x8D / 0x8E | `COMPRESSED_B8R8_G8R8` / `R8B8_R8G8` | packed 4:2:2 formats, like YUV. `format.lisp` does not have them yet. |
| 0x8F | `R6G5B5` | |
| 0x90..0x93 | depth formats | see section 3 |
| 0x94 | `X16` | 16 bits, with the remap in blocks of 16 bits |
| 0x95 | `Y16_X16` | |
| 0x97 | `R5G5B5A1` | |
| 0x98 / 0x99 | `COMPRESSED_HILO8` / `HILO_S8` | two 8-bit channels (normal maps) |
| 0x9A | `W16_Z16_Y16_X16_FLOAT` | RGBA16F |
| 0x9B | `W32_Z32_Y32_X32_FLOAT` | RGBA32F |
| 0x9C | `X32_FLOAT` | |
| 0x9D | `D1R5G5B5` | |
| 0x9E | `D8R8G8B8` | X8R8G8B8 with alpha forced to one |
| 0x9F | `Y16_X16_FLOAT` | |

The notes of RPCS3 give two more facts. The firmware headers give the `B8R8_G8R8` family a different code (0xAD and
0xAE) than the hardware register. Real hardware cannot remap float formats.

## 7. The remap word (CONTROL1)

The low 16 bits are two groups of 8 bits. Each group has four fields of 2 bits, one for each output channel. The
order is **A, R, G, B** from the least significant end.

* Bits 0..7 give the source channel of each output: `FROM_A` 0, `FROM_R` 1, `FROM_G` 2, `FROM_B` 3.
* Bits 8..15 give what each output gets: `ZERO` 0, `ONE` 1, `REMAP` 2 (the selected source).

The identity is `0xAAE4` (all `REMAP`, with the sources A R G B). `texture.lisp` uses this field order. The source
channels are the channels of the format (CHANNELS in `format.lisp`).

The high 16 bits are an override for the formats with blocks of 16 bits (`X16`, `Y16_X16`, `HILO8`, `HILO_S8`).
These formats read their selectors in units of 16 bits, and only the patterns `0xE4` and `0x4E` are valid. A flag
in the high half changes the interleave from R-G-R-G to R-R-R-G. `texture.lisp` also gives this behaviour to
`Y16_X16_FLOAT`.

The float formats ignore the remap (the hardware forces the identity). ADDRESS bits 12..15 and 24..27 add the
unsigned "biased" remap (`x·2 − 1`) and the signed "clamped" remap.

In Vulkan, the remap becomes a `VkComponentMapping` on the image view, with the channel order of the format. ZERO
and ONE become `VK_COMPONENT_SWIZZLE_ZERO` and `VK_COMPONENT_SWIZZLE_ONE`. Formats like `B8` need the remap after
their own expansion.

## 8. Swizzled layout

A swizzled (`SZ`) texture or `SWIZZLE` surface keeps its texels in Morton (Z) order. The address bits interleave
the bits of x and y, with x in the even positions from bit 0. This continues for the number of bits of the
*smaller* log2 dimension. The high bits after them come from the larger dimension only.

3D textures interleave x, y and z in the same way. Each level of a swizzled mip chain also has the swizzled order, and the
levels follow one after the other. Swizzled textures must have sizes that are powers of two. `src/core/texfmt.lisp`
has the Morton order of the core.

## 9. Tiling and compression

`cellGcmSetTileInfo` and `cellGcmBindTile` (15 tile regions, index 0..14) declare a region of local (or main)
memory as tiled. The region has a pitch from the table that `cellGcmGetTiledPitchSize` gives. It also has a
compression mode (`CELL_GCM_COMPMODE_*`: `C32_2X1` 7, `C32_2X2` 8, `Z32_SEPSTENCIL*` 9..12) and a base tag.

Tiling is a layout of the memory controller. The RSX and the PPU still use *linear* addresses in tiled regions. Thus
an emulator can use the data as pitch-linear.

The exceptions are the paths that see the raw layout. RPCS3 models
some readback cases. The raw tiled layout is *uncertain*, so verify it before you implement it. Software cannot
see the compression.

## 10. Zcull

`cellGcmBindZcull` (8 regions, index 0..7) attaches hierarchical Z memory to a depth surface (`CELL_GCM_ZCULL_Z16` 1,
`Z24S8` 2, direction `LESS` or `GREATER`). The alignment is 4096 for the offset and the cull start, and 64×64 for
the size. Zcull only makes the RSX faster.

Its only visible effects are the zcull statistics reports (`GET_REPORT` types 2..5). Some games read them to find
occlusion. An emulator can give plausible statistics (for example "all visible"), and does not need to simulate
zcull.

## 11. Vertex attribute formats (`SET_VERTEX_DATA_ARRAY_FORMAT`)

The `type` is in bits 0..3, and the `size` (the component count, 0 for no array) is in bits 4..7.
`rsx-vertex-format-code` gives the code `#x11000` + `type·16` + `size`. The xspe names are `rsx-vtx-<type>-<size>`
and `rsx-vtx-cmp`.

| Type | GCM | Meaning | Kind of each component in `format.lisp` |
|---|---|---|---|
| 1 | `S1` | signed 16-bit, normalized | snorm 16 |
| 2 | `F` | 32-bit float | sfloat 32 |
| 3 | `SF` | 16-bit float | sfloat 16 |
| 4 | `UB` | unsigned 8-bit, normalized | unorm 8 |
| 5 | `S32K` | signed 16-bit, not normalized | sscaled 16 |
| 6 | `CMP` | one u32 with three signed normalized fields, 11:11:10, x in the low bits *(unverified)* | one format, `rsx-vtx-cmp` (x 11, y 11, z 10 bits) |
| 7 | `UB256` | unsigned 8-bit, not normalized | uscaled 8 |

No Vulkan format holds `CMP` directly. `src/core/gfx/input.lisp` unpacks it to three floats on upload. It swaps the
bytes of each component for `S1`, `F`, `SF` and `S32K`, and copies `UB` and `UB256` as they are.

The stride is in bits 8..15. A stride of 0 gives the same element to each vertex (a constant attribute). The
frequency is in bits 16..31. `SET_FREQUENCY_DIVIDER_OPERATION` selects division or modulo (for instances). The
components that an array does not have are (0, 0, 0, 1).

The 4-component `UB` layout is R G B A in memory. *(The byte order of UB and the BGRA order of D3DCOLOR are a known
cause of swapped colours. Verify it for each game.)* Not all Vulkan devices support vertex arrays with three
components of 8 or 16 bits. Examine the device, and expand the data when necessary.
