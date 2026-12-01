# System libraries games depend on

Each entry: the import-stub library name (what `defhle` takes), what it does, the
semantics and gotchas that matter for HLE, and xspe's state (main, 2026-11-30; read
`src/sys/ps3/lv2/README.md` for the current list). Facts are from SDK-level knowledge and RPCS3's
module sources read as facts; *(unverified)* marks memory-only details.

## Contents

1. sysPrxForUser (liblv2)
2. cellSysutil and friends (callbacks, system params, video/audio out, dialogs)
3. cellSysmodule
4. cellGcmSys
5. cellPad, cellKb, cellMouse (sys_io)
6. cellFs (sys_fs)
7. cellGame, cellSysCache, cellDiscGame
8. cellSaveData
9. cellAudio, cellAudioOut
10. cellSync, cellSync2
11. cellSpurs and SPU-side libraries
12. sceNp, sceNpTrophy and network
13. Media and utility libraries (cellResc, cellPngDec, cellJpgDec, cellFont, cellL10n, cellRtc, ...)
14. Patterns that apply to all of them

## 1. sysPrxForUser

The user-space half of LV2, imported by every executable. Runs in the caller's thread.

* TLS: `sys_initialize_tls`, `__tls_get_addr`.
* Threads: `sys_ppu_thread_create` (TLS + `_sys_ppu_thread_create` + start),
  `sys_ppu_thread_get_id`, `sys_ppu_thread_exit`, `sys_ppu_thread_once`,
  `sys_ppu_thread_register_atexit`/`unregister_atexit`.
