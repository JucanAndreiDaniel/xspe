<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/horizon: Horizon, the Switch's operating system

Package `SYS.HORIZON`: what the Switch's machines (`src/sys/nx`, later the
Switch 2) share, as `src/sys/orbis` is for the PS4 and the PS5. The machine
loads it first (`XSPE_MACHINE_BASE`); its parameters are `params.lisp`
(`XSPE_HORIZON_PARAMS`, this one by default). It is the first step of the
port of ScarletNX's HLE (docs/refs.md, [SCARLETNX]).

| File | What |
|---|---|
| `package.lisp` | `SYS.HORIZON` |
| `params.lisp` | the address space (39 bits, the core's wide space), the code region from 0x08000000, the threads' TLS blocks, the NPDM defaults |
| `alias.lisp` | two views of the same pages of the wide space (HOST-WMEM-ALIAS, HOST-WMEM-UNALIAS): the hle mode's map of a shared memory, with no copy (the `shm-alias` switch) |
| `loader/lz4.lisp` | the wide space's accesses (`wr8` ... `ww64`), LZ4 blocks decoded from the flat staging area into it |
| `loader/nso.lisp` | the module table; an NSO's segments placed, LZ4 or raw (the SHA-256s not checked: lib has no SHA-256 yet) |
| `loader/nro.lisp` | an NRO's image placed (an NRO's assets are not mapped) |
| `loader/npdm.lisp` | main.npdm: 64-bit, the address space, the main thread's priority, core and stack, the program id |
| `loader/mod0.lisp` | MOD0, the dynamic table, the symbol count (DT_HASH, DT_GNU_HASH, else the tables' gap) |
| `loader/relocate.lisp` | RELA, REL, RELR and the jump slots of every module: RELATIVE, ABS64, GLOB_DAT, JUMP_SLOT, symbols bound across modules in load order |
| `loader/program.lisp` | a program: an NRO, or an ExeFS (main.npdm, rtld, main, subsdk0-9, sdk) |

A loader reads each file into the flat space's staging area (lib's
`stage-alloc`, `host-file-read`) and writes the program into the wide
space, where A64 code runs.

The kernel's threads and their synchronization are a service area of their
own (`XSPE_MACHINE_SERVICE_AREAS`: in the mle and hle modes), on the thread
machinery (`kernel/`, kernel/README.md). IPC and the
first services load inside it: `ipc/` (ipc/README.md) and `service/`
with sm, set and fsp-srv (service/README.md), after `fs/`, the storage of
fsp-srv (fs/README.md).

Not done yet: the TLS relocations, the SDK's imports bound to hle's hooks,
the NSO hashes, the NRO's assets (its RomFS in the file), 32-bit programs.

Tests (`tests/sys/horizon`): `horizon_load` loads an NRO and a two-module
ExeFS that `mkfix.cmake` makes from the directory's assembly (llvm-mc,
ld.lld, `nxpack.c`: no game content), checks the module table, the
relocations and the words they wrote, and runs each program in the A64
interpreter to its `svc #0x7`.
