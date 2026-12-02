# System libraries that games use

Each entry gives these items:

- the library name of the import stub (the name that `defhle` takes)
- what the library does
- the semantics and the traps that are important for the HLE
- the state in xspe.

The state in xspe can change. For the current list, read `src/sys/ps3/lv2/README.md` ("Coverage" and the section on
the libraries). The facts come from the knowledge of the SDK and from the module sources of RPCS3, read as facts.
The mark *(unverified)* shows a detail from memory only.

## Contents

1. sysPrxForUser (liblv2)
2. cellSysutil and the related libraries (callbacks, system parameters, video and audio out, dialogs)
3. cellSysmodule
4. cellGcmSys
5. cellPad, cellKb, cellMouse (sys_io)
6. cellFs (sys_fs)
7. cellGame, cellSysCache, cellDiscGame
8. cellSaveData
9. cellAudio, cellAudioOut
10. cellSync, cellSync2
11. cellSpurs and SPU libraries
12. sceNp, sceNpTrophy and network
13. Media and utility libraries (cellResc, cellPngDec, cellJpgDec, cellFont, cellL10n, cellRtc and others)
14. Patterns for all of them

## 1. sysPrxForUser

sysPrxForUser is the user-space half of LV2. Each executable imports it. It runs in the thread of the caller.

- TLS: `sys_initialize_tls`, `__tls_get_addr`.
- Threads: `sys_ppu_thread_create` (TLS, then `_sys_ppu_thread_create`, then the start), `sys_ppu_thread_get_id`,
  `sys_ppu_thread_exit`, `sys_ppu_thread_once`, `sys_ppu_thread_register_atexit` and `unregister_atexit`.
- lwmutex and lwcond: `sys_lwmutex_create/destroy/lock/trylock/unlock` and
  `sys_lwcond_create/destroy/wait/signal/signal_all/signal_to`.
- The lwmutex struct is in guest memory, with an atomic owner word. The fast path is in user space. Contention
  enters the kernel (95..99, 111..117).
- The owner values have special values for free, dead and reserved *(values unverified: confirm them in RPCS3's
  sys_lwmutex.h)*.
- Recursive locks are an attribute. An unlock of an lwmutex that the thread does not own gives `CELL_EPERM`.
- Spinlocks: `sys_spinlock_initialize/lock/trylock/unlock`. A spinlock is a word in guest memory. With the
  scheduler, a spinlock gives up the slice and does not spin.
- Process: `sys_process_exit`, `sys_game_process_exitspawn(2)`, `sys_process_is_stack`, `sys_process_get_paramsfo`.
- Time: `sys_time_get_system_time` (µs from the boot, u64).
- Wrappers for memory, PRX and SPU: `sys_mmapper_*`, `sys_prx_load_module*`, `sys_prx_start_module`,
  `sys_spu_image_import`, `sys_spu_elf_get_information/segments` and `sys_raw_spu_load`.
- `sys_spu_printf_initialize` gives an SPU printf through an event queue.
- Parts of libc: `_sys_memset`, `_sys_memcpy`, `_sys_memcmp`, `_sys_strlen`, `_sys_strcmp`, `_sys_strncpy`,
  `_sys_sprintf`, `_sys_printf`, `_sys_malloc` and `_sys_free`.
- Also `_sys_heap_*` (a simple heap), `console_putc` and `console_write`. Most games link their own libc, but some
  games call these functions.

In xspe: TLS, lwmutex, lwcond, spinlocks, and thread create, exit, get_id, once and atexit. Also the process exit,
exitspawn (it stops the process), `sys_process_is_stack`, the system time and `_sys_memset/memcpy/strlen`.
`_sys_process_atexitspawn`, `_sys_process_at_Exitspawn` and `sys_prx_exitspawn_with_level` do nothing.

## 2. cellSysutil

