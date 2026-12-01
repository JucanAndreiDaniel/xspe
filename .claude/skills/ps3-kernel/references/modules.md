# Modules, NIDs, executables and boot

Facts from xspe's `src/sys/ps3/lv2/nid.lisp`, `abi.lisp`, `src/sys/ps3/loader/*.lisp` and README
(which cite RPCS3's `PPUModule.cpp`, `sys_process.h`, `key_vault` as facts), plus public
PS3 developer-wiki knowledge. *(unverified)* marks memory-only details.

## Contents

1. NIDs
2. Library imports (libstub) and how binding works
3. Library exports (libent) and module info
4. The process parameter segments
5. SELF containers and decryption
6. Discs, PARAM.SFO, paths
7. Boot: from EBOOT.BIN to main
8. TLS
9. Exit, atexit, exitspawn
10. Guest memory map

## 1. NIDs

* A NID is the first 4 bytes of `SHA-1(name ‖ suffix)`, read **little-endian**, with the
  fixed 16-byte suffix `67 59 65 99 04 25 04 90 56 64 27 49 94 89 74 1A`
  (`*nid-suffix*`). Example: `(nid "sys_initialize_tls")` = `#x744680A2`.
* Functions (FNID) and variables (VNID) use the same hash. C++ functions are hashed
  by their mangled names.
* A NID identifies a symbol **within a library**: the same NID can appear in two libraries;
  xspe indexes `(module, nid)` and rejects duplicate NIDs within one module.
* Some symbols are known only by NID (names never leaked). Register them with
  `(:nid #x...)` and a descriptive label, and say in a comment where the NID came from.
* A few late-SDK libraries are said to use a different hashing scheme *(unverified)*:
  if a NID computed from a believed name does not match the import, do not force it,
  register the observed NID.
* Reserved module NIDs *(unverified)*: `module_start` `0xBC9A0086`, `module_stop`
  `0xAB779874`, `module_info` `0xD7F43016`.

## 2. Imports (libstub)

`sys_process_prx_param` (segment `0x60000002`, magic `0x1B434CEC`) gives
`libstub_start`..`libstub_end`: an array of import records (`ppu_prx_module_info`,
0x2C bytes; xspe `define-guest-struct libstub`):

| Field | Type | |
|---|---|---|
| size | u8 | 0x2C |
| unk0 | u8 | |
| version | u16 | |
| attributes | u16 | |
| num-func / num-var / num-tlsvar | u16 each | |
| info-hash, info-tlshash | u8 each | |
| unk1 | u8[2] | |
| name | u32 | EA of the library name string ("sysPrxForUser", "cellGcmSys", "sys_fs", ...) |
| fnids | u32 | EA of `num-func` u32 FNIDs |
| fstubs | u32 | EA of `num-func` u32 slots: the slot receives the **address of the function's OPD** |
| vnids, vstubs | u32 | variable imports: NIDs and reference lists to patch |
| unk4, unk5 | u32 | TLS variable imports |

The game's call stub loads the slot, then the OPD's entry and TOC, saves r2, and
`bctr`s. xspe binds: `(hle-find-module name-ea len)` → module index,
`(hle-resolve module nid)` → function index (or `(hle-bind-unknown module nid)`), then
writes `(hle-opd-address k)` to the slot. Variable and TLS-variable imports are logged
only (TODO): a game that reads an imported variable (e.g. a library's global struct)
needs them implemented as guest data plus relocation of every reference.

## 3. Exports (libent) and module info

`libent_start`..`libent_end` (in `sys_process_prx_param` for the main executable; in the
module info for a PRX) holds export records *(layout unverified)*: size u8 (0x1C), u8,
version u16, attributes u16, num-func, num-var, num-tlsvar (u16), info-hash, info-tlshash
(u8), 2 bytes, then u32 EAs of the name, the NID table and the address table (function
OPDs, then variable addresses). An entry with attribute `0x8000` and no name lists the
module's own `module_start`/`module_stop`/`module_info`. A PRX also has a `module_info`
record (name, version, TOC, libent and libstub ranges) and relocations (`PT_SCE_PPURELA`
segment type `0x700000A4` *(unverified)*). PRX loading is TODO in xspe.

## 4. Process parameters (segment `0x60000001`, magic `0x13BCC5F6`)

`sys_process_param`: size, magic, version, `sdk_version`, `primary_prio` (s32, e.g. 1001),
`primary_stacksize`, `malloc_pagesize` (64 KiB or 1 MiB), `ppc_seg`, plus later fields
(crash dump params) in newer SDKs. The loader reads it into `*proc-sdk-version*`,
`*proc-prio*`, `*proc-stack-size*`, `*proc-malloc-pagesize*`.

## 5. SELF containers

* The SCE header (`"SCE\0"`, version, **key revision** u16, header type 1 = SELF,
  metadata offset, header and data lengths), an extended header with offsets to the app
  info (auth id, vendor id, **program type**: 1 LV0, 2 LV1, 3 LV2, **4 APP**, 5 ISO
  module, 6 secure loader, **8 NPDRM**; version), the ELF header and program/section
  headers, section info (offset, size, compressed, encrypted per segment), the SCE
  version info and control infos (type 3 = the **NPD** header: magic `"NPD\0"`, licence
  type 1 network / 2 local / 3 free, app type, 48-byte content id, digests).
* Metadata info (key + IV, 0x40 bytes) is **AES-256-CBC** encrypted with the ERK/RIV of the
  program type and key revision. NPDRM adds a first layer: **AES-128-CBC** with the
  klicensee, itself decrypted with `NP_KLIC_KEY`; free content uses `NP_KLIC_FREE`; licensed
  content uses the user's `.rap` (turned into the klicensee by a fixed AES + permutation
  procedure) or a klicensee the host derives from `act.dat` + IDPS.
* The metadata header, section headers and section keys are **AES-128-CTR** with the
  metadata key/IV; each section is AES-128-CTR with its own key/IV, then possibly
  **zlib**. Debug SELFs (revision bit `0x8000`) are plain.
* xspe: `src/sys/ps3/loader/self.lisp`, `keys.lisp`, `src/lib/aes.lisp`, `inflate.lisp` (key tables as
  data from RPCS3's `key_vault`). The host interfaces supply the disc key
  (`host-disc-key`, `KIT_DISC_KEY`) and licences (`host-npdrm-license`, `$KIT_RAP_DIR`,
  `KIT_KLICENSEE`). Section hashes (HMAC-SHA1) are not checked yet.

## 6. Discs, PARAM.SFO and paths

* Disc layout: `PS3_DISC.SFB`, `PS3_GAME/PARAM.SFO`, `PS3_GAME/USRDIR/EBOOT.BIN`,
  `PS3_GAME/LICDIR/LIC.DAT`. Encrypted disc images alternate plain/encrypted regions per
  the region table in sectors 0..1; encrypted sectors are AES-128-CBC with the disc key and
  the sector number as IV (`src/sys/ps3/loader/disc.lisp`, over `src/lib/iso.lisp`). A decrypted image keeps the table, so
  the loader checks `LIC.DAT` and `EBOOT.BIN` contents to tell.
* PARAM.SFO (PSF, **little-endian**): magic `"\0PSF"`, version, key and data table
  offsets, entry count; entries {key offset u16, format u16 (`0x0004` utf8-special,
  `0x0204` utf8, `0x0404` int32), length, max length, data offset}. Keys: `TITLE`,
  `TITLE_ID`, `CATEGORY` (`DG` disc game, `HG` HDD game, `GD` game data, `SD` save data),
  `APP_VER`, `VERSION`, `PS3_SYSTEM_VER`, `ATTRIBUTE`, `BOOTABLE`, `PARENTAL_LEVEL`,
  `RESOLUTION`, `SOUND_FORMAT`. `src/sys/ps3/loader/psf.lisp` reads it; mods-def adds a writer.
* Mount points games use: `/dev_bdvd` (disc, `/dev_bdvd/PS3_GAME/USRDIR/...`),
  `/dev_hdd0/game/<TITLE_ID>/USRDIR` (installed data and patches),
  `/dev_hdd0/home/00000001/savedata/<dir>`, `/dev_hdd1` (system cache, via
  `cellSysCacheMount`), `/app_home` (the host's directory on dev kits; many games try it),
  `/dev_usb000`. xspe's cellFs sandboxes all paths under the host's root
  (`$KIT_FS_ROOT`, mods-def).

## 7. Boot

What LV2 + liblv2 do, and what `ldr-boot` (`src/sys/ps3/loader/boot.lisp`) reproduces without
liblv2.sprx:

1. Read `EBOOT.BIN` (from the ISO: PARAM.SFO is shown first), decrypt the SELF to an ELF.
2. Load `PT_LOAD` segments (zero the rest of memsz); note `PT_TLS` (7) and the two
   parameter segments; bind every import (section 2).
3. Create the primary PPU thread: stack of `primary_stacksize` (HLE stack arena at
   `0xD0000000`), argv/envp at its top, **r1 0x70 below them**.
4. Run `sys_initialize_tls` on the PT_TLS segment (r13).
5. Registers: r3 argc, r4 argv, r5 envp, r6 envc, r7 thread id, r8/r9/r10 TLS address /
   file size / memory size, r11 entry OPD, r12 malloc page size; pc and r2 from the entry
   OPD; **LR = the thunk of `sys_process_exit`**.
6. The game's CRT (`_start`) runs `.init`/C++ constructors and calls `main(argc, argv)`.

On hardware liblv2's start code also starts the game's PRX dependencies' `module_start`
and calls `sys_initialize_tls` itself; with HLE libraries there are no firmware module
starts to run.

## 8. TLS

`sys_initialize_tls(main_thread_id, tls_seg_addr, tls_seg_size, tls_mem_size)`
(sysPrxForUser) records the TLS image. Each thread's block (xspe `prx4user.lisp`):
a 0x30-byte system area, then the image's file bytes, then zeros to the memory size; **r13
points 0x7000 bytes past the start of the image** (the PowerPC TLS bias). Threads created
later get a fresh block. `__tls_get_addr` is the slow path for dynamic TLS (TODO).

## 9. Exit, atexit, exitspawn

* `exit(status)` (libc in the game) runs `atexit` handlers and static destructors, then
  calls `sys_process_exit(status)` (sysPrxForUser), which runs the library's own exit
  handlers and calls `_sys_process_exit` (syscall 22). Returning from `main` reaches the
  same path; xspe also sets LR of the primary thread to the `sys_process_exit` thunk.
* Per-thread exit handlers: `sys_ppu_thread_register_atexit` /
  `sys_ppu_thread_unregister_atexit` (sysPrxForUser) run when a thread exits
  (implemented in `prx4user.lisp`: the thread's entry returns to the
  `sys_ppu_thread_exit` thunk, which tail-calls each handler, then frees the TLS).
* **exitspawn**: `sys_game_process_exitspawn` / `sys_game_process_exitspawn2`
  (sysPrxForUser) end the process and start another executable (path, argv, envp, data
  block, priority, flags) through `_sys_process_exit2` (26). Multi-EBOOT games and
  launchers use it. `sys_process_atexitspawn` / `sys_process_at_Exitspawn` register hooks
  around it *(unverified names)*.
* A game that calls `cellSysutilCheckCallback` and receives
  `CELL_SYSUTIL_REQUEST_EXITGAME` (0x0101) is expected to clean up and exit within a few
  seconds.

## 10. Guest memory map

| Range | Use |
|---|---|
| `0x00010000`.. | the executable's segments (text at `0x10000`, data after) |
| `0x20000000`.. | PRX modules on hardware *(unverified)* |
| `0x2DF00000` / `0x2DF80000` | xspe HLE thunks / OPDs (8 bytes per function) |
| `0x2E000000` (16 MiB) | xspe HLE objects (TLS area, GCM context, ...) |
| `0x30000000` (213 MiB) | user memory (`sys_memory_allocate`; heaps) |
| `0x40000000`..`0xBFFFFFFF` | `sys_mmapper` reservations *(unverified bounds)* |
| `0x60000000`..`0x7FFFFFFF` | xspe loader staging (files being read/decrypted; never visible to the PS3 process). It lies inside the mmapper range: revisit when `sys_mmapper_*` is implemented |
| `0xC0000000` | RSX local memory (256 MiB window; 249 MiB usable) |
| `0xD0000000` | PPU thread stacks |
| `0xE0000000` | raw SPU MMIO *(unverified)* |
| `0xF0000000` | SPU thread local stores / SPU-visible mappings *(unverified)* |

Effective addresses are 32-bit; the unix resolute maps all 4 GiB at start-up and the
Lisp only decides which addresses are handed out.
