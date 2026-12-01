# RSX formats: surfaces, textures, remap, swizzle, tiling, zcull, vertex attributes

Facts from the project (`src/isa/rsx/defrsx.lisp`, `nv4097.lisp`) and RPCS3's
`gcm_enums.h` / `RSXTexture.cpp` (read as facts, never copied). *(unverified)* marks
memory-only details.

## Contents

1. Byte order
2. Colour surface formats
3. Depth formats
4. Surface type: pitch vs swizzle
5. Texture registers
6. Texture formats
7. The remap word (CONTROL1)
8. Swizzled (Morton) layout
9. Tiling and compression
10. Zcull
11. Vertex attribute formats

## 1. Byte order

Everything the PPU writes is big-endian: vertex data, indices, texels, program words,
constants. A 32-bit `A8R8G8B8` texel sits in memory as bytes `A R G B`; read as a
little-endian u32 and byte-swapped it is `B G R A` bytes, which is
`VK_FORMAT_B8G8R8A8_UNORM`'s memory order. 16-bit components (half floats, `X16`,
`Y16_X16`, depth16) and 32-bit floats must be swapped *per component*, not per texel.
The VkFormats in `define-rsx-vk-formats` name the component layout only; the swap is the
upload path's job (TODO on main for vertex/index data).

## 2. Colour surface formats (`SET_SURFACE_FORMAT` bits 0..4)

| Value | GCM name | xspe VkFormat |
|---|---|---|
| 1 | `X1R5G5B5_Z1R5G5B5` | `A1R5G5B5_UNORM_PACK16` |
| 2 | `X1R5G5B5_O1R5G5B5` | `A1R5G5B5_UNORM_PACK16` |
| 3 | `R5G6B5` | `R5G6B5_UNORM_PACK16` |
| 4 | `X8R8G8B8_Z8R8G8B8` | `B8G8R8A8_UNORM` |
| 5 | `X8R8G8B8_O8R8G8B8` | `B8G8R8A8_UNORM` |
| 8 | `A8R8G8B8` | `B8G8R8A8_UNORM` |
| 9 | `B8` | `R8_UNORM` |
| 10 | `G8B8` | `R8G8_UNORM` |
| 11 | `F_W16Z16Y16X16` | `R16G16B16A16_SFLOAT` |
| 12 | `F_W32Z32Y32X32` | `R32G32B32A32_SFLOAT` |
| 13 | `F_X32` | `R32_SFLOAT` |
| 14 / 15 / 16 | `X8B8G8R8_Z8B8G8R8` / `X8B8G8R8_O8B8G8R8` / `A8B8G8R8` | `R8G8B8A8_UNORM` |

The `X..._Z...` / `X..._O...` pairs say whether the unused X bits are written as zero or
one. Reading a surface back as a texture must honour that.

## 3. Depth formats (`SET_SURFACE_FORMAT` bits 5..7)

`Z16` = 1, `Z24S8` = 2. `SET_CONTROL0` bit 12 makes the depth buffer hold floats
(`D16_FLOAT`, `D24_FLOAT`: the 24-bit float depth has an unusual encoding, *8-bit
exponent, 16-bit mantissa (unverified)*). xspe indexes `rsx-depth-vk-format` with
`depth + 4·float`: 1 → `D16_UNORM`, 2 → `D24_UNORM_S8_UINT`, 5 → `D32_SFLOAT`,
6 → `D32_SFLOAT_S8_UINT`. Hosts without `D24_UNORM_S8_UINT` (some AMD) need
`D32_SFLOAT_S8_UINT` and a conversion on readback.

Textures can sample depth surfaces as `DEPTH24_D8` (0x90), `DEPTH24_D8_FLOAT` (0x91),
`DEPTH16` (0x92), `DEPTH16_FLOAT` (0x93); with a compare function in
`SET_TEXTURE_ADDRESS` bits 28..31 they become shadow lookups. Games also alias a depth
surface as an `A8R8G8B8` texture to read the raw Z24S8 bits; an emulator must then
produce the packed bits, not a depth value.

## 4. Surface type

`SET_SURFACE_FORMAT` bits 8..11: `CELL_GCM_SURFACE_PITCH` = 1 (linear rows, pitch in the
PITCH registers; offsets aligned to 64), `CELL_GCM_SURFACE_SWIZZLE` = 2 (Morton
order; width/height given as log2 in bits 16..23 / 24..31; offset aligned to 128; used for
render-to-texture into swizzled textures). Antialias in bits 12..15:
`CENTER_1` 0, `DIAGONAL_CENTERED_2` 3, `SQUARE_CENTERED_4` 4, `SQUARE_ROTATED_4` 5
(xspe maps 3 → 2 samples, 4/5 → 4). A multisampled RSX surface stores samples as
wider pixels (2× or 4× the width/area) in memory, not as separate planes.

