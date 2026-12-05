<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/ctr: Nintendo 3DS

`XSPE_MACHINE=ctr`. It runs a 3DS application on the ARM11 with Horizon's kernel and its
services as HLE. Its references are ScarletNX's `src/3ds` and its `docs/platforms/3ds`
(`[SCARLETNX]`, docs/refs.md) and 3DBrew's pages (`[3DBREW]`). Facts from them are marked
*(unverified)* where they are not checked against the console.

```
cmake -S . -B build-ctr -G Ninja -DXSPE_MACHINE=ctr
cmake --build build-ctr
build-ctr/kit --headless --deterministic --frames 300 Game.cia
```

`IMAGE` is a CIA (`.cia`), an NCSD (`.3ds`, `.cci`), an NCCH (`.cxi`) or a 3DSX (`.3dsx`).
It must not be encrypted. The loader refuses an encrypted NCCH or CIA content by name, because
its keys are not described yet.

## The hardware

- CPUs: the ARM11 MPCore (ARMv6K) runs the application: 2 cores at 268 MHz (the New 3DS has 4
  at 804 MHz). The ARM946E-S does security and the ARM7TDMI runs DS and GBA software. Neither
  is emulated: the services that would talk to them are HLE.
- Memory: 128 MiB of FCRAM (the New 3DS has 256) and 6 MiB of VRAM.
- GPU: the DMP PICA200: src/isa/pica as a guest (its README), in the machine through
  `gpu.lisp` and `gpulcd.lisp`, drawn by the pair `src/isel/picavk.lisp` (`gpuvk.lisp`).

## Layout

| Area | Mode | What |
|---|---|---|
| `src/sys/ctr` | always | memory map (`params.lisp`); page states and FCRAM's pages, `ctr-paddr->vaddr` (`mem.lisp`); loader (`loader/`: BLZ, NCCH and ExeFS, CIA, NCSD, 3DSX, SMDH, the RomFS's place, the process's start); CPU run loop and the SVC (`cpu.lisp`); the GPU's registers, GX commands and LCDs (`gpu.lisp`, `gpulcd.lisp`), its triangles through the presenter (`gpuvk.lisp`); entry (`main.lisp`) |
| `src/sys/ctr/kernel` | hle | Horizon's kernel: SVCs, threads, synchronization objects, handles, memory, and the CTR IPC with the services (`ipc/`, `service/`) |

`XSPE_MODE=lle` (`XSPE_MACHINE_HLE_AREAS`) leaves the kernel out. The machine then loads the
program and runs it raw, up to its first SVC, where it stops with "no kernel".

## The CPU

The model is `XSPE_A32_MODEL`, which defaults to `arm11`: the ARM11 MPCore's ARMv6K with VFPv2
and its CP15. The kernel keeps TPIDRURO (the TLS slot) and TPIDRURW for each thread.

An SVC stops the state with its pc at the instruction. The run loop reads its immediate, moves
the pc past it and calls the kernel's `ctr-svc`. The thread's TLS slot is at
`#x1FF82000 + #x200 * slot`, and TPIDRURO points at it.

The guest's time is one tick per instruction at 268111856 Hz. It jumps ahead when no thread
is ready. A frame is a vblank, 1/60 s of that clock.

## Memory

The application's virtual space is the core's flat 4 GiB, as `params.lisp` lays it out.
The flat space has no aliases, but the console maps every FCRAM page twice: at its mapping and
in the linear heap. The machine keeps the linear heap's pages at the bottom of the
application's region and other mappings' pages at its top. A physical address of the latter
leads to the virtual address it is mapped at (`ctr-paddr->vaddr`).

What needs a true alias is refused by name: `ControlMemory` MAP and UNMAP, and a memory block
mapped at a second address.

## IPC and the services

The CTR IPC is a command of 64 words at TLS + `#x80` (ScarletNX's `docs/platforms/3ds/ipc.md`).
ScarletNX's CTR `.swipc` files are copied as they are into `service/`, and
`tools/swipcgen --ctr` generates `ipc/gen/ifaces.lisp` from them. The target `ctr_ipc_gen`
makes it again. The commands that the `.swipc` files do not list are written in Lisp in each
service's file, as ScarletNX writes them in C.

Services: `srv:`, `APT:U`/`APT:A`/`APT:S`, `fs:USER` (with the RomFS, SDMC and save data on the
host below `KIT_FS_ROOT`), `hid:USER`/`hid:SPVR`, `ir:rst`, `gsp::Gpu`, `cfg:u`/`cfg:s`/`cfg:i`,
`ptm:u`/`ptm:sysm`, `ndm:u`, `ac:u`, `csnd:SND`, and `dsp::DSP`. The DSP is a named gap: its
firmware is not loaded and nothing plays. A service name that the kit does not have gets a
stand-in session. That session answers each command with success, and says so once per name.

## Gaps

- The PICA200 (the `pica` branch): until it lands, nothing is drawn.
- The DSP's audio, cameras, networking, NFC and the applets.
- Encrypted content: its keys and their derivation.
- Page aliasing (see Memory).
- A second core: application threads asking for core 1 run on core 0.

## Inputs

Applications and keys come from local paths given on the command line. No game, ROM, firmware
or key goes into git. A golden file holds only hashes and counts (`docs/tests.md`).

## The command line

`kit [options] IMAGE`. The options and settings of every machine, what the
command line refuses and what a run says first are in
[docs/run.md](../../../docs/run.md#options-of-every-machine). This page has
the machine's own.

<!-- modes -->
Modes: `hle`, `lle` (the first is the default; `-DXSPE_MODE`).

<!-- options -->
| Option | Default | |
|---|---|---|
| `--state-hash` | off | at the end: a hash of the CPU's registers and of the code and heap |
