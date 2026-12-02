# RSX methods: addresses, arguments, state groups

The addresses are byte addresses in the method space of 64 KiB. An arrayed method has the address `base +
stride·i`. The names are the GCM names that `src/isa/rsx/*.lisp` uses. Search for a name there to see if the method
has semantics or is only a register. `src/isa/rsx/README.md` ("Coverage and TODO") gives the count.

The addresses agree with `src/isa/rsx/*.lisp` and with the `gcm_enums.h` file of RPCS3 (facts only). An argument layout with the
mark *(unverified)* comes from memory.

## Contents

1. Channel class NV406E and the methods of the GCM driver
2. NV4097 object, DMA contexts, notifies
3. Surfaces (render targets)
4. Viewport, scissor, clip, window
5. Depth, stencil, alpha, blend, colour mask, logic operation
6. Raster: cull, polygon mode, lines, points, shade model, restart
7. Vertex input: arrays, immediate values, indices, draws
8. Clears
9. Programs and textures
10. Semaphores, reports, zcull, conditional rendering
11. Other classes: NV0039, NV3062, NV309E, NV308A, NV3089

## 1. NV406E (channel) and the methods of the GCM driver

| Method | Address | Arguments and effect |
|---|---|---|
| `NV406E_SET_REFERENCE` | `0x0050` | the value for REF (control + 8), written when all the commands before it are complete |
| `NV406E_SET_CONTEXT_DMA_SEMAPHORE` | `0x0060` | the DMA object of the semaphore (`0x66606660` label area, `0xFEED0000` or `0xFEED0001` local or main) |
| `NV406E_SEMAPHORE_OFFSET` | `0x0064` | the byte offset in that object (16-byte alignment for labels) |
| `NV406E_SEMAPHORE_ACQUIRE` | `0x0068` | stop the FIFO until the word is equal to the value |
| `NV406E_SEMAPHORE_RELEASE` | `0x006C` | write the value (immediately, in FIFO order) |
| `GCM_FLIP_HEAD` | `0xE920 + 4·head` (2) | flip the head to the display buffer (bits 0..2) |
| `GCM_DRIVER_QUEUE` | `0xE940 + 4·i` (8) | queue display buffer VALUE for a flip of head i. The flip flags of the head get bit 30 (queued) and bit VALUE (no bit for VALUE ≥ 32). |
| `GCM_SET_USER_COMMAND` | `0xEB00` | it causes the user interrupt (`cellGcmSetUserHandler`). It is only a register in xspe (TODO). |
| `GCM_FLIP_COMMAND` | `0xFEAC` | the flip that `cellGcmSetFlipCommand` writes: the display buffer ID |

The `GCM_*` methods are methods of the driver and the hypervisor of the real system. In xspe, `nv406e.lisp` has
them. The flip sequences of libgcm also write and wait for labels. To find which labels, read `cellGcmSys.cpp` in a
checkout of RPCS3, as facts only.

## 2. NV4097 object and DMA contexts

| Method | Address | Notes |
|---|---|---|
| `NV4097_SET_OBJECT` | `0x0000` | the class binding at subchannel 0 (libgcm init) |
| `NV4097_NO_OPERATION` | `0x0100` | |
| `NV4097_NOTIFY` | `0x0104` | |
| `NV4097_WAIT_FOR_IDLE` | `0x0110` | |
| `NV4097_SET_CONTEXT_DMA_NOTIFIES` | `0x0180` | |
| `NV4097_SET_CONTEXT_DMA_A` / `_B` | `0x0184` / `0x0188` | texture DMA contexts (the format word of each texture also holds the location) |
| `NV4097_SET_CONTEXT_DMA_COLOR_B` | `0x018C` | |
| `NV4097_SET_CONTEXT_DMA_COLOR_A` | `0x0194` | |
| `NV4097_SET_CONTEXT_DMA_ZETA` | `0x0198` | |
| `NV4097_SET_CONTEXT_DMA_VERTEX_A` / `_B` | `0x019C` / `0x01A0` | |
| `NV4097_SET_CONTEXT_DMA_SEMAPHORE` | `0x01A4` | for the semaphore releases of NV4097 |
| `NV4097_SET_CONTEXT_DMA_REPORT` | `0x01A8` | `0x66626660` (reports) or local |
| `NV4097_SET_CONTEXT_DMA_COLOR_C` / `_D` | `0x01B4` / `0x01B8` | |

## 3. Surfaces

