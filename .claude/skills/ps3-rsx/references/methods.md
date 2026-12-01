# RSX methods: addresses, arguments, state groups

Byte addresses in the 64 KiB method space. "Arrayed" methods are written `base +
stride·i`. Names are the GCM spellings that `src/isa/rsx/*.lisp` uses; grep them there to see
which already have semantics (93 of 210 named NV4097 methods on main) and which are only
registers. Addresses were checked against `src/isa/rsx/*.lisp` and RPCS3's `gcm_enums.h`
(facts only). Argument layouts marked *(unverified)* are from memory.

## Contents

1. Channel class NV406E and the GCM driver methods
2. NV4097 object, DMA contexts, notifies
3. Surfaces (render targets)
4. Viewport, scissor, clip, window
5. Depth, stencil, alpha, blend, colour mask, logic op
6. Raster: cull, polygon mode, lines, points, shading, restart
7. Vertex input: arrays, immediates, indices, draws
8. Clears
9. Programs and textures
10. Semaphores, reports, zcull, conditional rendering
11. Other classes: NV0039, NV3062, NV309E, NV308A, NV3089

## 1. NV406E (channel) and GCM driver methods

| Method | Addr | Arguments / effect |
|---|---|---|
| `NV406E_SET_REFERENCE` | `0x0050` | value written to REF (control + 8) once prior commands are done |
| `NV406E_SET_CONTEXT_DMA_SEMAPHORE` | `0x0060` | DMA object of the semaphore (`0x66606660` label area, `0xFEED0000`/`0001` local/main) |
| `NV406E_SEMAPHORE_OFFSET` | `0x0064` | byte offset in that object (16-byte aligned for labels) |
| `NV406E_SEMAPHORE_ACQUIRE` | `0x0068` | stall the FIFO until the word equals the value |
| `NV406E_SEMAPHORE_RELEASE` | `0x006C` | write the value (immediately, in FIFO order) |
| `GCM_FLIP_HEAD` | `0xE920 + 4·head` (2) | flip head to display buffer (bits 0..2) |
| `GCM_DRIVER_QUEUE` | `0xE940 + 4·i` (8) | display-buffer preparation (TODO on main) |
| `GCM_SET_USER_COMMAND` | `0xEB00` | raises the user interrupt (`cellGcmSetUserHandler`) |
| `GCM_FLIP_COMMAND` | `0xFEAC` | the flip `cellGcmSetFlipCommand` writes: display buffer id |

The `GCM_*` methods are driver/hypervisor methods of the real system (xspe handles
them in `nv406e.lisp`). Libgcm's flip sequences also involve label writes and waits;
RPCS3's `cellGcmSys.cpp` is the place to read which ones, as facts.

## 2. NV4097 object and DMA contexts

