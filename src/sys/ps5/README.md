# src/sys/ps5: the PlayStation 5 (a stub)

`XSPE_MACHINE=ps5`. Package `SYS.PS5` (the machine's own files) and
`SYS.PS5.MAIN` (the binary's entry). This is a skeleton: the binary
loads an executable and its modules through the Orbis loader it shares
with the PS4 (`src/sys/orbis`), links them, and stops at the entry point,
as there is no x86-64 interpreter yet. It is meant to grow on top of what
the PS4 brings (x86-64 as a guest, the kernel HLE), adding only what the
PS5 does differently. No PS5 executable, firmware or shader program is used or
committed (docs/design.md, "Game content"); the fixtures are made by our
own tooling.

```sh
cmake -S . -B build-ps5 -DXSPE_MACHINE=ps5 && cmake --build build-ps5 --target kit
build-ps5/kit --no-gpu eboot.bin          # or a game's directory
```

```
orbis: module 0 eboot.bin at 00400000-0040C000 entry 00400000 type FE10 tls 0
orbis: 1 modules, 0 exports; imports: 0 from modules, 0 HLE, 1 unknown (1 functions)
ps5: entry 00400000 of 1 modules; imports: 0 from modules, 0 HLE, 1 unknown
ps5: stopped at the entry point (no x86-64 interpreter yet)
```

That is the fixture of `tests/sys/ps5/mkps5.c`, a program of ours: an
ET_SCE_DYNEXEC ELF whose code calls libSceAgc's `sceAgcInit` through a
JUMP_SLOT, and the same in a SELF with the PS5's magic and with the
PS4's (test `ps5_load`).

| File | What |
|---|---|
| `machine.cmake`, `files.cmake` | the guests (`x86`, `rdna`), interpreted; the Orbis area first (`XSPE_MACHINE_BASE sys/orbis`) with this machine's `params.lisp` (`XSPE_ORBIS_PARAMS`) |
| `params.lisp` | the PS5's constants of the shared area (in `SYS.ORBIS`): the SELF magics (`*self-magics*`, the PS5's and the PS4's) and version, the address layout |
| `package.lisp` | `SYS.PS5` and its exports |
| `hle/nid.lisp` | the PS5's own HLE functions by NID (`defps5hle`): one declared, `sceAgcInit`, which logs and returns `ORBIS_KERNEL_ERROR_ENOSYS` |
| `main.lisp` | the binary's entry: the shared loader's `orbis-load-game`, then a stop at the entry point |

## The hardware

Facts from Sony's announcement and Mark Cerny's presentation [ROADPS5]
(docs/refs.md); the shader ISA from AMD's RDNA 2 guide [RDNA2ISA].

| Part | What |
|---|---|
| CPU | 8 AMD Zen 2 cores, 2 threads each, at up to 3.5 GHz (the clock varies with the power budget). x86-64 with AVX2: the description is `src/isa/x86` as a guest, as for the PS4's Jaguar cores |
| GPU | an AMD GPU of the RDNA 2 generation: 36 compute units at up to 2.23 GHz, ray tracing. Its shader ISA is gfx10 (`src/isa/rdna`: the encodings so far) |
| Memory | 16 GiB GDDR6 on a 256-bit bus (448 GB/s), unified between CPU and GPU, as on the PS4 |
| Storage | an 825 GB SSD with a hardware decompressor (Kraken) |
| Audio | the Tempest 3D audio unit (a compute unit adapted for audio) |

The GPU's ISA level is a model of `src/isa/rdna` (`XSPE_RDNA_MODEL`):
`gfx1013` by default, as AnyPS5 [ANYPS5] decodes the PS5's shaders (the
RDNA 1, gfx10.1, instruction set with RDNA 2's ray-tracing BVH image
instructions; its `tools/gfx1013_isa_forms.txt`), or `gfx1030`, the
gfx10.3 of AMD's RDNA 2 guide. Both share every encoding family; they
differ in opcode tables and features.

## The system software

The PS5's system software is a descendant of the PS4's Orbis OS: a kernel
derived from FreeBSD, user programs as 64-bit little-endian x86-64 ELF
executables wrapped in SELF containers, system libraries as PRX modules
whose functions are imported and exported by NID (a hash of the symbol's
name), the same kernel interface for the most part. What differs for the
kit:

* **Executables.** A SELF container starts with one of two magics:
  `4F 15 3D 1D` (the PS4's, also what fake-signed PS5 executables carry)
  and `54 14 F5 EE`, which [ANYPS5] `tools/unwrap_self.py` accepts besides
  (`SELF_MAGIC_KERNEL = 0xEEF51454`) and reads with the same header and
  segment table (records of 32 bytes at offset `#x40`). The PS5 build
  loads both (`params.lisp`'s `*self-magics*`, which the shared loader's
  `self-magic-p` tests).
  The PS5 can run PS4 executables (backward compatibility). The ELF inside
  uses the same Sony program header types and ELF types as the PS4's.
* **Libraries.** The PS5 has its own set of system libraries and versions
  (graphics through libSceAgc instead of the PS4's libSceGnmDriver, among
  many), so its NID table is its own ([ANYPS5] `core/libs/prx` declares
  them). The HLE table here is a declaration only so far.
* **Graphics.** Command buffers in the PM4 packet format of the gfx10
  command processor, shaders in the RDNA ISA.

## What is stubbed

| Part | State |
|---|---|
| the CPU | `src/isa/x86` is in the build as a guest (`XSPE_GUESTS`), interpreted (`XSPE_MACHINE_INTERP`); the interpreter comes with the PS4 |
| the GPU | `src/isa/rdna`: state and encoding families, no semantics |
| the loader | the shared one (`src/sys/orbis`) with the PS5's constants (`params.lisp`): SELF or ELF, modules, relocations, imports by NID |
| the kernel, the libraries | one HLE declaration (`nid.lisp`); the shared HLE dispatch (`hle-resolve`) is a stub, so every import of the system's libraries is linked as unknown |
| the picture, pads, audio | nothing |

## Plan

1. The skeleton (this area, `src/isa/rdna`): done.
2. The PS5's loader parts on the shared Orbis loader: its SELF magic,
   its address layout, as build-time constants; a NID table of its own.
   `ps5` loads an ELF or SELF that our tooling makes and stops at its
   entry point: done. Next, with the PS4's x86-64 interpreter and HLE
   dispatch, run it to the first HLE call that is not implemented
   (`sceAgcInit`, bound through `defps5hle`).
3. The kernel HLE the PS4 and PS5 share, then the PS5's own libraries.
4. The GPU: the RDNA opcode tables generated from AMD's specification (a
   gfx10 variant of the PS4's `tools/gcngen`), the semantics, the pair to
   SPIR-V; the command processor's PM4 packets on the abstract graphics
   state.

## The command line

`kit [options] IMAGE`. The options and settings of every machine, what the
command line refuses and what a run says first are in
[docs/run.md](../../../docs/run.md#options-of-every-machine). This page has
the machine's own.

<!-- modes -->
Modes: `hle`, `lle` (the first is the default; `-DXSPE_MODE`).

The machine declares no option of its own.