The library name `cellSysutil` covers many headers: callbacks, system parameters, cellVideoOut, cellAudioOut,
cellSaveData, the message, OSK and web dialogs, the BGM playback, screenshots and cellSysutilAvconfExt. In some
SDKs, `cellSysutilAvconfExt` is a library of its own.

- **Callbacks.** `cellSysutilRegisterCallback(slot 0..3, func, userdata)` registers a callback.
- `cellSysutilCheckCallback()` gives the events in the queue to the registered callbacks (`func(status, param,
  userdata)`) **on the thread of the caller**.
- Games call it one time in each frame. A game that never calls it never sees events.
- The events:
  - `REQUEST_EXITGAME` 0x0101
  - `DRAWING_BEGIN` 0x0121 and `DRAWING_END` 0x0122 (a system overlay, games stop the draw of their UI)
  - `SYSTEM_MENU_OPEN` 0x0131 and `SYSTEM_MENU_CLOSE` 0x0132
  - BGM playback events from 0x0141, and NP events.
- xspe gives each event through a tail call into the callback (`hle-tail-call`). The callback returns into the
  thunk of the checker. Thus more than one event in the queue runs in sequence.
- **System parameters.** `cellSysutilGetSystemParamInt(id, value*)` gives these ids:
  - language 0x111 (1 = English US)
  - the enter button 0x112 (0 = circle, 1 = cross)
  - the date and time formats, the timezone, the summer time
  - the parental level, the license area, the PS Network account
  - pad rumble 0x152, pad auto-off.
- `GetSystemParamString(id, buf, size)` gives the nickname 0x113 and the current username 0x131.
- An unknown id gives `CELL_SYSUTIL_ERROR_VALUE` (0x8002B102).
- **cellVideoOut.** `cellVideoOutGetState(CELL_VIDEO_OUT_PRIMARY, 0, state*)` gives the state, the color space and
  the display mode. The display mode has the resolution id, the scan mode, the conversion, the aspect and the
  refresh rates.
- `cellVideoOutGetResolution(id, res*)`: 1 = 1920×1080, 2 = 1280×720, 4 = 720×480, 5 = 720×576, and others.
- `cellVideoOutConfigure(out, config*, option*, wait)`: the game selects a resolution and a pitch. It must agree
  with a supported mode. `cellVideoOutGetResolutionAvailability` also exists.
- Games read the state first and size their buffers from it. Report one mode that agrees everywhere. In xspe the
  mode is 720p by default, until the game configures a different mode.
- **cellAudioOut** has one HDMI device, with LPCM in 2, 6 or 8 channels. `GetSoundAvailability` tells how many
  channels the "TV" supports. Then games open cellAudio ports that agree.
- **Dialogs** (`cellMsgDialogOpen2`, `cellOskDialog*`, the UIs of `cellSaveData*`): an HLE has no UI.
- Answer as if the user accepted or selected the default. Give the result through the callback on a later
  `cellSysutilCheckCallback`, or through the own callback of the dialog.
- The order is important *(examine the sequence of each dialog in RPCS3)*.
- In xspe, `msgdlg.lisp` implements cellMsgDialog with no screen. The message and the texts of the progress bars go
  to the log, and the user answers at once.
  - OK: the answer is OK. YES and NO: the answer is the button of the default cursor (YES, unless the type asks
    for NO).
  - With no buttons, the dialog stays open until `cellMsgDialogClose` or `Abort`.
  - Only one dialog can be open. One more dialog gives `CELL_SYSUTIL_ERROR_BUSY`.

## 3. cellSysmodule

- The functions: `cellSysmoduleLoadModule(id)`, `UnloadModule`, `IsLoaded`, `Initialize` and `Finalize`.
- Games load firmware PRXs by id. Examples are `CELL_SYSMODULE_GCM_SYS`, `FS`, `IO`, `AUDIO`, `SYSUTIL_SAVEDATA`,
  `RESC` and `PNGDEC`.