## 5. Texture registers (per texture unit i, base `0x1A00 + 0x20·i`)

| Word | Bits |
|---|---|
| OFFSET | byte offset in the location |
| FORMAT | location + 1 in 0..1 (1 local, 2 main), cubemap 2, border 3, dimension 4..7 (1, 2, 3), format 8..15 (with `LN` 0x20 and `UN` 0x40 or-ed in), mipmap count 16..31 |
| ADDRESS | wrap S 0..3, anisotropic bias 4..7, wrap T 8..11, unsigned remap 12..15, wrap R 16..19, gamma (sRGB per channel) 20..23, signed remap 24..27, depth compare function 28..31 |
| CONTROL0 | enable 31, min LOD 19..30 and max LOD 7..18 (4.8 unsigned fixed), max anisotropy 4..6, alpha kill 2 |
| CONTROL1 | remap (below) |
| FILTER | LOD bias 0..12 (signed 4.8), convolution 13..15, min filter 16..18, mag filter 24..26, A/R/G/B signed 28..31 |
| IMAGE_RECT | width 16..31, height 0..15 |
| BORDER_COLOR | A8R8G8B8 |
| CONTROL3 (`0x1840 + 4i`) | pitch 0..19, depth 20..31 (3D textures) |

Wrap modes: `WRAP` 1, `MIRROR` 2, `CLAMP_TO_EDGE` 3, `BORDER` 4, `CLAMP` 5,
`MIRROR_ONCE_CLAMP_TO_EDGE` 6, `MIRROR_ONCE_BORDER` 7, `MIRROR_ONCE_CLAMP` 8. Min filters
1..6 = nearest, linear, nearest-mip-nearest, linear-mip-nearest, nearest-mip-linear,
linear-mip-linear; 7 is the convolution filter (`CONVOLUTION_MIN`, kind in FILTER bits
13..15: quincunx 1, gaussian 2, quincunx-alt 3). Mag 1/2 = nearest/linear, 4 =
convolution.

`UN` (0x40) means unnormalised coordinates (texel units, like `texRECT`). `LN` (0x20)
means linear rows with the pitch in CONTROL3; without it (`SZ`) the texture is swizzled.
Compressed (DXT) textures are never swizzled: their blocks are laid out linearly even
without `LN`.

## 6. Texture formats (FORMAT bits 8..15 without LN/UN)

| Value | Name | Note |
|---|---|---|
| 0x81 | `B8` | single channel, shows up in the B (and replicated) slot |
| 0x82 | `A1R5G5B5` | |
| 0x83 | `A4R4G4B4` | |
| 0x84 | `R5G6B5` | |
| 0x85 | `A8R8G8B8` | the common case |
| 0x86 / 0x87 / 0x88 | `COMPRESSED_DXT1` / `DXT23` / `DXT45` | BC1/BC2/BC3; blocks little-endian *inside* (no swap) |
| 0x8B | `G8B8` | |
| 0x8D / 0x8E | `COMPRESSED_B8R8_G8R8` / `R8B8_R8G8` | packed 4:2:2 (YUV-like) formats |
| 0x8F | `R6G5B5` | |
| 0x90..0x93 | depth formats | see section 3 |
| 0x94 | `X16` | 16-bit, remapped in 16-bit blocks |
| 0x95 | `Y16_X16` | |
| 0x97 | `R5G5B5A1` | |
| 0x98 / 0x99 | `COMPRESSED_HILO8` / `HILO_S8` | two 8-bit channels (normal maps) |
| 0x9A | `W16_Z16_Y16_X16_FLOAT` | RGBA16F |
| 0x9B | `W32_Z32_Y32_X32_FLOAT` | RGBA32F |
| 0x9C | `X32_FLOAT` | |
| 0x9D | `D1R5G5B5` | |
| 0x9E | `D8R8G8B8` | X8R8G8B8 with alpha forced to one |
| 0x9F | `Y16_X16_FLOAT` | |

Per RPCS3's notes: the `B8R8_G8R8` family has a different code (0xAD/0xAE) in firmware
headers than in the hardware register, and float formats cannot be remapped on real
hardware.

## 7. The remap word (CONTROL1)

The low 16 bits are two 8-bit groups of four 2-bit fields, one per output channel in
the order **A, R, G, B** from the least significant end:

