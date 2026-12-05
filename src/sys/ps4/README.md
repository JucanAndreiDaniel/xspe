# src/sys/ps4: the PlayStation 4

`XSPE_MACHINE=ps4`. Packages `SYS.PS4` (the machine) and `SYS.PS4.MAIN`
(the binary's entry), on top of the Orbis family's shared area
(`SYS.ORBIS`, src/sys/orbis/README.md), which the build loads first
(`XSPE_MACHINE_BASE`).

Guests: `x86` (the APU's eight Jaguar cores: x86-64, src/isa/x86 in its
guest role), `gcn` (the GPU's shaders, src/isa/gcn) and `pm4` (the GPU's
command processor, src/isa/pm4). The binary interprets them (`XSPE_MACHINE_INTERP`): there is
no x86 -> x86 pair yet, and guest code is never run natively.

| File | What |
|---|---|
| `machine.cmake`, `files.cmake` | the guests, the shared area, the entry |
| `params.lisp` | the PS4's constants for src/sys/orbis: SELF magic and version, the address layout |
| `package.lisp` | `SYS.PS4` |
| `main.lisp` | the binary's entry (docs/run.md) |
| `display.lisp` | the display: 16 scan-out buffers (address, VideoOut pixel format, tiling, size, pitch), flips, buffer labels at `+display-labels+`; a flipped buffer is read from guest memory, detiled (`isa.pm4:tile-offset`, Display2DThin) and shown as a picture through the presenter |
| `gpu.lisp` | submissions: `gpu-submit` runs a command buffer on `*lvp*` at once (its clock the guest's), `gpu-take-irq` hands the interrupts it raised to the libraries |
| `hle/videoout.lisp` | libSceVideoOut (HLE area): the main port, buffers, flips, flip and vblank events, statuses |
| `hle/gnm.lisp` | libSceGnmDriver (HLE area): submissions (with a flip, and what the prepare-flip NOP asks), the helpers writing PM4 (shaders, draws, dispatches, flip waits, markers, the default state as CLEAR_STATE), the end-of-pipe event |

The event queues the display and the GPU signal are libkernel's
(`src/sys/orbis/hle/equeue.lisp`); without threads a wait on an empty
queue times out at once (`equeue-block`, the seam for the scheduler).

The display and the GPU files do not depend on the HLE: in lle mode
(`-DXSPE_MODE=lle`) they are built, the HLE areas are not.

## The address space

The core's guest memory is a flat 4 GiB (src/core/mem.lisp); the PS4's
user space is larger, but everything the loader and the kernel HLE hand
out lies below 2^32 (`params.lisp` has the layout), so the guest's
64-bit pointers have zero upper halves.

## The game

Tests and runs read a game in place, from its directory (an extracted
package: `eboot.bin`, `sce_module/`, `sce_sys/`, the game's data). No
game content is in the tree (docs/design.md, "Game content").

## The command line

`kit [options] IMAGE`. The options and settings of every machine, what the
command line refuses and what a run says first are in
[docs/run.md](../../../docs/run.md#options-of-every-machine). This page has
the machine's own.

<!-- modes -->
Modes: `hle`, `lle` (the first is the default; `-DXSPE_MODE`).

The machine declares no option of its own.