| Method | Address | Arguments |
|---|---|---|
| `SET_SURFACE_CLIP_HORIZONTAL` / `_VERTICAL` | `0x0200` / `0x0204` | x in 0..15, width in 16..31 (y and height in the same bits) |
| `SET_SURFACE_FORMAT` | `0x0208` | Bits: colour 0..4, depth 5..7, type 8..11 (1 pitch, 2 swizzle), antialias 12..15. Bits 16..23 and 24..31 hold the log2 width and the log2 height. Only swizzled surfaces use the log2 sizes. |
| `SET_SURFACE_PITCH_A` | `0x020C` | |
| `SET_SURFACE_COLOR_AOFFSET` | `0x0210` | |
| `SET_SURFACE_ZETA_OFFSET` | `0x0214` | |
| `SET_SURFACE_COLOR_BOFFSET` | `0x0218` | |
| `SET_SURFACE_PITCH_B` | `0x021C` | |
| `SET_SURFACE_COLOR_TARGET` | `0x0220` | `NONE` 0, `0` 1, `1` 2, `MRT1` 0x13 (A and B), `MRT2` 0x17 (A to C), `MRT3` 0x1F (A to D) |
| `SET_SURFACE_PITCH_Z` | `0x022C` | |
| `SET_SURFACE_PITCH_C` / `_D` | `0x0280` / `0x0284` | |
| `SET_SURFACE_COLOR_COFFSET` / `_DOFFSET` | `0x0288` / `0x028C` | |
| `SET_CONTROL0` | `0x03B0` | bit 12: the depth buffer holds floats (`D24_FLOAT` / `D16_FLOAT`) |
| `SET_ANTI_ALIASING_CONTROL` | `0x1D7C` | enable, alpha to coverage, alpha to one, sample mask *(for the layout, see the method in `nv4097.lisp`)* |

`rsx-derive-surface` (`nv4097.lisp`) makes each attachment again from all of these registers. It also makes the
format, the depth target, the sample count and the render area.

## 4. Viewport, scissor, clip, window

| Method | Address | Arguments |
|---|---|---|
| `SET_VIEWPORT_HORIZONTAL` / `_VERTICAL` | `0x0A00` / `0x0A04` | x and width, y and height (16 + 16 bits) |
| `SET_VIEWPORT_OFFSET` | `0x0A20` (4 floats) | the x, y, z and w offsets |
| `SET_VIEWPORT_SCALE` | `0x0A30` (4 floats) | the x, y, z and w scales (y is usually negative, for a GL-style origin) |
| `SET_SCISSOR_HORIZONTAL` / `_VERTICAL` | `0x08C0` / `0x08C4` | x and width, y and height |
| `SET_CLIP_MIN` / `SET_CLIP_MAX` | `0x0394` / `0x0398` | the depth range (floats) |
| `SET_WINDOW_OFFSET` | `0x02B8` | x 0..15, y 16..31 |
| `SET_SHADER_WINDOW` | `0x1D88` | window height 0..11, origin (top or bottom) 12..15, pixel centre (half or integer) 16..19 *(unverified bit split)* |
| `SET_USER_CLIP_PLANE_CONTROL` | `0x1478` | six fields of 4 bits: disable, less than, greater or equal |

The RSX applies the viewport scale and offset *after* the vertex program. Many games put the transform in the vertex
program, and set a scale that is almost the identity. The final Y direction comes from the window origin and the
sign of the y scale.

## 5. Depth, stencil, alpha, blend, colour mask, logic operation

