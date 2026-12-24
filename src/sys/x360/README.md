<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/x360: Xbox 360

The Xbox 360 machine built on `src/isa/ppc` (model `xenon`, 64-bit big-endian PowerPC with VMX).

## What is described

- **CPU (`src/isa/ppc/model/xenon.lisp`, `sched.lisp`, `loop.lisp`):** Tri-core IBM Xenon at
  3.2 GHz (6 hardware threads, 49.875 MHz timebase, 128-byte cache line and reservation granule),
  running PowerISA 2.02 + VMX instructions with `lib:run-until-frame-end` frame stepping and
  60 Hz VSync events.
- **Memory map (`mem.lisp`):** 512 MiB unified big-endian GDDR3 physical pool
  (`00000000h`–`1FFFFFFFh`, with `A0000000h`/`C0000000h` physical alias translation), virtual
  heap (`40000000h`–`6EFFFFFFh`), thread stacks (`70000000h`), per-thread KPCR (`80000000h`),
  HLE thunk table (`80010000h`), kernel exported data (`80030000h`), and XEX2/ELF64 image
  space (`82000000h`–`9FFFFFFFh`).
- **Loader (`loader.lisp`):**
  - **XEX2 (`"XEX2"`):** Parses the optional header directory (`XEX_HEADER_FILE_FORMAT_INFO`,
    `XEX_HEADER_ENTRY_POINT`, `XEX_HEADER_IMAGE_BASE_ADDRESS`, `XEX_HEADER_IMPORT_LIBRARIES`,
    `XEX_HEADER_DEFAULT_STACK_SIZE`), unpacks uncompressed (`compression_type = 0`) and
    basic-compressed (`compression_type = 1`) basefiles (mapping PE32 sections when an `MZ`/`PE`
    header is present), and binds `xboxkrnl.exe` and `xam.xex` imports by library and ordinal.
    Encrypted basefiles (`encryption_type != 0`) and LZX/delta compressed basefiles
    (`compression_type >= 2`) are refused cleanly by name.
  - **ELF64 / flat binary:** Loads big-endian 64-bit PowerPC ELF64 (`EM_PPC64`) `PT_LOAD`
    segments or a raw big-endian PPC64 binary at `82000000h`.
- **Kernel & XAM HLE ([src/os/x360krnl](../../os/x360krnl/README.md); this machine's hooks in `krnlhw.lisp`):** Ordinal-indexed HLE dispatch for `xboxkrnl.exe` and
  `xam.xex` via `hletrap <slot>; blr` thunks and direct `sc` syscalls: physical and virtual
  memory allocation/query/free (`MmAllocatePhysicalMemory*`, `MmFreePhysicalMemory`,
  `MmGetPhysicalAddress`, `MmQueryAllocationSize`, `MmQueryStatistics`,
  `NtAllocateVirtualMemory`, `NtFreeVirtualMemory`), threads/TLS/time (`ExCreateThread`,
  `ExTerminateThread`, `KeQueryPerformanceFrequency`, `KeQuerySystemTime`, `KeTls*`,
  `KeDelayExecutionThread`, `NtYieldExecution`), debug/strings/modules (`DbgPrint`,
  `RtlInitAnsiString`, `RtlInitUnicodeString`, `XexGetProcedureAddress`), display control and
  presentation (`VdQueryVideoMode`, `VdSetDisplayMode`, `VdSwap`), exported kernel data
  (`XboxKrnlVersion`, `XboxHardwareInfo`, `KeTimeStampBundle`, `ExConsoleGameRegion`), and
  XAM input/lifecycle (`XamInputGetState`, `XamLoaderTerminateTitle`).
- **Display (`present.lisp`, `show.lisp`):** Big-endian `X8R8G8B8` and `R5G6B5` framebuffer
  scan-out via `VdSwap`, frame hashing (`--frame-hash`), and presenter integration.

## What is not described yet

- VMX128 register bank extensions (`vr32`–`vr127` and D3D pack/unpack/dot instructions)
- Retail/devkit XEX2 AES-128-CBC decryption and LZX/delta basefile decompression
- Xenos GPU command buffers (PM4) and unified shader microcode ISA
- Multi-threaded SMP scheduling across the 6 hardware threads, audio (XMA), and storage/filesystem

## Building and testing

```sh
cmake -B build-x360 -G Ninja -DXSPE_MACHINE=x360 -DXSPE_ENABLE_TESTING=ON
cmake --build build-x360 --target kit.x360.xenon.hle
ctest --test-dir build-x360 -R '^(x360_|lower_x360_)' --output-on-failure
```

## References

Cited in `docs/refs.md` under *Xbox 360 (src/sys/x360)* (`[FREE60]`, `[XENIA]`, `[PPCISA]`).

<!-- modes -->
Modes: `hle` (`-DXSPE_MODE`).

<!-- options -->
| Option | Default | |
|---|---|---|
| `--frame-hash N` | 0: never | print a hash of the display picture every N frames |
