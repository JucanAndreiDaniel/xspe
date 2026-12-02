# RSX memory, synchronization, display, game patterns and known problems

## Contents

1. Memory map and IO map
2. cellGcmInit, the context and the callback
3. Control registers PUT, GET and REF
4. Labels and semaphores
5. Reports
6. Display buffers, flips, vblank, handlers
7. Usual game patterns
8. Problems that emulators find
9. The model of xspe

## 1. Memory map and IO map

| Region | PPU EA | View of the RSX |
|---|---|---|
| Local (video) memory | `0xC0000000`, `localSize` usually `0x0F900000` | location 0, offset = EA − `0xC0000000` |
| Main memory in the IO map | where the game maps it (pages of 1 MiB) | location 1, IO offset |
| Label area (semaphores) | where the HLE puts it (xspe: `label-base`) | DMA object `0x66606660` (read and write), `0x66616661` (read) |
| Reports | xspe: `label-base + 0x1400` | DMA object `0x66626660` |

* `cellGcmGetConfiguration` gives `localAddress`, `ioAddress`, `localSize`, `ioSize`, `memoryFrequency` (650 MHz)
  and `coreFrequency` (500 MHz).
* The IO map is a table of pages of 1 MiB, from IO page to EA page and back. `cellGcmGetOffsetTable` gives the two
  directions as arrays of u16 page numbers, with 0xFFFF for no page. `cellGcmMapMainMemory(ea, size, &offset)`
  selects free IO pages. `cellGcmMapEaIoAddress(ea, io, size)` uses the IO pages that the game gives.
  `cellGcmUnmapIoAddress` and `cellGcmUnmapEaIoAddress` release them.
* `cellGcmAddressToOffset(ea, &offset)` changes a local EA to a local offset, and a mapped main EA to an IO offset.
  For all other addresses, it gives `CELL_GCM_ERROR_FAILURE`. In emulators, many game bugs come from a mapping that
  is not there.
* `cellGcmGetTiledPitchSize(size)` gives the smallest legal tiled pitch ≥ size from a fixed table.

## 2. cellGcmInit, the context and the callback

* `cellGcmInit(cmdSize, ioSize, ioAddress)` is a macro for `_cellGcmInitBody(&gCellGcmCurrentContext, cmdSize,
  ioSize, ioAddress)`. It maps the IO region and puts the default command buffer at its start. It fills a
  `CellGcmContextData { begin, end, current, callback }` (all EAs, and `callback` is an OPD).
* The inline command writers of the game add commands at `current`. When a write would go past `end`, they call
  `callback(context, count)`. The callback of the firmware (`cellGcmCallback`) flushes and writes a jump back to
  `begin` (or to the next segment). Then it waits until GET is out of the region that it will use again, and resets
  `current`.
* xspe uses segments of 32 KiB, and runs the FIFO inside the callback, so that GET catches up.
* On real firmware, the first 4 KiB of the IO region come before the command buffer *(unverified)*. The project keeps
  them free, with PUT = GET = `0x1000`.
* `cellGcmFlush` is inline. It stores the IO offset of `current` to PUT (after a `sync`), so the HLE never sees a
  flush. A different part must run the FIFO (section 8).
* `cellGcmSetCurrentBuffer` and `cellGcmSetDefaultCommandBuffer` change the command buffer. Games also make their
  own context structs and call `cellGcmSetupContextData`.

## 3. Control registers

`CellGcmControl { volatile u32 put, get, ref; }` is at the EA that `cellGcmGetControlRegister()` gives. Its words
are big-endian. PUT and GET are IO offsets in the command buffer. `NV406E_SET_REFERENCE` writes REF when the RSX
gets to it. `cellGcmGetReference()` and `cellGcmFinish(ref)` wait in a loop on it. A game reads GET to know the
position of the RSX (ring buffer management), and it writes only PUT.

## 4. Labels and semaphores

* `cellGcmGetLabelAddress(index)` = the label area + 16·index (one u32 at the start of each 16-byte slot). There
  are 256 labels. The system keeps the low indices, and games start at 64.
* `cellGcmSetWriteCommandLabel(ctx, index, value)` becomes an `NV406E` semaphore release (in FIFO order).
  `cellGcmSetWaitLabel(ctx, index, value)` becomes an acquire (the FIFO stops until the values are equal).
  `cellGcmSetWriteTextureLabel` becomes `TEXTURE_READ_SEMAPHORE_RELEASE`.
* `cellGcmSetWriteBackEndLabel` becomes `NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE`, which writes after the rendering
  is complete. The RSX swaps bytes 0 and 2 of the value. Thus games write values that the swap does not change, or
  they correct for it.
* PPU code reads labels in a loop with plain loads (`while (*label != v) sys_timer_usleep(...)`). It also writes
  labels that the RSX waits on. The two directions must make progress. An emulator that runs the FIFO only on flips
  stops forever when the PPU first waits for a back-end label.
* Semaphore offsets must have an alignment of 16 bytes. RPCS3 writes a log line and continues for an offset with no
  alignment. Thus some games possibly make such offsets.

## 5. Reports

* `GET_REPORT(type << 24 | offset)` writes `{ u64 timestamp_ns; u32 value; u32 pad; }` at the report location +
  offset. Type 1 is the zpass pixel count since the last `CLEAR_REPORT_VALUE(1)`, while
  `SET_ZPASS_PIXEL_COUNT_ENABLE` was on. Types 2..5 are zcull statistics.
* `cellGcmGetReport(type, index)` and `cellGcmGetReportDataAddress(index)` read them. The game sets sentinel values
  in `value` and `timestamp` first, and reads in a loop until they change.
* Conditional rendering (`SET_RENDER_ENABLE`) skips draws because of a report. The cheapest correct emulation is
  "always render".