* bits 0..7: the source channel of each output (`FROM_A` 0, `FROM_R` 1, `FROM_G` 2,
  `FROM_B` 3);
* bits 8..15: what each output gets (`ZERO` 0, `ONE` 1, `REMAP` 2 = the selected source).

The identity is `0xAAE4` (all `REMAP`, sources A R G B). The high 16 bits are an
override used by the 16-bit-block formats (`X16`, `Y16_X16`, `HILO8`, `HILO_S8`): their
selectors are interpreted in 16-bit units, only the `0xE4` / `0x4E` patterns are valid, and
a flag in the high half switches the interleave from R-G-R-G to R-R-R-G. The float formats
ignore the remap (forced to identity on hardware, which also matters for `Y16_X16_FLOAT`).
ADDRESS bits 12..15 / 24..27 add the unsigned "biased" (`x·2 − 1`) and signed
"clamped" remaps. *(The field order is consistent with the identity value; confirm it
against RSXTexture.cpp before encoding a non-identity remap.)*

In Vulkan the remap becomes a `VkComponentMapping` on the image view (ZERO/ONE map to
`VK_COMPONENT_SWIZZLE_ZERO/ONE`), combined with the format's own channel order; formats
like `B8` need the remap applied after their native expansion.

## 8. Swizzled layout

A swizzled (`SZ`) texture or `SWIZZLE` surface stores texels in Morton (Z) order: the
address bits interleave x and y bits (x in the even positions starting from bit 0) for
as many bits as the *smaller* log2 dimension has; the remaining high bits come from the
larger dimension alone. 3D textures interleave x, y, z the same way. Every level of a
swizzled mip chain is itself swizzled, and levels are packed one after another. Swizzled
textures must have power-of-two sizes.

## 9. Tiling and compression

`cellGcmSetTileInfo` / `cellGcmBindTile` (15 tile regions, index 0..14) declare a region
of local (or main) memory as tiled, with a pitch from the table that
`cellGcmGetTiledPitchSize` serves, a compression mode (`CELL_GCM_COMPMODE_*`:
`C32_2X1` 7, `C32_2X2` 8, `Z32_SEPSTENCIL*` 9..12) and a base tag. Tiling is a memory
controller layout: the RSX and the PPU still address tiled regions *linearly*, so an
emulator can treat the data as pitch-linear. The exceptions are paths that see the raw
layout (RPCS3 models some readback cases; treat the raw tiled layout as *uncertain* and
verify before implementing it). Compression is invisible to software.

## 10. Zcull

`cellGcmBindZcull` (8 regions, index 0..7) attaches hierarchical-Z memory to a depth
surface (`CELL_GCM_ZCULL_Z16` 1, `Z24S8` 2; direction `LESS`/`GREATER`; alignment 4096 for
offset and cull start, 64×64 for size). It only accelerates; its visible effects are the
zcull statistics reports (`GET_REPORT` types 2..5) that some games read to decide
occlusion. An emulator may return plausible statistics (e.g. "everything visible")
rather than simulate zcull.

## 11. Vertex attribute formats (`SET_VERTEX_DATA_ARRAY_FORMAT`)

`type` (bits 0..3) and `size` (components, bits 4..7; 0 disables the array). xspe
keys `rsx-vertex-vk-format` on `type·16 + size`:

| Type | GCM | Meaning | VkFormat family |
|---|---|---|---|
| 1 | `S1` | signed 16-bit normalised | `R16..._SNORM` |
| 2 | `F` | 32-bit float | `R32..._SFLOAT` |
| 3 | `SF` | 16-bit float | `R16..._SFLOAT` |
| 4 | `UB` | unsigned 8-bit normalised | `R8..._UNORM` |
| 5 | `S32K` | signed 16-bit, not normalised | `R16..._SSCALED` |
| 6 | `CMP` | packed 11:11:10 signed normalised in one u32 *(unverified)* | no direct VkFormat: unpack in the shader |
| 7 | `UB256` | unsigned 8-bit, not normalised | `R8..._USCALED` |

Stride is bits 8..15 (0 means every vertex reads the same element, a constant
attribute), frequency bits 16..31 with `SET_FREQUENCY_DIVIDER_OPERATION` choosing divide
or modulo (instancing). Missing components default to (0, 0, 0, 1). The `UB` 4-component
layout is in memory order R G B A *(byte order of UB vs. D3DCOLOR-style BGRA is a known
source of swapped colours: verify per game)*. Arrays with a 3-component 8- or 16-bit
format are not universally supported as Vulkan vertex formats; check the device and
expand when needed.
