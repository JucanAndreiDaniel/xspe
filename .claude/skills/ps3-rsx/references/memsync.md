# RSX memory, synchronisation, display; game patterns and pitfalls

## Contents

1. Memory map and IO mapping
2. cellGcmInit, the context and the callback
3. Control registers PUT / GET / REF
4. Labels and semaphores
5. Reports
6. Display buffers, flips, vblank, handlers
7. Common game patterns
8. Pitfalls emulators hit
9. Where xspe stands

## 1. Memory map and IO mapping

| Region | PPU EA | RSX view |
|---|---|---|
| Local (video) memory | `0xC0000000`, `localSize` usually `0x0F900000` | location 0, offset = EA − `0xC0000000` |
| Main memory mapped to IO | anywhere the game maps (1 MiB pages) | location 1, IO offset |
| Label area (semaphores) | wherever the HLE puts it (xspe: `label-base`) | DMA object `0x66606660` (r/w), `0x66616661` (read) |
| Reports | xspe: `label-base + 0x1400` | DMA object `0x66626660` |

* `cellGcmGetConfiguration` returns `localAddress`, `ioAddress`, `localSize`, `ioSize`,
  `memoryFrequency` (650 MHz), `coreFrequency` (500 MHz).
* The IO map is a table of 1 MiB pages: IO page → EA page and back
  (`cellGcmGetOffsetTable` exposes both directions as arrays of u16 page numbers, 0xFFFF
  meaning unmapped). `cellGcmMapMainMemory(ea, size, &offset)` picks free IO pages;
  `cellGcmMapEaIoAddress(ea, io, size)` fixes them; `cellGcmUnmapIoAddress` /
  `cellGcmUnmapEaIoAddress` release.
* `cellGcmAddressToOffset(ea, &offset)`: local EA → local offset; mapped main EA → IO
  offset; anything else → `CELL_GCM_ERROR_FAILURE`. Many game bugs in emulators are a
  missing mapping here.
* `cellGcmGetTiledPitchSize(size)` returns the smallest legal tiled pitch ≥ size from a
  fixed table.

## 2. cellGcmInit, the context and the callback

* `cellGcmInit(cmdSize, ioSize, ioAddress)` is a macro for
  `_cellGcmInitBody(&gCellGcmCurrentContext, cmdSize, ioSize, ioAddress)`. It maps the IO
  region, sets up the default command buffer at the start of it, and fills a
  `CellGcmContextData { begin, end, current, callback }` (all EAs; `callback` an OPD).
* The game's inline command writers append at `current`. When a write would pass `end`,
  they call `callback(context, count)`: the firmware's callback (`cellGcmCallback`)
  flushes, writes a jump back to `begin` (or to the next segment), waits until GET has
  left the region it will reuse, and resets `current`. xspe uses 32 KiB
  segments and runs the FIFO inside the callback so GET catches up.
* The first 4 KiB of the IO region are reserved before the command buffer on real
  firmware *(unverified; xspe reserves them: PUT = GET = 0x1000)*.
* `cellGcmFlush` is inline: it stores `current`'s IO offset to PUT (after a `sync`), so
  the HLE never sees a flush. Something else must run the FIFO (section 8).
* `cellGcmSetCurrentBuffer` / `cellGcmSetDefaultCommandBuffer` switch command buffers;
  games also build their own context structs and call `cellGcmSetupContextData`.

## 3. Control registers

`CellGcmControl { volatile u32 put, get, ref; }` at the EA that
`cellGcmGetControlRegister()` returns (big-endian words). PUT and GET are IO offsets of the
command buffer. REF is written by `NV406E_SET_REFERENCE` when the RSX reaches it;
`cellGcmGetReference()`/`cellGcmFinish(ref)` spin on it. A game reads GET to know how far
the RSX is (ring-buffer management) and writes only PUT.

## 4. Labels and semaphores

* `cellGcmGetLabelAddress(index)` = label area + 16·index (one u32 at the start of each
  16-byte slot). 256 labels; the system reserves the low indices (games start at 64).
* `cellGcmSetWriteCommandLabel(ctx, index, value)` → `NV406E` semaphore release (in FIFO
  order); `cellGcmSetWaitLabel(ctx, index, value)` → acquire (FIFO stalls until equal);
  `cellGcmSetWriteBackEndLabel` → `NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE` (after
  rendering completes; bytes 0 and 2 of the value are swapped on the way out, so games
  write values whose bytes make the swap harmless, or account for it);
  `cellGcmSetWriteTextureLabel` → `TEXTURE_READ_SEMAPHORE_RELEASE`.
* PPU code polls labels with plain loads (`while (*label != v) sys_timer_usleep(...)`), or
  writes labels the RSX waits on. Both directions must make progress: an emulator that only
  runs the FIFO on flips deadlocks on a PPU that waits for a back-end label first.
* Semaphore offsets should be 16-byte aligned; RPCS3 recovers from unaligned ones with a
  log, which suggests some games produce them.

## 5. Reports

* `GET_REPORT(type << 24 | offset)` writes `{ u64 timestamp_ns; u32 value; u32 pad; }`
  at the report location + offset. Type 1 = zpass pixel count since the last
  `CLEAR_REPORT_VALUE(1)` while `SET_ZPASS_PIXEL_COUNT_ENABLE` was on; types 2..5 = zcull
  statistics.
* `cellGcmGetReport(type, index)` / `cellGcmGetReportDataAddress(index)` read them; the
  game sets `value`/`timestamp` sentinels first and polls until they change.