| Method | Address | Notes |
|---|---|---|
| `SET_DITHER_ENABLE` | `0x0300` | |
| `SET_ALPHA_TEST_ENABLE` / `SET_ALPHA_FUNC` / `SET_ALPHA_REF` | `0x0304` / `0x0308` / `0x030C` | GL compare values `0x200..0x207`. The reference has 8 bits (or FP16 with float targets). |
| `SET_BLEND_ENABLE` | `0x0310` | target 0 |
| `SET_BLEND_FUNC_SFACTOR` / `_DFACTOR` | `0x0314` / `0x0318` | RGB in 0..15, alpha in 16..31 (GL factor values) |
| `SET_BLEND_COLOR` | `0x031C` | A8R8G8B8 (`SET_BLEND_COLOR2` holds the high half for FP16) |
| `SET_BLEND_EQUATION` | `0x0320` | RGB 0..15, alpha 16..31. The RSX adds the signed variants `0xF005..0xF007`. |
| `SET_COLOR_MASK` | `0x0324` | The bytes B G R A are flags of 0 or 1, and `0x01010101` writes all channels. Bit order: B in 0..7, G 8..15, R 16..23, A 24..31. |
| `SET_STENCIL_TEST_ENABLE` | `0x0328` | |
| `SET_STENCIL_MASK`, `_FUNC`, `_FUNC_REF`, `_FUNC_MASK`, `_OP_FAIL`, `_OP_ZFAIL`, `_OP_ZPASS` | `0x032C..0x0344` | front face |
| `SET_TWO_SIDED_STENCIL_TEST_ENABLE` | `0x0348` | when off, the back face uses the front values |
| `SET_BACK_STENCIL_*` | `0x034C..0x0364` | back face |
| `SET_SHADE_MODE` | `0x0368` | `0x1D00` flat, `0x1D01` smooth |
| `SET_BLEND_ENABLE_MRT` | `0x036C` | bits 1..3: targets B to D |
| `SET_COLOR_MASK_MRT` | `0x0370` | 4 bits for each extra target |
| `SET_LOGIC_OP_ENABLE` / `SET_LOGIC_OP` | `0x0374` / `0x0378` | GL logic operation values `0x1500..0x150F` |
| `SET_DEPTH_BOUNDS_TEST_ENABLE`, `_MIN`, `_MAX` | `0x0380`, `0x0384`, `0x0388` | |
| `SET_POLY_OFFSET_FILL_ENABLE` | `0x0A68` | (the point and line enables are at `0x0A60` and `0x0A64`) |
| `SET_DEPTH_FUNC` / `SET_DEPTH_MASK` / `SET_DEPTH_TEST_ENABLE` | `0x0A6C` / `0x0A70` / `0x0A74` | games often write all three with one header that increments |
| `SET_POLYGON_OFFSET_SCALE_FACTOR` / `_BIAS` | `0x0A78` / `0x0A7C` | floats |

Stencil operations use GL values: `KEEP 0x1E00`, `REPLACE 0x1E01`, `INCR 0x1E02`, `DECR 0x1E03`, `INVERT 0x150A`,
`INCR_WRAP 0x8507`, `DECR_WRAP 0x8508`, `ZERO 0`. The `define-rsx-enum` forms in `defrsx.lisp` give the full maps.

## 6. Raster

| Method | Address | Notes |
|---|---|---|
| `SET_LINE_WIDTH` | `0x03B8` | 6.3 fixed point *(unverified)* |
| `SET_LINE_SMOOTH_ENABLE` | `0x03BC` | |
| `SET_CULL_FACE` / `SET_FRONT_FACE` | `0x1830` / `0x1834` | `0x404` front, `0x405` back, `0x408` both. `0x900` CW, `0x901` CCW. |
| `SET_POLY_SMOOTH_ENABLE` | `0x1838` | |
| `SET_CULL_FACE_ENABLE` | `0x183C` | |
| `SET_FRONT_POLYGON_MODE` / `SET_BACK_POLYGON_MODE` | `0x1828` / `0x182C` | `0x1B00` point, `0x1B01` line, `0x1B02` fill |
| `SET_POLYGON_STIPPLE` (and the pattern) | `0x147C` | |
| `SET_ZMIN_MAX_CONTROL` | `0x1D78` | depth clamp and clip control |
| `SET_RESTART_INDEX_ENABLE` / `SET_RESTART_INDEX` | `0x1DAC` / `0x1DB0` | any index value, not only all ones |
| `SET_LINE_STIPPLE` / `_PATTERN` | `0x1DB4` / `0x1DB8` | |
| `SET_POINT_SIZE` | `0x1EE0` | float |
| `SET_POINT_PARAMS_ENABLE` / `SET_POINT_SPRITE_CONTROL` | `0x1EE4` / `0x1EE8` | sprite enable, the mode of the r coordinate, and which texture coordinates the RSX replaces |
| `SET_SPECULAR_ENABLE`, `SET_TWO_SIDE_LIGHT_EN`, `SET_FLAT_SHADE_OP` | `0x1428`, `0x142C`, `0x1454` | |
| `SET_FOG_MODE` / `SET_FOG_PARAMS` | `0x08CC` / `0x08D0` | fog is a fixed function after the fragment program |

## 7. Vertex input

