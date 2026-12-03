---
name: xspe-port-scarletnx
description: "Port the HLE of the Switch from ScarletNX into xspe. It covers the tables from a ScarletNX tree, the behavior that new Lisp takes from its C, the citations and the licenses. Use it when you work on src/sys/horizon, src/sys/nx or tools/svcgen. Use it also when you read ScarletNX code for xspe."
---

# Port from ScarletNX

ScarletNX (`[SCARLETNX]` in `docs/refs.md`) is a static recompiler for the Switch, in C. It has an HLE of Horizon. xspe
ports that HLE as a description in Lisp (`src/sys/horizon`, `src/sys/nx`). A port takes the behavior and the tables.
It does not copy C into `src/`.

## The plan

`src/sys/nx/README.md`, "Plan", gives the order:

1. The kernel: handles, threads on the thread machinery, sync, memory SVCs, TLS. It uses the SVC table that the
   build generates from `hos.svc`.
2. IPC and the first services, then the file system.
3. hid, time, am, acc. Then the hooks of `nn`.
4. nvdrv and GPFIFO, the Maxwell ISA, SM53 to SPIR-V, then vi, present and NVN.

Read the README before you start a step. Do not skip a step without an answer from the maintainer.

## Tables from the ScarletNX tree

A table that ScarletNX keeps in a declaration file comes from that file at build time. Nothing pins the commit, and
the output stays out of git (`docs/design.md`, "Tables of another project"). The IPC interfaces are different. Git
keeps their table, and the test `horizon_ipc_regen` (`XSPE_REGEN`) compares it with a new run of the generator.
To add a service, add its `.swipc` file to `XSPE_SWIPCGEN_ARGS` (`cmake/horizon.cmake`), run the target
`horizon_ipc_gen`. Write the bodies with `defservice` in a file of `src/sys/horizon/service`
(`service/README.md`).

| Table | Input in ScarletNX | Generator | Output |
| --- | --- | --- | --- |
| the SVCs | `src/nx/hle/svc/hos.svc` | `tools/svcgen` (`cmake/horizon.cmake`) | `<build>/gen/svc.lisp`, read by `src/sys/horizon/svcdef.lisp` |
| A64, SM53, SM86 encodings | the Sail and decode files | `tools/sailscaf` (the `xspe-sail` skill) | `src/isa/<isa>/gen/`, committed |
| IPC interfaces | `src/nx/hle/services/*.swipc` | `tools/swipcgen` (target `horizon_ipc_gen`) | `src/sys/horizon/ipc/gen/ifaces.lisp`, committed |
| hooks | `*.hook` | not yet | the next steps of the plan |

```sh
cmake -S . -B build-nx -G Ninja -DXSPE_MACHINE=nx -DXSPE_SCARLETNX_DIR=<a ScarletNX checkout>
cmake --build build-nx && ctest --test-dir build-nx -R 'horizon_|kit_nx_|a64' --output-on-failure
```

- `XSPE_MACHINE=nx` stops at configure without `XSPE_SCARLETNX_DIR`. Other machines leave the table and its tests
  out.
- A new generated table follows `cmake/horizon.cmake`: a generator in `tools/<x>gen/` (C99), an `add_custom_command`
  into `<build>/gen/`, and a test that loads the output.
- A generator that ports ScarletNX code keeps its copyright lines and says where it came from. `tools/svcgen/svcgen.c`
  is the example. It carries the ported parts of Eden's `tools/svc_generator.py`, with their licenses.
- The SVC handlers read the registers of each argument from the table. No handler names a register by hand.

## Behavior from the C

1. Read the ScarletNX handler, its `.swipc` or `.svc` declaration, and the comments that name the SDK function. They
   tell what the game expects.
2. Read the facts that ScarletNX gives. Examples are the result codes, the layouts, the order of the replies and
   the lessons in its CLAUDE.md.
3. Write the behavior in the static subset, in the vocabulary of xspe. A thread blocks through the thread machinery,
   not through a host lock. Guest memory is the wide space of core (`src/sys/horizon/loader/lz4.lisp`: `wr8` ...
   `ww64`).
4. Do not port what belongs to ScarletNX alone: its LLVM backend, its host threads, its settings and its file
   layout. Ask the maintainer when a part is not clearly HLE.
5. Cite `[SCARLETNX]` with the file in a comment. When the port depends on a newer commit than the commit of the
   entry, add that commit to the entry.

## Licenses

- ScarletNX is GPL-3.0-or-later. You can port its own code. Keep the line "Copyright 2026 the ScarletNX
  contributors".
- Code in ScarletNX from Ryujinx (MIT) or the yuzu family and Eden (GPL-2.0-or-later) can come too. Keep its
  copyright lines, and name the origin. `docs/CREDITS.md` of ScarletNX lists them.
- Atmosphère is GPL-2.0-only. ScarletNX reads it, and so can you. Never port its code, also not through ScarletNX.
  When a ScarletNX comment says that a part follows Atmosphère, write that part again from the facts.
- Switchbrew (`[SWITCHBREW]`) is a facts reference. Check its facts against the loader and `hos.svc` of ScarletNX.

## Tests

- `horizon_load`: an NRO and an ExeFS that `tests/sys/horizon/mkfix.cmake` builds from assembly. It needs `llvm-mc`
  and `ld.lld`. Without them, CMake does not add the test.
- `horizon_svc`: the SVC table, in a build with `XSPE_SCARLETNX_DIR`. `kit_nx_hello_nro`, `kit_nx_exefs`: the binary of an `nx` build runs the fixtures to
  their SVC.
- A test program is ours, from assembly in `tests/sys/horizon/`. Never use an NSO, an NRO or a RomFS from a game.
