<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/xone: Microsoft Xbox One

An Xbox One (Gen8) title is a native x86-64 PE32+ executable that imports the console's DLLs
(`xgameruntime.dll`, `xmem.dll`, ...). xspe runs its code on the x86-64 interpreter through the
shared `src/sys/x64` area and the Xbox OS layer's runtime and HLE (`src/os/xbox`, `src/os/xbox/hle`),
specialised with the Gen8 Xbox One profile (`profile.lisp`).

Build: `-DXSPE_MACHINE=xone` (mode `hle`).
Run: `build-xone/kit.xone.x86.hle --no-gpu IMAGE.exe`.

<!-- modes -->
- `hle`: loads PE32+ executables and answers the console DLLs through `src/os/xbox/hle`.

<!-- options -->
No machine-specific options beyond the shared runner options (`docs/run.md`).

## What is there

| File | What |
|---|---|
| `machine.cmake` | the guests `x86` and `dx12` (the HLE area keeps a title's D3D12 objects in that model's reference state); the OS layer `src/os/xbox` (`XSPE_MACHINE_OS`); `XSPE_XBOX_PROFILE` pointing at `profile.lisp`; the HLE area `src/os/xbox/hle`; `XSPE_MACHINE_MAIN` pointing at `../xsx/main.lisp` |
| `files.cmake` | the D3D12 frame hooks that the HLE area calls, `../xsx/files.cmake`'s |
| `profile.lisp` | the Gen8 Xbox One profile: device type `2` (`XboxOne`, [BLACKWALL] `types.h`), analytics form `"Xbox One"`, title working-set limits (3 GiB GPU-optimal + 2 GiB standard = 5 GiB title DRAM out of 8 GiB DDR3), 32 MiB ESRAM constant, log tag `"xone"` |

Shared areas used unchanged:
- `src/sys/x64`: the x86-64 guest CPU loop and PE32+ loader ([PECOFF], rebase, imports by name and ordinal, delay-load imports, API-set resolution, TLS)
- `src/os/xbox`: the flat 4 GiB memory map, main-thread TEB/TLS start-up, thunks and runner hooks
- `src/os/xbox/hle`: `xgameruntime.dll`, `xmem.dll` and the console DLL export table (`gen/exports.lisp`, [BLACKWALL])

## Hardware notes (not yet modelled in full)

- CPU: AMD Jaguar, 8 cores at 1.75 GHz (x86-64, `src/isa/x86`)
- Memory: 8 GiB DDR3 (5 GiB title working set) and 32 MiB ESRAM
- GPU: AMD GCN (12 CUs, `src/isa/gcn` shaders already described; command streams and D3D11.x / D3D12.x HLE not connected yet)
- OS: hypervisor with Windows-based partitions; Era / XDK-specific WinRT and D3D11.x DLLs remain to be added alongside the shared GDK HLE

## Tests

`tests/sys/xone`:
- `xone_hookdecl` (no kit): reads and expands every file of the `xone` build with `ctil` and checks
  that every HLE declaration collected by `tools/ipclist` is in `ctil`'s hook table.
- `xone_load`: `mkxone.c` writes a self-contained PE32+ executable (`xone.exe`, no console, game or
  third-party file) and runs it under the native `xone` kit, checking `XGameRuntimeInitialize`,
  `XSystemGetDeviceType` / `XSystemGetConsoleType` (`2` = `XboxOne`), `XSystemGetAnalyticsInfo`
  (`"Xbox"` / `"Xbox One"`), `XMemGetWorkingSetStatistics` (5 GiB title limit, 3 GiB GPU-optimal),
  `XMemTransferMemory` bounds, `XMemAlloc`/`XMemFree`, `XMemVirtualAlloc`/`Query`/`Free`, unknown
  and ordinal-stub imports, and DIR64 base relocation.