- All the firmware is HLE, thus xspe answers `CELL_OK`, and `IsLoaded` answers "loaded".
- For games, a failure here is fatal.

## 4. cellGcmSys

- cellGcmSys is the RSX driver library. The ps3-rsx skill has the details.
- The imports are: the init (`_cellGcmInitBody`), the configuration, the control register and the IO map. They
  also include labels, reports and timestamps, display buffers, flips and their handlers.
- Other imports are tiles and zcull, and the default command buffer with its callback.
- The functions that write commands are inline (`libgcm_cmd`, linked statically). Only the functions above are
  imports.
- The error codes `CELL_GCM_ERROR_*` are `0x802100xx` *(range unverified)*.

## 5. cellPad (library `sys_io`)

- The functions: `cellPadInit(max_connect)` (7 at most), `cellPadEnd`, `cellPadGetInfo2(info*)` and
  `cellPadGetData(port, data*)`.
- `cellPadGetInfo2` gives the max connect, the current connect, the system info and the port status (bit 0
  connected). It also gives the port setting, the device capability and the device type.
- Also `cellPadSetPortSetting` (the pressure and sensor modes), `cellPadClearBuf`, `cellPadGetCapabilityInfo` and
  `cellPadSetActDirect` (rumble).
- `CellPadData { s32 len; u16 button[64]; }`: `len` is the number of valid u16 entries.
- `len` is **0 when nothing changed** after the last call, and then games must keep the previous state. Else `len`
  is 24 for a standard pad.
- `button[2]` is digital 1: Left, Down, Right, Up, Start, R3, L3, Select as bits 7..0 *(order unverified)*.
- `button[3]` is digital 2: Square, Cross, Circle, Triangle, R1, L1, R2, L2.
- `button[4..7]` are the right stick X and Y, then the left stick X and Y (0..255, center 0x80).
- `button[8..19]` are the pressure values. `button[20..23]` are the sensors X, Y, Z (center 512) and G (399, the
  value that xspe reports).
- With no `cellPadInit`, each call returns `CELL_PAD_ERROR_UNINITIALIZED` (0x80121104).
- A second `cellPadInit` returns `CELL_PAD_ERROR_ALREADY_INITIALIZED` (0x80121103).

In xspe (`pad.lisp`): `cellPadInit`, `End`, `GetData`, `GetInfo2`, `SetPortSetting` and `SetActDirect`.

- The input comes from the host: `host-pad-state` gives the connection and the digital buttons, and
  `host-pad-axes` gives the two sticks.
- The unix resolute has no input devices. With SDL3, the keyboard and the first gamepad are pad 0 (`docs/run.md`).
- In press mode, a pressed button has the full pressure (255). The motion sensors are at rest.
- `len` is always 24. The report of 0 when nothing changed is TODO.

## 6. cellFs (library `sys_fs`)

- `cellFsOpen(path, flags, fd*, arg, size)`: the flags are like POSIX, in octal. They are `RDONLY` 0, `WRONLY` 1,
  `RDWR` 2, `CREAT` 0100, `EXCL` 0200, `TRUNC` 01000, `APPEND` 02000 and `MSELF` 010000.
- `cellFsRead/Write(fd, buf, n u64, done*)`, `cellFsLseek(fd, off s64, whence, pos*)`, `cellFsClose`.
- `cellFsStat/Fstat` (`CellFsStat`: mode, uid, gid, atime, mtime, ctime, size u64, block size u64). The modes are
  `S_IFDIR` 040000 and `S_IFREG` 0100000.
- `cellFsMkdir`, `cellFsOpendir/Readdir/Closedir` (`CellFsDirent`: type, name length, name [256]).
- `cellFsUnlink`, `cellFsRmdir`, `cellFsRename`, `cellFsTruncate/Ftruncate`, `cellFsGetFreeSize`,
  `cellFsFGetBlockSize`.