| Method | Address | Arguments |
|---|---|---|
| `SET_VERTEX_DATA_ARRAY_OFFSET` | `0x1680 + 4i` (16) | offset 0..30, location in bit 31 |
| `SET_VERTEX_DATA_BASE_OFFSET` | `0x1738` | the RSX adds it to each array offset |
| `SET_VERTEX_DATA_BASE_INDEX` | `0x173C` | the RSX adds it to each index of an indexed draw |
| `SET_VERTEX_DATA_ARRAY_FORMAT` | `0x1740 + 4i` (16) | type 0..3, size (components, 0 = off) 4..7, stride 8..15, frequency 16..31 |
| `SET_FREQUENCY_DIVIDER_OPERATION` | `0x1FC0` | for each attribute: the frequency is a divider or a modulo |
| `SET_VERTEX_DATA_SCALED4S_M` | `0x0A80` | immediate attribute values (16 × 8 bytes) |
| `SET_VERTEX_DATA2F_M` | `0x1880` | immediate values (16 × 8 bytes) |
| `SET_VERTEX_DATA4UB_M` | `0x1940` | immediate values (16 × 4 bytes) |
| `SET_VERTEX_DATA4F_M` | `0x1C00` | Immediate values (16 × 16 bytes). A write of component w of attribute 0 can send a vertex inside BEGIN and END. |
| `INVALIDATE_VERTEX_CACHE_FILE` / `_FILE` | `0x1710` / `0x1714` | cache flushes: libgcm sends them when vertex data changes in place |
| `SET_BEGIN_END` | `0x1808` | primitive 1..10 (points, lines, line loop, line strip, triangles, strip, fan, quads, quad strip, polygon), or 0 = end |
| `ARRAY_ELEMENT16` / `ARRAY_ELEMENT32` | `0x180C` / `0x1810` | inline indices (two of 16 bits in each word, or one of 32 bits) |
| `DRAW_ARRAYS` | `0x1814` | first 0..23, count − 1 in 24..31 (a header with no increment, and many words) |
| `INLINE_ARRAY` | `0x1818` | vertex data inline in the FIFO, in the layout of the array formats |
| `SET_INDEX_ARRAY_ADDRESS` | `0x181C` | offset |
| `SET_INDEX_ARRAY_DMA` | `0x1820` | location in bit 0 (0 local, 1 main), type in 4..7 (0 u32, 1 u16) |
| `DRAW_INDEX_ARRAY` | `0x1824` | first 0..23, count − 1 in 24..31 |
| `SET_VERTEX_ATTRIB_INPUT_MASK` / `_OUTPUT_MASK` | `0x1FF0` / `0x1FF4` | the attributes that the vertex program reads, and the outputs that it writes (the fragment side needs the output mask) |

## 8. Clears

| Method | Address | Arguments |
|---|---|---|
| `SET_ZSTENCIL_CLEAR_VALUE` | `0x1D8C` | Z24 in 8..31 with S8 in 0..7, or Z16 in 0..15 |
| `SET_COLOR_CLEAR_VALUE` | `0x1D90` | A8R8G8B8 |
| `CLEAR_SURFACE` | `0x1D94` | bit 0 depth, bit 1 stencil, bits 4..7 R G B A |
| `SET_CLEAR_RECT_HORIZONTAL` / `_VERTICAL` | `0x1D98` / `0x1D9C` | x and width, y and height |

A clear obeys the colour mask *bits in its argument*, not `SET_COLOR_MASK`. The effect of the scissor on a clear is
a known special case. Read the notes of RPCS3 before you decide about it.

## 9. Programs and textures

| Method | Address | Arguments |
|---|---|---|
| `SET_SHADER_PROGRAM` | `0x08E4` | location + 1 in bits 0..1, the offset of the fragment program above it (bits 2..31) |
| `SET_TRANSFORM_PROGRAM` | `0x0B80` (32 words) | Program words, four for each instruction. The load slot moves forward after each fourth word. |
| `SET_SHADER_CONTROL` | `0x1D60` | depth export `0x0E`, 32-bit exports `0x40`, the register count in the high bits |
| `SET_SHADER_PACKER` | `0x1FEC` | |
| `SET_TRANSFORM_PROGRAM_LOAD` | `0x1E9C` | the slot for the upload |
| `SET_TRANSFORM_PROGRAM_START` | `0x1EA0` | the slot where the program starts |
| `SET_TRANSFORM_TIMEOUT` | `0x1EF8` | |
| `SET_TRANSFORM_CONSTANT_LOAD` | `0x1EFC` | the constant index for the next upload |
| `SET_TRANSFORM_CONSTANT` | `0x1F00` (32 words) | 8 vec4 for each header. In xspe, the load index does not move between headers *(examine libgcm streams if it is important)*. |
| `SET_TEXTURE_OFFSET` | `0x1A00 + 0x20·i` (16) | |
| `SET_TEXTURE_FORMAT` | `0x1A04 + 0x20·i` | see `formats.md` |
| `SET_TEXTURE_ADDRESS` | `0x1A08 + 0x20·i` | wrap modes, remap signs, gamma, depth compare |
| `SET_TEXTURE_CONTROL0` | `0x1A0C + 0x20·i` | enable, LOD clamp, anisotropy, alpha kill |
| `SET_TEXTURE_CONTROL1` | `0x1A10 + 0x20·i` | the **remap** word |
| `SET_TEXTURE_FILTER` | `0x1A14 + 0x20·i` | bias, convolution, min and mag filters, sign bits |
| `SET_TEXTURE_IMAGE_RECT` | `0x1A18 + 0x20·i` | width 16..31, height 0..15 |
| `SET_TEXTURE_BORDER_COLOR` | `0x1A1C + 0x20·i` | |
| `SET_TEXTURE_CONTROL2` | `0x0B00 + 4i` | quality bits for anisotropic and isotropic filters (xspe does not model it) |
| `SET_TEX_COORD_CONTROL` | `0x0B40 + 4i` | 2D as 3D, centroid |
| `SET_TEXTURE_CONTROL3` | `0x1840 + 4i` | pitch 0..19, depth 20..31 |
| `SET_VERTEX_TEXTURE_OFFSET` and the next words | `0x0900 + 0x20·i` (4) | Vertex textures. The word order is offset, format, address, control0, control3, filter, image rect, border (`texture.lisp`). |