| Method | Addr | Notes |
|---|---|---|
| `NV4097_SET_OBJECT` | `0x0000` | class binding at subchannel 0 (libgcm init) |
| `NV4097_NO_OPERATION` | `0x0100` | |
| `NV4097_NOTIFY` | `0x0104` | |
| `NV4097_WAIT_FOR_IDLE` | `0x0110` | |
| `NV4097_SET_CONTEXT_DMA_NOTIFIES` | `0x0180` | |
| `NV4097_SET_CONTEXT_DMA_A` / `_B` | `0x0184` / `0x0188` | texture DMA contexts (location also lives in each texture's format word) |
| `NV4097_SET_CONTEXT_DMA_COLOR_B` | `0x018C` | |
| `NV4097_SET_CONTEXT_DMA_COLOR_A` | `0x0194` | |
| `NV4097_SET_CONTEXT_DMA_ZETA` | `0x0198` | |
| `NV4097_SET_CONTEXT_DMA_VERTEX_A` / `_B` | `0x019C` / `0x01A0` | |
| `NV4097_SET_CONTEXT_DMA_SEMAPHORE` | `0x01A4` | for the NV4097 semaphore releases |
| `NV4097_SET_CONTEXT_DMA_REPORT` | `0x01A8` | `0x66626660` (reports) or local |
| `NV4097_SET_CONTEXT_DMA_COLOR_C` / `_D` | `0x01B4` / `0x01B8` | |

## 3. Surfaces

| Method | Addr | Arguments |
|---|---|---|
| `SET_SURFACE_CLIP_HORIZONTAL` / `_VERTICAL` | `0x0200` / `0x0204` | x in 0..15, width in 16..31 (same for y/height) |
| `SET_SURFACE_FORMAT` | `0x0208` | colour 0..4, depth 5..7, type 8..11 (1 pitch, 2 swizzle), antialias 12..15, log2 width 16..23, log2 height 24..31 (the log2 sizes matter for swizzled surfaces) |
| `SET_SURFACE_PITCH_A` | `0x020C` | |
| `SET_SURFACE_COLOR_AOFFSET` | `0x0210` | |
| `SET_SURFACE_ZETA_OFFSET` | `0x0214` | |
| `SET_SURFACE_COLOR_BOFFSET` | `0x0218` | |
| `SET_SURFACE_PITCH_B` | `0x021C` | |
| `SET_SURFACE_COLOR_TARGET` | `0x0220` | `NONE` 0, `0` 1, `1` 2, `MRT1` 0x13 (A+B), `MRT2` 0x17 (A..C), `MRT3` 0x1F (A..D) |
| `SET_SURFACE_PITCH_Z` | `0x022C` | |
| `SET_SURFACE_PITCH_C` / `_D` | `0x0280` / `0x0284` | |
| `SET_SURFACE_COLOR_COFFSET` / `_DOFFSET` | `0x0288` / `0x028C` | |
| `SET_CONTROL0` | `0x03B0` | bit 12: depth buffer holds floats (`D24_FLOAT` / `D16_FLOAT`) |
| `SET_ANTI_ALIASING_CONTROL` | `0x1D7C` | enable, alpha-to-coverage, alpha-to-one, sample mask *(layout: see the method in nv4097.lisp)* |

`rsx-derive-surface` (nv4097.lisp) rebuilds every attachment, its format, the depth
target, the sample count and the render area from all of these.

## 4. Viewport, scissor, clip, window

| Method | Addr | Arguments |
|---|---|---|
| `SET_VIEWPORT_HORIZONTAL` / `_VERTICAL` | `0x0A00` / `0x0A04` | x/width, y/height (16 + 16 bits) |
| `SET_VIEWPORT_OFFSET` | `0x0A20` (4 floats) | x y z w offset |
| `SET_VIEWPORT_SCALE` | `0x0A30` (4 floats) | x y z w scale (y is usually negative: GL-style origin) |
| `SET_SCISSOR_HORIZONTAL` / `_VERTICAL` | `0x08C0` / `0x08C4` | x/width, y/height |
| `SET_CLIP_MIN` / `SET_CLIP_MAX` | `0x0394` / `0x0398` | depth range (floats) |
| `SET_WINDOW_OFFSET` | `0x02B8` | x 0..15, y 16..31 |
| `SET_SHADER_WINDOW` | `0x1D88` | window height 0..11, origin (top/bottom) bits 12..15, pixel centre (half/integer) 16..19 *(unverified bit split)* |
| `SET_USER_CLIP_PLANE_CONTROL` | `0x1478` | six 4-bit fields: disable / less-than / greater-or-equal |

The viewport transform is done with the viewport scale/offset *after* the vertex program;
many games instead bake the transform into the vertex program and set an identity-like
scale. The final Y direction depends on the window origin and the sign of the y scale.

## 5. Depth, stencil, alpha, blend, colour mask, logic op

| Method | Addr | Notes |
|---|---|---|
| `SET_DITHER_ENABLE` | `0x0300` | |
| `SET_ALPHA_TEST_ENABLE` / `SET_ALPHA_FUNC` / `SET_ALPHA_REF` | `0x0304` / `0x0308` / `0x030C` | GL compare values `0x200..0x207`; ref is 8-bit (or FP16 with float targets) |
| `SET_BLEND_ENABLE` | `0x0310` | target 0 |
| `SET_BLEND_FUNC_SFACTOR` / `_DFACTOR` | `0x0314` / `0x0318` | RGB in 0..15, alpha in 16..31 (GL factor values) |
| `SET_BLEND_COLOR` | `0x031C` | A8R8G8B8 (`SET_BLEND_COLOR2` holds the FP16 high half) |
| `SET_BLEND_EQUATION` | `0x0320` | RGB 0..15, alpha 16..31; adds signed variants `0xF005..0xF007` |
| `SET_COLOR_MASK` | `0x0324` | bytes B G R A as 0/1 flags: `0x01010101` all on (bit order: B in 0..7, G 8..15, R 16..23, A 24..31) |
| `SET_STENCIL_TEST_ENABLE` | `0x0328` | |
| `SET_STENCIL_MASK`, `_FUNC`, `_FUNC_REF`, `_FUNC_MASK`, `_OP_FAIL`, `_OP_ZFAIL`, `_OP_ZPASS` | `0x032C..0x0344` | front face |
| `SET_TWO_SIDED_STENCIL_TEST_ENABLE` | `0x0348` | off: back face uses the front values |
| `SET_BACK_STENCIL_*` | `0x034C..0x0364` | back face |
| `SET_SHADE_MODE` | `0x0368` | `0x1D00` flat, `0x1D01` smooth |
| `SET_BLEND_ENABLE_MRT` | `0x036C` | bits 1..3: targets B..D |
| `SET_COLOR_MASK_MRT` | `0x0370` | 4 bits per extra target |
| `SET_LOGIC_OP_ENABLE` / `SET_LOGIC_OP` | `0x0374` / `0x0378` | GL logic op values `0x1500..0x150F` |
| `SET_DEPTH_BOUNDS_TEST_ENABLE`, `_MIN`, `_MAX` | `0x0380`, `0x0384`, `0x0388` | |
| `SET_POLY_OFFSET_FILL_ENABLE` | `0x0A68` | (point/line enables at `0x0A60`/`0x0A64`) |
| `SET_DEPTH_FUNC` / `SET_DEPTH_MASK` / `SET_DEPTH_TEST_ENABLE` | `0x0A6C` / `0x0A70` / `0x0A74` | incrementing write of all three is common |
| `SET_POLYGON_OFFSET_SCALE_FACTOR` / `_BIAS` | `0x0A78` / `0x0A7C` | floats |

Stencil ops use GL values (`KEEP 0x1E00`, `REPLACE 0x1E01`, `INCR 0x1E02`, `DECR 0x1E03`,
`INVERT 0x150A`, `INCR_WRAP 0x8507`, `DECR_WRAP 0x8508`, `ZERO 0`). The full maps are
the `define-rsx-enum` forms in `defrsx.lisp`.

## 6. Raster

| Method | Addr | Notes |
|---|---|---|
| `SET_LINE_WIDTH` | `0x03B8` | 6.3 fixed point *(unverified)* |
| `SET_LINE_SMOOTH_ENABLE` | `0x03BC` | |
| `SET_CULL_FACE` / `SET_FRONT_FACE` | `0x1830` / `0x1834` | `0x404` front, `0x405` back, `0x408` both; `0x900` CW, `0x901` CCW |
| `SET_POLY_SMOOTH_ENABLE` | `0x1838` | |
| `SET_CULL_FACE_ENABLE` | `0x183C` | |
| `SET_FRONT_POLYGON_MODE` / `SET_BACK_POLYGON_MODE` | `0x1828` / `0x182C` | `0x1B00` point, `0x1B01` line, `0x1B02` fill |
| `SET_POLYGON_STIPPLE` (+ pattern) | `0x147C` | |
| `SET_ZMIN_MAX_CONTROL` | `0x1D78` | depth clamp / clip control |
| `SET_RESTART_INDEX_ENABLE` / `SET_RESTART_INDEX` | `0x1DAC` / `0x1DB0` | any index value, not just all-ones |
| `SET_LINE_STIPPLE` / `_PATTERN` | `0x1DB4` / `0x1DB8` | |
| `SET_POINT_SIZE` | `0x1EE0` | float |
| `SET_POINT_PARAMS_ENABLE` / `SET_POINT_SPRITE_CONTROL` | `0x1EE4` / `0x1EE8` | sprite enable, r-coordinate mode, which texcoords get replaced |
| `SET_SPECULAR_ENABLE`, `SET_TWO_SIDE_LIGHT_EN`, `SET_FLAT_SHADE_OP` | `0x1428`, `0x142C`, `0x1454` | |
| `SET_FOG_MODE` / `SET_FOG_PARAMS` | `0x08CC` / `0x08D0` | fog is fixed function after the fragment program |

## 7. Vertex input

| Method | Addr | Arguments |
|---|---|---|
| `SET_VERTEX_DATA_ARRAY_OFFSET` | `0x1680 + 4i` (16) | offset 0..30, location in bit 31 |
| `SET_VERTEX_DATA_BASE_OFFSET` | `0x1738` | added to every array offset |
| `SET_VERTEX_DATA_BASE_INDEX` | `0x173C` | added to every index of an indexed draw |
| `SET_VERTEX_DATA_ARRAY_FORMAT` | `0x1740 + 4i` (16) | type 0..3, size (components, 0 = disabled) 4..7, stride 8..15, frequency 16..31 |
| `SET_FREQUENCY_DIVIDER_OPERATION` | `0x1FC0` | per attribute: frequency is a divider or a modulo |
| `SET_VERTEX_DATA_SCALED4S_M` | `0x0A80` | immediate attribute values (16 × 8 bytes) |
| `SET_VERTEX_DATA2F_M` | `0x1880` | immediate (16 × 8 bytes) |
| `SET_VERTEX_DATA4UB_M` | `0x1940` | immediate (16 × 4 bytes) |
| `SET_VERTEX_DATA4F_M` | `0x1C00` | immediate (16 × 16 bytes); writing component w of attribute 0 can emit a vertex inside BEGIN/END |
| `INVALIDATE_VERTEX_CACHE_FILE` / `_FILE` | `0x1710` / `0x1714` | cache flushes: libgcm emits them when vertex data changed in place |
| `SET_BEGIN_END` | `0x1808` | primitive 1..10 (points, lines, line loop, line strip, triangles, strip, fan, quads, quad strip, polygon) or 0 = end |
| `ARRAY_ELEMENT16` / `ARRAY_ELEMENT32` | `0x180C` / `0x1810` | inline indices (two 16-bit per word, or one 32-bit) |
| `DRAW_ARRAYS` | `0x1814` | first 0..23, count − 1 in 24..31 (non-increment header, many words) |
| `INLINE_ARRAY` | `0x1818` | vertex data inline in the FIFO, laid out by the array formats |
| `SET_INDEX_ARRAY_ADDRESS` | `0x181C` | offset |
| `SET_INDEX_ARRAY_DMA` | `0x1820` | location in bit 0 (0 local, 1 main), type in 4..7 (0 u32, 1 u16) |
| `DRAW_INDEX_ARRAY` | `0x1824` | first 0..23, count − 1 in 24..31 |
| `SET_VERTEX_ATTRIB_INPUT_MASK` / `_OUTPUT_MASK` | `0x1FF0` / `0x1FF4` | which attributes the VP reads / which outputs it writes (the fragment side relies on the output mask) |

## 8. Clears

| Method | Addr | Arguments |
|---|---|---|
| `SET_ZSTENCIL_CLEAR_VALUE` | `0x1D8C` | Z24 in 8..31 with S8 in 0..7, or Z16 in 0..15 |
| `SET_COLOR_CLEAR_VALUE` | `0x1D90` | A8R8G8B8 |
| `CLEAR_SURFACE` | `0x1D94` | bit 0 depth, bit 1 stencil, bits 4..7 R G B A |
| `SET_CLEAR_RECT_HORIZONTAL` / `_VERTICAL` | `0x1D98` / `0x1D9C` | x/width, y/height |

Clears respect the colour mask *bits in the argument*, not `SET_COLOR_MASK`; scissor
interaction is a known corner (check RPCS3's notes before assuming either way).

## 9. Programs and textures

| Method | Addr | Arguments |
|---|---|---|
| `SET_SHADER_PROGRAM` | `0x08E4` | location + 1 in bits 0..1, the fragment program offset above (bits 2..31) |
| `SET_TRANSFORM_PROGRAM` | `0x0B80` (32 words) | program words; four per instruction, the load slot advances after each 4th |
| `SET_SHADER_CONTROL` | `0x1D60` | depth export `0x0E`, 32-bit exports `0x40`, register count in high bits |
| `SET_SHADER_PACKER` | `0x1FEC` | |
| `SET_TRANSFORM_PROGRAM_LOAD` | `0x1E9C` | slot to upload to |
| `SET_TRANSFORM_PROGRAM_START` | `0x1EA0` | slot to start from |
| `SET_TRANSFORM_TIMEOUT` | `0x1EF8` | |
| `SET_TRANSFORM_CONSTANT_LOAD` | `0x1EFC` | constant index for the next upload |
| `SET_TRANSFORM_CONSTANT` | `0x1F00` (32 words) | 8 vec4 per header; in xspe the load index does not advance between headers *(check against libgcm streams if it matters)* |
| `SET_TEXTURE_OFFSET` | `0x1A00 + 0x20·i` (16) | |
| `SET_TEXTURE_FORMAT` | `0x1A04 + 0x20·i` | see formats.md |
| `SET_TEXTURE_ADDRESS` | `0x1A08 + 0x20·i` | wrap modes, remap signs, gamma, depth compare |
| `SET_TEXTURE_CONTROL0` | `0x1A0C + 0x20·i` | enable, LOD clamp, anisotropy, alpha kill |
| `SET_TEXTURE_CONTROL1` | `0x1A10 + 0x20·i` | the **remap** word |
| `SET_TEXTURE_FILTER` | `0x1A14 + 0x20·i` | bias, convolution, min/mag filters, sign bits |
| `SET_TEXTURE_IMAGE_RECT` | `0x1A18 + 0x20·i` | width 16..31, height 0..15 |
| `SET_TEXTURE_BORDER_COLOR` | `0x1A1C + 0x20·i` | |
| `SET_TEXTURE_CONTROL2` | `0x0B00 + 4i` | aniso/iso quality bits |
| `SET_TEX_COORD_CONTROL` | `0x0B40 + 4i` | 2D-as-3D, centroid |
| `SET_TEXTURE_CONTROL3` | `0x1840 + 4i` | pitch 0..19, depth 20..31 |
| `SET_VERTEX_TEXTURE_OFFSET` .. | `0x0900 + 0x20·i` (4) | vertex textures: same word order (offset, format, address, control0, control3, filter, image rect, border) *(order unverified)* |

## 10. Semaphores, reports, zcull, conditional rendering

| Method | Addr | Arguments |
|---|---|---|
| `SET_SEMAPHORE_OFFSET` | `0x1D6C` | offset in the NV4097 semaphore DMA object |
| `BACK_END_WRITE_SEMAPHORE_RELEASE` | `0x1D70` | after all prior rendering; value written with bytes 0 and 2 swapped |
| `TEXTURE_READ_SEMAPHORE_RELEASE` | `0x1D74` | after prior texture reads |
| `CLEAR_REPORT_VALUE` | `0x17C8` | 1 zpass, 2.. zcull stats |
| `SET_ZPASS_PIXEL_COUNT_ENABLE` | `0x17CC` | occlusion counting on/off |
| `GET_REPORT` | `0x1800` | type in 24..31, offset in 0..23 |
| `SET_ZCULL_STATS_ENABLE` | `0x1804` | |
| `SET_ZCULL_EN` | `0x1D84` | |
| `SET_RENDER_ENABLE` | `0x1E98` | conditional rendering on a report: mode in 24..31, report offset below *(unverified)* |
| `SET_ZCULL_CONTROL0` / `1` | `0x1EA4` / `0x1EA8` | |

## 11. Other classes

| Class (base) | Role | Key methods |
|---|---|---|
| NV0039 (`0x2000`) | memory to memory copy | `OFFSET_IN 0x230C`, `OFFSET_OUT 0x2310`, `PITCH_IN/OUT 0x2314/0x2318`, `LINE_LENGTH_IN 0x231C`, `LINE_COUNT 0x2320`, `FORMAT 0x2324` (in/out element strides), `BUFFER_NOTIFY 0x2328` (starts the copy); DMA objects `0x2184`/`0x2188` |
| NV3062 (`0x6000`) | 2D surface (destination of NV308A/NV3089) | `SET_COLOR_FORMAT 0x6300`, `SET_PITCH 0x6304` (src 0..15, dst 16..31), `SET_OFFSET_SOURCE/DESTIN 0x6308/0x630C` |
| NV309E (`0x8000`) | swizzled surface | `SET_FORMAT 0x8300` (format + log2 sizes), `SET_OFFSET 0x8304` |
| NV308A (`0xA000`) | image from CPU (inline pixels) | `POINT 0xA304`, `SIZE_OUT 0xA308`, `SIZE_IN 0xA30C`, `COLOR 0xA400 + 4i` (up to 0x700 words) |
| NV3089 (`0xC000`) | scaled image (stretch blit, format conversion) | `SET_CONTEXT_SURFACE 0xC198`, `SET_COLOR_FORMAT 0xC300`, `SET_OPERATION 0xC304`, `CLIP_POINT/SIZE`, `IMAGE_OUT_POINT/SIZE 0xC310/0xC314`, `DS_DX/DT_DY 0xC318/0xC31C` (12.20 fixed), image in at `0xC400..` |

Games use NV308A to upload fragment program constants into the program's microcode in
memory (`cellGcmSetFragmentProgramParameter` style), NV0039 for buffer copies, and
NV3089 for resolves, downscales and format conversions (including writes into swizzled
NV309E surfaces).