- `cellFsAioRead/Write` (async, with a callback). `cellFsSdataOpen` opens encrypted SDATA and EDATA files, the game
  data that NPDRM protects.
- Paths are absolute (`/dev_bdvd/...`, `/dev_hdd0/...`, `/app_home/...`). A path has 1024 bytes at most
  (`CELL_FS_MAX_FS_PATH_LENGTH`). xspe accepts 1023 bytes at most, before the terminator.
- The errors use the LV2 codes (`CELL_ENOENT`, `EBADF`, `EISDIR` and others).
- Disc files are read-only (`EROFS` on a write). Games open many files at the same time. In xspe the descriptors
  start at 3, and the limit is 64 (`fs-fd-max`).
- xspe keeps all paths below the root of the host: `$KIT_FS_ROOT`, by default `./kit-fs`.
- `/dev_bdvd` is the disc image that the game booted from. When the boot is from a host file, `$KIT_BDVD` gives
  `/dev_bdvd`. `$KIT_APP_HOME` gives `/app_home`.
- xspe resolves `.` and `..` first, and refuses a `..` above the root.
- In xspe: open, read, write, lseek, close, stat, fstat, mkdir, the directory functions, unlink, rmdir, rename,
  truncate and ftruncate. SDATA and AIO are TODO.

## 7. cellGame, cellSysCache, cellDiscGame

- `cellGameBootCheck(type*, attributes*, size*, dirName*)` tells what booted: a disc game
  (`CELL_GAME_GAMETYPE_DISC` 1) or an HDD game (2), with the content size.
- The game must call it before `cellGameContentPermit(contentInfoPath, usrdirPath)`. That function returns the
  paths that the game then uses (`/dev_bdvd/PS3_GAME`, `/dev_bdvd/PS3_GAME/USRDIR`).
- `cellGameDataCheck(type, dirName, size*)` is for game data in `/dev_hdd0/game/<dir>` (installed data, patches).
  `cellGamePatchCheck` also exists.
- `cellGameCreateGameData` installs data. It needs a temporary directory, which it then moves into position.
- `cellGameGetParamInt/String(id)` read PARAM.SFO: the title, the title id, the version, the parental level, the
  resolution and the sound format.
- Also `cellGameGetSizeKB` and `cellGameGetDiscContentInfoUpdatePath`.
- `cellSysCacheMount(param*)` mounts `/dev_hdd1`, a scratch cache with a cache id as its key. It returns if the
  cache is clear. `cellSysCacheClear` clears it.
- `cellDiscGameGetBootDiscInfo` is for disc checks.

In xspe (`game.lisp`):

- `BootCheck` (a disc game), `PatchCheck` (never a patch), `DataCheck`, `ContentPermit`, `GetParamInt/String`,
  `GetSizeKB` and the update path.
- The system cache mount and clear.
- The PARAM.SFO comes from `hle-set-game-sfo` (the loader) or from `/dev_bdvd/PS3_GAME/PARAM.SFO`.
- `CreateGameData`, `DeleteGameData`, `SetParamString`, `ContentErrorDialog` and the themes are TODO.

## 8. cellSaveData (in `cellSysutil`)

- The families:
  - `cellSaveDataListSave2/ListLoad2` (the game shows a list)
  - `FixedSave2/FixedLoad2` (a fixed directory)
  - `AutoSave2/AutoLoad2` (no UI)
  - `UserListSave/...` (for each user)
  - `ListDelete`, `ListImport/Export` and the `Enable*` overlay variants.
- Each operation is a **sequence of guest callbacks**:
  1. A list or fixed callback selects the directory.
  2. A status callback gets the PARAM.SFO and the file list of the directory. The game tells what to do, and can
     make the directory again.
  3. File callbacks follow, again and again. Each callback reads, writes or deletes one file, with offsets.
  4. The sequence stops when the game returns "done".