## 10. Semaphores, reports, zcull, conditional rendering

| Method | Address | Arguments |
|---|---|---|
| `SET_SEMAPHORE_OFFSET` | `0x1D6C` | the offset in the semaphore DMA object of NV4097 |
| `BACK_END_WRITE_SEMAPHORE_RELEASE` | `0x1D70` | after all the rendering before it. The RSX swaps bytes 0 and 2 of the value. |
| `TEXTURE_READ_SEMAPHORE_RELEASE` | `0x1D74` | after the texture reads before it |
| `CLEAR_REPORT_VALUE` | `0x17C8` | 1 zpass, 2 and more zcull statistics |
| `SET_ZPASS_PIXEL_COUNT_ENABLE` | `0x17CC` | occlusion count on or off |
| `GET_REPORT` | `0x1800` | type in 24..31, offset in 0..23 |
| `SET_ZCULL_STATS_ENABLE` | `0x1804` | |
| `SET_ZCULL_EN` | `0x1D84` | |
| `SET_RENDER_ENABLE` | `0x1E98` | conditional rendering on a report: the mode in 24..31, the report offset below it *(unverified)* |
| `SET_ZCULL_CONTROL0` / `1` | `0x1EA4` / `0x1EA8` | |

## 11. Other classes

| Class (base) | Role | Important methods |
|---|---|---|
| NV0039 (`0x2000`) | memory to memory copy | `OFFSET_IN 0x230C`, `OFFSET_OUT 0x2310`, `PITCH_IN/OUT 0x2314/0x2318`, `LINE_LENGTH_IN 0x231C`, `LINE_COUNT 0x2320`. Also `FORMAT 0x2324` (the input and output element strides) and `BUFFER_NOTIFY 0x2328` (it starts the copy). The DMA objects are at `0x2184` and `0x2188`. |
| NV3062 (`0x6000`) | 2D surface (the destination of NV308A and NV3089) | `SET_COLOR_FORMAT 0x6300`, `SET_PITCH 0x6304` (source 0..15, destination 16..31), `SET_OFFSET_SOURCE/DESTIN 0x6308/0x630C` |
| NV309E (`0x8000`) | swizzled surface | `SET_FORMAT 0x8300` (format and log2 sizes), `SET_OFFSET 0x8304` |
| NV308A (`0xA000`) | image from the CPU (inline pixels) | `POINT 0xA304`, `SIZE_OUT 0xA308`, `SIZE_IN 0xA30C`, `COLOR 0xA400 + 4i` (up to 0x700 words) |
| NV3089 (`0xC000`) | scaled image (stretch blit, format conversion) | `SET_CONTEXT_SURFACE 0xC198`, `SET_COLOR_FORMAT 0xC300`, `SET_OPERATION 0xC304`, `CLIP_POINT/SIZE`, `IMAGE_OUT_POINT/SIZE 0xC310/0xC314`. Also `DS_DX/DT_DY 0xC318/0xC31C` (12.20 fixed point), and the input image at `0xC400` and after. |

Games use NV308A to put the constants of a fragment program into its microcode in memory (as
`cellGcmSetFragmentProgramParameter` does). They use NV0039 for buffer copies. They use NV3089 for resolves,
downscales and format conversions, also for writes into swizzled NV309E surfaces.
