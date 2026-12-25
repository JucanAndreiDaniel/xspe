<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/os/ultra`: the Nintendo 64's `libultra` OS and SDK HLE layer

Package `:os.ultra` (nicknamed `:sys.n64.libultra`, uses `:cl :core :isa.mips`).

## Scope and architecture

Unlike consoles with a separate kernel ROM or dynamic loader, the Nintendo 64 has no resident OS image in hardware:
every commercial cartridge statically links Nintendo's `libultra` (and SGI IDO's C and 64-bit runtime libraries) into
its own ROM and strips all symbols. `libultra` acts as the N64's operating system across commercial games: cooperative
and preemptive thread scheduling (`OSThread`), message queues (`OSMesgQueue`), hardware event routing (`OS_EVENT_*`),
timers (`OSTimer`), virtual memory and cache management, RCP device managers (PI/EPi, VI, AI, SI/Controller/EEPROM/PFS,
SP/DP), C library routines, and the `gu*` graphics matrix and vector utilities.

This layer describes `libultra` from clean-room specifications (`[ULTRALIB]`, `[ZELDARET-OOT]`, `[OPTN64-SIGS]`,
`[SYSVMIPS]`, `[N64BREW]`, `[VR4300UM]` in [docs/refs.md](../../../docs/refs.md)) for the VR4300 guest ISA (`mips-o32`
big-endian ABI), parametrised over board hardware hooks (`ultra-hw-*`) with no host-backend specifics
([src/os/README.md](../README.md)).

## Hooking modes

Functions are declared once with `defultra` (backed by `core:hook-declare` on `:mips-o32`):

- **Pattern-matched hooks (`:via :match`):** Functions whose hand-written MIPS assembly or IDO compiler output is
  compact and canonical across SDK versions (`bzero`, `bcopy`, `osGetCount`, `__osGetSR`, `__osSetSR`, `__osGetCause`,
  `__osGetCompare`, `__osSetCompare`, `__osGetFpcCsr`, `__osSetFpcCsr`, `__osDisableInt`, `__osRestoreInt`,
  `osVirtualToPhysical`, `osPhysicalToVirtual`, `osWritebackDCacheAll`, `osUnmapTLB`, `osSetTLBASID`, `osAiGetStatus`,
  `osAiGetLength`, `osDpGetStatus`, `osPiGetStatus`, `sqrtf`, `fabsf`, `__ll_*` / `__ull_*`) carry verified MIPS-O32
  word patterns compiled into one decision-tree scanner (`src/core/sigmatch.lisp`). When the CPU reaches the cartridge
  entry point, `ultra-step` scans the initial loaded code region, marks matched sites, and re-verifies each site before
  use so runtime overlays invalidate stale hooks automatically.
- **Symbol / OS service entrypoints (`:via :none`):** Higher-level OS managers and utility routines whose compiled IDO
  or GCC instruction schedules vary across SDK revisions (`2.0D`..`2.0L`) share the exact same `defultra` definitions
  and dispatcher (`ultra-body`, `ultra-call-id`, `ultra-call-hash`, `ultra-bind-symbol`) so symbol-resolved runs
  (ELF/homebrew/symbol-map sessions) and tests can bind or invoke every routine without duplicating semantics.

## Files

| File | Contents |
| --- | --- |
| `package.lisp` | `:os.ultra` package (nickname `:sys.n64.libultra`) and exports |
| `ultra.lisp` | `defultra` macro, full O32 ABI arg/return helpers, memory/VA helpers, `def-ultra-struct`, `ultra-hw-*` hooks |
| `structs.lisp` | Exact big-endian `libultra` ABI struct layouts and OS constants |
| `thread.lisp` | `OSThread` scheduler, queues, CPU COP0/FCR31 and interrupt mask primitives |
| `mesg.lisp` | `OSMesgQueue`, 15 `OS_EVENT_*` handlers, 64-bit `OSTime`, `OSTimer` |
| `mem.lisp` | Virtual/physical address translation, cache ops, TLB management, `OSRegion` allocator |
| `io.lisp` | PI/EPi DMA & I/O, VI, AI, SI/Controller/EEPROM/Controller Pak PFS/Rumble, SP/DP task control |
| `libc.lisp` | `bzero`/`bcopy`/`bcmp`/`memcpy`/`memset`/`memmove`, strings, `sprintf`, pure-IEEE `sinf`/`cosf`/`sqrtf`/`fabsf`, `__ll_*` |
| `gu.lisp` | Pure-IEEE `gu*` 4x4 float and s15.16 fixed-point matrix and vector routines |
| `dispatch.lisp` | Decision-tree matcher, symbol binding table, recompiler inline-plan and run-loop entrypoints |

## Composition with `src/sys/n64`

[src/sys/n64](../../sys/n64/README.md) loads `src/os/ultra/files.cmake` in HLE builds (`XSPE_MODE=hle`) via
`xspe_os_dir` in `src/sys/n64/files.cmake`, followed by `src/sys/n64/ultrahw.lisp` which wires the `ultra-hw-*` board
hooks to the N64's RCP devices, pads, saves, and memory size. In LLE builds (`XSPE_MODE=lle`), the machine keeps its
minimal `libultra.lisp` stub instead.