- The results are in callback structs (`result`: `CELL_SAVEDATA_CBRESULT_OK_NEXT`, `OK_LAST`, error codes and
  others).
- Save directories are in `/dev_hdd0/home/<userid>/savedata/<dir>/`. Each directory has a PARAM.SFO, `ICON0.PNG`,
  `PIC1.PNG` and the files of the game.
- The PARAM.SFO has the category `SD`, `SAVEDATA_DIRECTORY`, `SAVEDATA_LIST_PARAM`, `TITLE`, `SUB_TITLE`, `DETAIL`,
  `PARENTAL_LEVEL` and `ATTRIBUTE`.
- On hardware, secure files have encryption. Plain files are correct for an emulator.

In xspe (`savedata.lisp`):

- List save and load (and the 2 variants), auto save and load (and the 2 variants), list delete.
- There is no dialog. The focused entry is the selection, and an empty selection is `CELL_CANCEL`.
- The callbacks run through the own thunk of the function, stage by stage.
- An error from a callback stops the operation with `CELL_SAVEDATA_ERROR_CBRESULT`.
- Fixed, list auto, user, delete, import and export are TODO.

## 9. cellAudio, cellAudioOut

- `cellAudioInit`, `cellAudioPortOpen(param*, port*)` (2 or 8 channels, 8, 16 or 32 blocks, attributes).
- `cellAudioGetPortConfig(port, config*)` gives the **EA of the ring buffer** of the port and the **address of its
  read index**.
- Also `cellAudioPortStart/Stop/Close`, `cellAudioGetPortTimestamp`, `cellAudioGetPortBlockTag`,
  `cellAudioSetPortLevel` and `cellAudioAddData` (it mixes data into a port).
- `cellAudioCreateNotifyEventQueue` and `SetNotifyEventQueue` send an event in each period. This is the usual way
  to wake audio threads.
- The mixer uses one block in each period: **256 samples at 48 kHz (5.33 ms)**. The samples are big-endian f32,
  with the channels interleaved.
- The game writes ahead of the read index. It polls the index (u64), or learns it from the notify event.

In xspe (`audio.lisp`):

- Ports, read indices, block tags, timestamps and `AddData`.
- The host clock drives the period (`audio-update`). Each cellAudio call and the run loop call it.
- The blocks go to `host-audio-block`.
- The notify event queues are TODO (`defhle-todo`).

## 10. cellSync, cellSync2

- **cellSync** (library `cellSync`) has a mutex, a barrier, a read and write lock (RWM), a queue and a lock-free
  queue (LFQueue).
- These **objects are in guest memory, and the PPU and the SPU share them**. The operations are atomic updates of
  128-byte lines (on the SPU, with `getllar` and `putllc`).
- The library checks the alignment (`CELL_SYNC_ERROR_ALIGN`). An HLE must keep the exact layout in memory, because
  SPU code changes the same objects.
- **cellSync2** has a mutex, a condition, a semaphore and a queue. Each has thread types that you can plug in (PPU
  thread, SPURS task and others), and queries of the buffer size.

In xspe (`sync2.lisp`):

- The attributes and the buffer sizes of the four objects.
- Mutex and semaphore: init, finalize, lock, trylock, unlock, acquire, release and count.
- A lock or an acquire that must wait for a different thread calls `hle-retry`, and tries again when the thread
  next runs.
- A second lock of a mutex that is not recursive, by the same thread, gives `CELL_SYNC2_ERROR_DEADLK`.
- Conditions, queues and SPURS waiters are TODO.

## 11. cellSpurs and SPU libraries

- `cellSpurs` (SPU Runtime System) is a kernel that runs on SPU thread groups. It schedules workloads: task sets,
  job chains and custom policy modules.
- The initialization makes an SPU thread group, event queues and handler PPU threads. It also makes a large shared
  structure (`CellSpurs`, 4 KiB or 8 KiB, aligned to 128 bytes).