* Games also use the timestamp for time measurement (`cellGcmGetTimeStamp(index)` reads the timestamp of the
  report). Keep it monotonic.
* For main memory, xspe puts the report data at IO offset `0x0E000000` + 16·i, as the real library does. For local
  memory, it puts them at `label-base` + `0x1400` + 16·i.

## 6. Display buffers, flips, vblank

* `cellGcmSetDisplayBuffer(id, offset, pitch, width, height)`: up to 8 buffers (ID 0..7) in local memory. The format
  is X8R8G8B8 (or float formats at some resolutions).
* Flip modes (`cellGcmSetFlipMode`): `CELL_GCM_DISPLAY_VSYNC` (1, wait for vblank) or `CELL_GCM_DISPLAY_HSYNC` (2,
  tear). The video mode (`cellVideoOutConfigure`) sets vblank to 59.94 Hz (or 50 Hz).
* `cellGcmSetFlip(ctx, id)` and `cellGcmSetFlipCommand(ctx, id)` put the flip into the FIFO. In xspe, this is
  `GCM_FLIP_COMMAND` `0xFEAC`, and newer SDKs put label writes and waits around it. They give `CELL_OK`, or an error
  when the queue is full. `cellGcmSetFlipImmediate(id)` flips without the FIFO.
* Flip status: `cellGcmResetFlipStatus()` sets it to 1 (the flip waits). The RSX sets it to 0 when the flip occurs.
  The usual loop is:

  ```
  cellGcmResetFlipStatus();
  cellGcmSetFlip(ctx, id); cellGcmFlush(ctx);
  while (cellGcmGetFlipStatus() != 0) sys_timer_usleep(100);
  ```
* `cellGcmSetFlipHandler(func)` and `cellGcmSetVBlankHandler(func)` give callbacks to the firmware. It runs them on
  a system PPU thread at a flip or a vblank (with a u32 head argument). `cellGcmSetSecondVFrequency`,
  `cellGcmGetLastFlipTime` and `cellGcmGetVBlankCount` help to set the frame pace.
* `cellGcmSetPrepareFlip` and `cellGcmSetWaitFlip` let a game queue the next frame. The libgcm library waits on
  label 1, and the flip clears it. The project models this.

## 7. Usual game patterns

* **Double or triple buffers with labels:** for each frame, the game writes a back-end label with the frame number.
  Before it uses a buffer again, the PPU waits until the label has that value.
* **Ring command buffers:** the game manages `begin/end/current` itself, and reads GET before it writes over
  commands. A wrong write-back of GET can make the game think that the RSX does not move. A GET update only after a full
  run can also make the game write over live commands.
* **Idle jump to itself:** libgcm leaves `jump current` at the end. The PPU writes a new word there and moves PUT.
  The FIFO of xspe stops there with `+rsx-spin+`.
* **Constant patches:** games write the fragment constants in memory again for each draw (see `programs.md`).
* **Render to texture:** the offset of a texture is equal to the offset of a recent colour or depth surface. The
  data must come from the host render target, not from (old) guest memory.
* **CPU reads of render targets:** games read surfaces back for screenshots, CPU post effects, and SPU post
  effects on the colour buffer in main memory. They use NV0039 copies or direct mapped access. The host must write
  the results back to guest memory where the guest can see them (at label and flip boundaries).
* **Command lists from SPURS or SPU jobs:** SPU jobs write commands and change jumps (call and return, a jump into
  segments that an SPU writes). The FIFO must read commands from guest memory when it runs them, not from a copy
  made at PUT.
* **Inline draws:** `INLINE_ARRAY` and the immediate mode of `SET_VERTEX_DATA4F_M` for UI and debug text.

## 8. Problems that emulators find

* An emulator that runs the FIFO only on flips fails, because games first wait on labels or REF. The project runs
  it with `gcm-service` from flips, reads of the flip status, the context callback and report reads. The PPU scheduler must
  also call `gcm-service` when a thread yields, sleeps, or when all threads wait.
* The arguments of a command possibly are not all before PUT yet. Then the FIFO of xspe stops with `+rsx-idle+`.
* A call more than one level deep, or a return without a call, is not valid on the RSX (`+rsx-error+`).
* Big-endian data (vertex, index, texels, constants), and fragment words with their halfwords swapped.
* The byte swap of `BACK_END_WRITE_SEMAPHORE_RELEASE`.
* Primitive restart with a programmable index, quads, quad strips, polygons and line loops. Vulkan needs an index
  rewrite or a geometry path for them.
* The RSX must store each method that is not in the known table, and not drop it. Later derive helpers read them
  with `mreg`.
* Surface and texture aliasing across formats (an A8R8G8B8 view of Z24S8, B8 views of colour).
* The window origin and the sign of the y scale: games use both the GL-style bottom-left origin and the top-left
  origin.
* A viewport or scissor larger than the surface clip: clamp it to the surface size.
* A program that samples a texture unit with no texture: bind a dummy texture, and do not crash.
* Time: the flip status, the vblank count and the report timestamps must move forward also when the host renders
  slower or faster. Tie them to the emulated clock, not to the host clock, for determinism. The tests of xspe need
  deterministic references.

## 9. The model of xspe

The HLE owns one machine, `*gcm-rsx*` (`src/sys/ps3/lv2/gcmsys.lisp`). It has the IO map, labels, reports,
display buffers, flips and the flip status, handlers, tiles, zcull, the default context and its callback, and
`gcm-service`. `src/present` shows the frames through Vulkan. Read `src/isa/rsx/README.md` ("How the HLE drives it",
"Coverage and TODO") and `src/present/README.md` before you change the flow. They also give the current state.