* Conditional rendering (`SET_RENDER_ENABLE`) skips draws based on a report: the cheapest
  correct emulation is "always render".
* The timestamp is also used for timing (`cellGcmGetTimeStamp(index)` reads the report's
  timestamp). Keep it monotonic.

## 6. Display buffers, flips, vblank

* `cellGcmSetDisplayBuffer(id, offset, pitch, width, height)`: up to 8 buffers (id 0..7) in
  local memory; the format is X8R8G8B8 (or float formats on some resolutions).
* Flip modes (`cellGcmSetFlipMode`): `CELL_GCM_DISPLAY_VSYNC` (1, wait for vblank) or
  `CELL_GCM_DISPLAY_HSYNC` (2, tear). Vblank is 59.94 Hz (or 50 Hz) per the video mode
  (`cellVideoOutConfigure`).
* `cellGcmSetFlip(ctx, id)` / `cellGcmSetFlipCommand(ctx, id)` emit the flip into the FIFO
  (xspe: `GCM_FLIP_COMMAND` `0xFEAC`; with label/wait sequences around it in newer SDKs),
  and return `CELL_OK` or an error when the queue is full. `cellGcmSetFlipImmediate(id)`
  flips without the FIFO.
* Flip status: `cellGcmResetFlipStatus()` sets it to 1 (waiting); the RSX sets it to 0
  when the flip happens. The canonical loop is:

  ```
  cellGcmResetFlipStatus();
  cellGcmSetFlip(ctx, id); cellGcmFlush(ctx);
  while (cellGcmGetFlipStatus() != 0) sys_timer_usleep(100);
  ```
* `cellGcmSetFlipHandler(func)` and `cellGcmSetVBlankHandler(func)` register callbacks the
  firmware runs on a system PPU thread at flip/vblank (u32 head argument).
  `cellGcmSetSecondVFrequency`, `cellGcmGetLastFlipTime`, `cellGcmGetVBlankCount` serve
  frame pacing.
* `cellGcmSetPrepareFlip` / `cellGcmSetWaitFlip` (libgcm waits on label 1, which the flip
  clears; xspe models this) let a game queue the next frame.

## 7. Common game patterns

* **Double/triple buffering with labels:** per frame, write a back-end label with the
  frame number; before reusing a buffer, the PPU waits until the label reaches it.
* **Ring command buffers:** the game manages `begin/end/current` itself and checks GET
  before overwriting. Wrong GET writeback or GET updated only at whole-run granularity can
  make the game think the RSX is stuck or overwrite live commands.
* **Jump-to-self idle:** libgcm leaves `jump current` at the end; the PPU patches the
  word and moves PUT. xspe's FIFO stops with `+rsx-spin+` there.
* **Constant patching:** fragment constants rewritten in memory per draw (see
  programs.md).
* **Render to texture:** a texture offset equals a recent colour or depth surface
  offset; the data must come from the host render target, not from (stale) guest memory.
* **CPU reads of render targets:** games read back surfaces (screenshots, CPU
  post-processing, SPU post-FX on the colour buffer in main memory via NV0039 copies or
  direct mapped access). The host must write rendered results back to guest memory when
  the guest can observe them (label/flip boundaries).
* **SPURS/SPU-built command lists:** SPU jobs write commands and patch jumps (call/return,
  jump into SPU-written segments). The FIFO must read commands from guest memory at
  execution time, not from a snapshot taken at PUT.
* **Inline draws:** `INLINE_ARRAY` and `SET_VERTEX_DATA4F_M` immediate mode for UI and
  debug text.

## 8. Pitfalls emulators hit

* Running the FIFO only on flips (games wait on labels or REF first). xspe's plan:
  run it from flips, flip-status polls, the context callback, `cellGcmFinish`-style waits,
  and from the PPU scheduler when threads yield/sleep/all wait.
* Ignoring that a command's arguments may not be fully before PUT yet (xspe waits
  with `+rsx-idle+`).
* Calls nested deeper than one level, or a return without a call: invalid on the RSX
  (`+rsx-error+`).
* Big-endian data (vertex, index, texels, constants), halfword-swapped fragment words.
* `BACK_END_WRITE_SEMAPHORE_RELEASE` byte swap.
* Primitive restart with a programmable index, quads, quad strips, polygons and line
  loops: Vulkan needs index rewriting or a geometry path.
* Methods outside the known table must still be stored, not dropped: later derive
  helpers read them with `reg`.
* Surface/texture aliasing across formats (A8R8G8B8 view of Z24S8, B8 views of colour).
* Window origin and y scale sign: games mix GL-style bottom-left and top-left origins.
* Viewport/scissor larger than the surface clip: clamp to the surface size.
* Unset texture units sampled by a program: bind a dummy texture rather than crash.
* Timing: flip status, vblank count and report timestamps must advance even when the host
  renders slower or faster; tie them to the emulated clock, not the host clock, for
  determinism (xspe's tests rely on deterministic references).

## 9. Where xspe stands

On main: the FIFO, 93 NV4097 methods with semantics, NV406E, GCM flips, NV0039 and
NV308A, the abstract state and Vulkan plans; cellGcmSys drives the HLE's machine
`*gcm-rsx*` (IO map, labels, reports, display buffers, flips and flip status, handlers,
tiles, zcull, the default context and its callback, `gcm-service`); `src/present` shows
frames through Vulkan. Report data for main memory sits at IO offset `0x0E000000` + 16·i
(xspe's choice following the real library's layout). Read `src/isa/rsx/README.md` ("How
the HLE drives it") and `src/present/README.md` before changing the flow.