- **SPU code reads and writes that structure directly.**
- Emulators do one of two things. They run the real SPU kernel code from the firmware, which an HLE project does
  not have. Or they implement the SPU kernel behavior again.
- This is one of the most difficult parts of PS3 HLE. Make a plan before you start.
- It needs SPU thread groups, event queues, atomics and the SPU description in `src/isa/spu`.
- `cellSpursJq`, `cellFiber` (PPU fibers), `cellDaisy` and `libsre` come after it.

## 12. sceNp, sceNpTrophy and network

- `sceNp` (PSN): `sceNpInit(poolsize, pool*)`, `sceNpManagerGetStatus` and `sceNpManagerGetNpId`. Games accept
  "signed out" and offline.
- `sceNpDrmIsAvailable(k_licensee, path)` checks an EDATA or SDATA license. The klicensee is important for NPDRM
  data files.
- `sceNpTrophy`: `Init` and `CreateContext(context*, commId, commSign, options)`. Also `CreateHandle`,
  `GetRequiredDiskSpace`, `UnlockTrophy`, `GetGameInfo` and `GetTrophyUnlockState`.
- `RegisterContext(context, handle, statusCb, arg, options)` gives a sequence of status callbacks: install,
  process, setup and others. The game waits for them.
- In xspe (`trophy.lisp`): init and term, contexts, handles, register with callbacks, disk space 0, and unlock with
  no trophies. The game info, the trophy info and the icons are TODO.
- `cellNetCtl`, `sys_net` and `libnet`: games ask for the state of the connection. Offline, the answer
  "disconnected" is usually sufficient.

## 13. Media and utility libraries

- `cellResc`: resolution scale and PAL and NTSC conversion. It works with GCM, thus it needs the RSX side.
- `cellPngDec`, `cellJpgDec`, `cellGifDec`: image decoders with callbacks for memory and streams.
- In xspe, `pngdec.lisp` implements cellPngDec over `src/lib/png.lisp`: `Create`, `Destroy`, `Open`,
  `ReadHeader`, `SetParameter`, `DecodeData` and `Close`.
  - It decodes on the thread of the caller, at once. The output is 8-bit RGBA or ARGB.
  - The `Ext` calls and the chunk getters are TODO.
- `cellFont` and `cellFontFT`: font output. They need font files. System fonts are firmware data, thus an HLE needs
  free replacements.
- `cellL10n`: character set conversion (UTF-8, UTF-16, SJIS and others).
- `cellRtc`: the clock and the calendar. The ticks are µs from 0001-01-01.
- `cellUserInfo`. `cellVdec`, `cellAdec`, `cellDmux` and `cellPamf` decode the video and audio of PAMF movies
  (heavy).
- `cellSail` (a media player), `cellMic`, `cellCamera`, `cellUsbd`, `cellKb` and `cellMouse` (also in `sys_io`).
- `cellSsl` and `cellHttp` (network).

## 14. Patterns for all of them

- **Examine the order of the calls of the game** and the error that it expects. Examples of these errors:
  "not initialized", "already initialized" and "bad argument". Games make decisions on these errors.
- Write **all of each output structure**, also the padding and the reserved fields that the game can read. Set
  them to zero.
- **Callbacks** must run on a guest thread, at the time that the game expects. That is in a `Check` or `Wait`
  call, on a thread of the library, or on an event queue.
- Never run a callback synchronously in an HLE call that has no relation to it.
- **Handles and ids** must look like the real ones when games validate them: not zero, and stable. But nothing must
  depend on their exact values.
- **Threads of the library** (audio, sysutil, SPURS handlers) are real PPU threads on hardware. With the scheduler,
  make them as threads. Do not do their work in calls that have no relation to them.
- Prefer a minimal body that works over `defhle-todo` and `CELL_OK` when the game reads an out-parameter. A TODO
  does not write it, and then the game reads garbage.