* lwmutex/lwcond: `sys_lwmutex_create/destroy/lock/trylock/unlock`,
  `sys_lwcond_create/destroy/wait/signal/signal_all/signal_to`. The lwmutex struct is
  guest memory with an atomic owner word: the fast path is user space; contention enters
  the kernel (95..99, 111..117). Owner values have sentinels for free/dead/reserved
  *(values unverified: confirm in RPCS3's sys_lwmutex.h)*. Recursive locking is an
  attribute; unlocking a lwmutex not owned gives `CELL_EPERM`.
* Spinlocks: `sys_spinlock_initialize/lock/trylock/unlock` (a word in guest memory; with
  the scheduler they yield instead of spinning).
* Process: `sys_process_exit`, `sys_game_process_exitspawn(2)`, `sys_process_is_stack`,
  `sys_process_get_paramsfo`.
* Time: `sys_time_get_system_time` (µs since boot, u64).
* Memory/PRX/SPU wrappers: `sys_mmapper_*`, `sys_prx_load_module*`, `sys_prx_start_module`,
  `sys_spu_image_import`, `sys_spu_elf_get_information/segments`, `sys_raw_spu_load`,
  `sys_spu_printf_initialize` (SPU printf through an event queue).
* libc bits: `_sys_memset`, `_sys_memcpy`, `_sys_memcmp`, `_sys_strlen`, `_sys_strcmp`,
  `_sys_strncpy`, `_sys_sprintf`, `_sys_printf`, `_sys_malloc`/`_sys_free`,
  `_sys_heap_*` (a simple heap), `console_putc`, `console_write`. Most games link their own
  libc, but some call these.

xspe: TLS, lwmutex, lwcond, spinlocks, thread create/exit/get_id/once/atexit, process
exit, exitspawn (ends the process), system time, `_sys_memset/memcpy/strlen`.

## 2. cellSysutil

Library name `cellSysutil` covers several headers: callbacks, system parameters,
cellVideoOut, cellAudioOut, cellSaveData, message/OSK/web dialogs, BGM playback, screenshot,
cellSysutilAvconfExt (`cellSysutilAvconfExt` is its own library in some SDKs).

* **Callbacks.** `cellSysutilRegisterCallback(slot 0..3, func, userdata)`;
  `cellSysutilCheckCallback()` delivers pending events to the registered callbacks
  (`func(status, param, userdata)`) **on the calling thread**. Games call it once per frame;
  a game that never calls it never sees events. Events: `REQUEST_EXITGAME` 0x0101,
  `DRAWING_BEGIN` 0x0121 / `END` 0x0122 (system overlay: games pause drawing UI),
  `SYSTEM_MENU_OPEN` 0x0131 / `CLOSE` 0x0132, BGM playback events 0x0141.., NP events.
  xspe delivers each event by a tail call into the callback that returns into the
  checker's thunk (`hle-tail-call`), so several pending events run in turn.
* **System params.** `cellSysutilGetSystemParamInt(id, value*)`: language 0x111
  (1 = English US), enter button 0x112 (0 = circle, 1 = cross), date/time format,
  timezone, summer time, parental level, licence area, PS Network account, pad rumble
  0x152, pad auto-off; `GetSystemParamString(id, buf, size)`: nickname 0x113, current
  username 0x131. Unknown ids → `CELL_SYSUTIL_ERROR_VALUE` (0x8002B102).
* **cellVideoOut.** `cellVideoOutGetState(CELL_VIDEO_OUT_PRIMARY, 0, state*)` (state,
  colour space, display mode: resolution id, scan mode, conversion, aspect, refresh
  rates), `cellVideoOutGetResolution(id, res*)` (1 = 1920×1080, 2 = 1280×720, 4 =
  720×480, 5 = 720×576, ...), `cellVideoOutConfigure(out, config*, option*, wait)` (the
  game picks a resolution and a pitch; it must match a supported mode),
  `cellVideoOutGetResolutionAvailability`. Games read the state first and size their
  buffers from it: report one consistent mode (xspe: 720p by default).
* **cellAudioOut** (mods): one HDMI device, LPCM 2/6/8 channels; `GetSoundAvailability`
  says how many channels the "TV" supports; games then open cellAudio ports to match.
* **Dialogs** (`cellMsgDialogOpen2`, `cellOskDialog*`, `cellSaveData*` UIs): no UI in an
  HLE; answer as if the user accepted/chose the default, and deliver the result through
  the callback on a later `cellSysutilCheckCallback` or the dialog's own callback
  *(order matters: check RPCS3 for each dialog's sequence)*.

## 3. cellSysmodule

`cellSysmoduleLoadModule(id)`, `UnloadModule`, `IsLoaded`, `Initialize`, `Finalize`.
Games load firmware PRXs by id (e.g. `CELL_SYSMODULE_GCM_SYS`, `FS`, `IO`, `AUDIO`,
`SYSUTIL_SAVEDATA`, `RESC`, `PNGDEC`, ...). With all firmware HLE, xspe answers
`CELL_OK` and `IsLoaded` = loaded. Games treat a failure here as fatal.

## 4. cellGcmSys

The RSX driver library (details: the ps3-rsx skill). Init (`_cellGcmInitBody`), the
configuration, the control register, IO mapping, labels/reports/timestamps, display
buffers, flips and handlers, tiles and zcull, the default command buffer and its callback.
The command-writing functions are inline (`libgcm_cmd`, statically linked); only the
functions above are imports. Error codes `CELL_GCM_ERROR_*` = `0x802100xx`
*(range unverified)*.

## 5. cellPad (library `sys_io`)

* `cellPadInit(max_connect)` (≤ 7), `cellPadEnd`, `cellPadGetInfo2(info*)` (max connect,
  now connect, system info, port status: bit 0 connected; port setting; device
  capability; device type), `cellPadGetData(port, data*)`, `cellPadSetPortSetting`
  (pressure / sensor modes), `cellPadClearBuf`, `cellPadGetCapabilityInfo`,
  `cellPadSetActDirect` (rumble).
* `CellPadData { s32 len; u16 button[64]; }`: `len` = number of valid u16 entries, **0 when
  nothing changed** since the last call (games must keep the previous state), else 24 for
  a standard pad. `button[2]` digital 1 (Left, Down, Right, Up, Start, R3, L3, Select as bits
  7..0 *(order unverified)*), `button[3]` digital 2 (Square, Cross, Circle, Triangle, R1,
  L1, R2, L2), `button[4..7]` right stick X/Y, left stick X/Y (0..255, centre 0x80),
  `button[8..19]` pressure values, `button[20..23]` sensors X, Y, Z (512 centre) and G
  (399 *(as xspe reports)*).
* Without `cellPadInit` every call returns `CELL_PAD_ERROR_UNINITIALIZED` (0x80121103
  *(unverified)*).

xspe: init/data/info2 with one connected pad, no pressure data; input comes from the
host (`host-pad-*`, the sdl3 resolute later).

## 6. cellFs (library `sys_fs`)

* `cellFsOpen(path, flags, fd*, arg, size)`: flags POSIX-like in octal: `RDONLY` 0,
  `WRONLY` 1, `RDWR` 2, `CREAT` 0100, `EXCL` 0200, `TRUNC` 01000, `APPEND` 02000, `MSELF`
  010000. `cellFsRead/Write(fd, buf, n u64, done*)`, `cellFsLseek(fd, off s64, whence,
  pos*)`, `cellFsClose`, `cellFsStat/Fstat` (`CellFsStat`: mode, uid, gid, atime, mtime,
  ctime, size u64, block size u64; mode `S_IFDIR` 040000 / `S_IFREG` 0100000),
  `cellFsMkdir`, `cellFsOpendir/Readdir/Closedir` (`CellFsDirent`: type, name length, name
  [256]), `cellFsUnlink`, `cellFsRmdir`, `cellFsRename`, `cellFsTruncate/Ftruncate`,
  `cellFsGetFreeSize`, `cellFsFGetBlockSize`, `cellFsAioRead/Write` (async, callback),
  `cellFsSdataOpen` (encrypted SDATA/EDATA files: NPDRM-protected game data).
* Paths are absolute (`/dev_bdvd/...`, `/dev_hdd0/...`, `/app_home/...`); max 1024 bytes.
  Errors use the LV2 codes (`CELL_ENOENT`, `EBADF`, `EISDIR`, ...).
* Disc files are read-only (`EROFS` on write). Games open many files at once (fd limit:
  xspe 64).
* xspe sandboxes paths under the host root (`$KIT_FS_ROOT`, default `./kit-fs`;
  `/dev_bdvd` from `$KIT_BDVD`, `/app_home` from `$KIT_APP_HOME`), rejecting `..`
  escapes. SDATA and AIO are TODO.

## 7. cellGame, cellSysCache, cellDiscGame

* `cellGameBootCheck(type*, attributes*, size*, dirName*)`: what booted (disc game
  `CELL_GAME_GAMETYPE_DISC` 1, HDD game 2), with the content size; must be called before
  `cellGameContentPermit(contentInfoPath, usrdirPath)`, which returns the paths the game
  then uses (`/dev_bdvd/PS3_GAME`, `/dev_bdvd/PS3_GAME/USRDIR`).
* `cellGameDataCheck(type, dirName, size*)` for game data in `/dev_hdd0/game/<dir>`
  (installed data, patches); `cellGamePatchCheck`; `cellGameCreateGameData` (installs
  data: needs a temporary dir moved into place).
* `cellGameGetParamInt/String(id)` read PARAM.SFO (title, title id, version, parental
  level, resolution, sound format); `cellGameGetSizeKB`; `cellGameGetDiscContentInfoUpdatePath`.
* `cellSysCacheMount(param*)` mounts `/dev_hdd1` (a scratch cache keyed by a cache id;
  returns whether it was cleared), `cellSysCacheClear`.
* `cellDiscGameGetBootDiscInfo` for disc checks.

xspe (mods): BootCheck (disc), PatchCheck (none), DataCheck, ContentPermit,
GetParamInt/String, GetSizeKB, the update path; system cache mount/clear. The PARAM.SFO
comes from `hle-set-game-sfo` (the loader) or `/dev_bdvd/PS3_GAME/PARAM.SFO`.

## 8. cellSaveData (in `cellSysutil`)

* Families: `cellSaveDataListSave2/ListLoad2` (the game shows a list), `FixedSave2/
  FixedLoad2` (a fixed directory), `AutoSave2/AutoLoad2` (no UI), `UserListSave/...`
  (per user), `ListDelete`, `ListImport/Export`, and the `Enable*` overlay variants.
* Each operation is a **sequence of guest callbacks**: a list/fixed callback (choose the
  directory), a status callback (the directory's PARAM.SFO and file list; the game says
  what to do and can recreate), then file callbacks repeatedly (read/write/delete one file
  per call, with offsets) until the game returns "done". Results in callback structs
  (`result`: `CELL_SAVEDATA_CBRESULT_OK_NEXT`, `OK_LAST`, error codes...).
* Save directories live in `/dev_hdd0/home/<userid>/savedata/<dir>/` with a PARAM.SFO
  (category `SD`, `SAVEDATA_DIRECTORY`, `SAVEDATA_LIST_PARAM`, `TITLE`, `SUB_TITLE`,
  `DETAIL`, `PARENTAL_LEVEL`, `ATTRIBUTE`), `ICON0.PNG`, `PIC1.PNG`, and the game's files
  (secure files are encrypted on hardware; plain is fine for an emulator).
* xspe (mods): list save/load(2), auto save/load(2), list delete; no dialog (the focused
  entry is the choice, an empty choice is `CELL_CANCEL`); the callbacks run through the
  function's own thunk, stage by stage; a callback error ends the operation with
  `CELL_SAVEDATA_ERROR_CBRESULT`.

## 9. cellAudio, cellAudioOut

* `cellAudioInit`, `cellAudioPortOpen(param*, port*)` (channels 2/8, blocks 8/16/32,
  attributes), `cellAudioGetPortConfig(port, config*)` → the port's **ring buffer EA** and
  its **read index address**; `cellAudioPortStart/Stop/Close`, `cellAudioGetPortTimestamp`,
  `cellAudioGetPortBlockTag`, `cellAudioSetPortLevel`, `cellAudioAddData` (mix data into a
  port), `cellAudioCreateNotifyEventQueue` + `SetNotifyEventQueue` (an event per period:
  the common way audio threads wake).
* The mixer consumes one block per period: **256 samples at 48 kHz (5.33 ms)**, float
  samples, big-endian f32, channel-interleaved. The game writes ahead of the read index,
  which it polls (u64) or learns from the notify event.
* xspe (mods): ports, the period driven by the host clock (`audio-update`, called by
  every cellAudio call and the run loop), read indices, block tags, timestamps, AddData;
  blocks go to `host-audio-block`. Notify event queues are TODO on main.

## 10. cellSync, cellSync2

* **cellSync** (library `cellSync`): mutex, barrier, read/write lock (RWM), queue,
  lock-free queue (LFQueue): **objects live in guest memory and are shared between PPU and
  SPU**; operations are atomic 128-byte-line updates (on SPU via `getllar`/`putllc`). Alignment
  requirements are checked (`CELL_SYNC_ERROR_ALIGN`). An HLE must keep the exact
  in-memory layout because SPU code manipulates the same objects.
* **cellSync2**: mutex, condition, semaphore, queue with pluggable thread types (PPU
  thread, SPURS task, ...) and buffer-size queries. xspe (mods): attributes, sizes,
  mutex and semaphore without contention; waiting returns `CELL_SYNC2_ERROR_DEADLK` with a
  log until wired to the scheduler.

## 11. cellSpurs and SPU-side libraries

* `cellSpurs` (SPU Runtime System): a kernel that runs on SPU thread groups and schedules
  workloads (task sets, job chains, custom policy modules). Initialisation creates an SPU
  thread group, event queues, handler PPU threads and a large shared structure (`CellSpurs`,
  4 KiB or 8 KiB, 128-byte aligned) that **SPU code reads and writes directly**.
* Emulators either run the real SPU-side kernel code shipped in the firmware (which an HLE
  project does not have) or re-implement the SPU kernel behaviour. This is one of the
  hardest parts of PS3 HLE; plan it before starting (needs SPU thread groups, event
  queues, atomics, the SPU description in `src/isa/spu`).
* `cellSpursJq`, `cellFiber` (PPU fibers), `cellDaisy`, `libsre` follow from it.

## 12. sceNp, sceNpTrophy and network

* `sceNp` (PSN): `sceNpInit(poolsize, pool*)`, `sceNpManagerGetStatus` (games accept
  "signed out" / offline), `sceNpManagerGetNpId`, `sceNpDrmIsAvailable(k_licensee,
  path)` (checks an EDATA/SDATA licence; the klicensee matters for NPDRM data files).
* `sceNpTrophy`: `Init`, `CreateContext(context*, commId, commSign, options)`,
  `CreateHandle`, `RegisterContext(context, handle, statusCb, arg, options)` (a sequence
  of status callbacks: installing, processing, setup...; the game waits for them),
  `GetRequiredDiskSpace`, `UnlockTrophy`, `GetGameInfo`, `GetTrophyUnlockState`.
  xspe (mods): init/term, contexts, handles, register with callbacks, disk space 0,
  unlock with no trophies.
* `cellNetCtl`, `sys_net`/`libnet`: games query the connection state; reporting
  "disconnected" is usually enough offline.

## 13. Media and utility libraries

`cellResc` (resolution scaling / PAL-NTSC conversion, works with GCM: needs the RSX side),
`cellPngDec`, `cellJpgDec`, `cellGifDec` (image decoders with callbacks for memory and
streams), `cellFont`/`cellFontFT` (font rendering, needs font files: system fonts are
firmware data, so an HLE needs free replacements), `cellL10n` (character set conversion:
UTF-8/UTF-16/SJIS/...), `cellRtc` (clock and calendar: ticks are µs since 0001-01-01),
`cellUserInfo`, `cellVdec`/`cellAdec`/`cellDmux`/`cellPamf` (video/audio decoding of
PAMF movies: heavy), `cellSail` (media player), `cellMic`, `cellCamera`, `cellUsbd`,
`cellKb`/`cellMouse` (also in `sys_io`), `cellSsl`/`cellHttp` (network).

## 14. Patterns that apply to all of them

* **Check the order of calls the game makes** and the error it expects for "not
  initialised", "already initialised", "bad argument": games branch on them.
* **Output structures** must be fully written, including padding and reserved fields the
  game might read (zero them).
* **Callbacks** must run on a guest thread at the time the game expects (inside a
  `Check`/`Wait` call, on a library-created thread, or on an event queue), never
  synchronously inside an unrelated HLE call.
* **Handles and ids** should look like the real ones when games validate them (non-zero,
  stable), but nothing should depend on their exact values.
* **Library-created threads** (audio, sysutil, SPURS handlers) are real PPU threads on
  hardware; with the scheduler, create them as threads rather than doing their work inside
  unrelated calls.
* Prefer a working minimal body over `defhle-todo` + `CELL_OK` when the game reads an
  out-parameter: a TODO leaves it unwritten and the game then reads garbage.
