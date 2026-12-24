<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# The Switch as a host

## Index

* [Build](#build)
* [The calls come from the descriptions](#the-calls-come-from-the-descriptions)
* [The shared layer of a console](#the-shared-layer-of-a-console)
* [The recompiler's code](#the-recompilers-code)
* [Host threads](#host-threads)
* [What a run does](#what-a-run-does)
* [What is left](#what-is-left)
* [Tests](#tests)
* [Not verified on a console](#not-verified-on-a-console)

A build with `-DXSPE_PLATFORM=horizon` makes a kit that runs on the Switch's Horizon as homebrew: `<kit>.nro`. The
build uses clang, `ld.lld` and `llvm-objcopy` only. It needs no SDK.

Nothing here ran on a console. The tests run the NRO in a PC kit of the `nx` machine ([tests.md](tests.md)).

## Build

```sh
cmake -S . -B build-hz -G Ninja -DCMAKE_C_COMPILER=clang -DXSPE_PLATFORM=horizon -DXSPE_MACHINE=subleq \
    -DXSPE_GPU=sw
cmake --build build-hz --target kit
```

`XSPE_HOST` is `a64`. Guest memory is a window (`XSPE_HOST_MEM_WINDOW`, default 256 MiB or the machine's
`XSPE_MACHINE_MEM_WINDOW`). The window is taken from the heap, so a kit whose window is past 256 MiB (`subleq` has
512 MiB) is for the loader started over an application: applet mode has about 400 MiB in
all (unverified).

## The calls come from the descriptions

The resolute (`tools/ctil/resolute/horizon`) holds no SVC number, no register and no bit position in an IPC message.
The order of a message's words alone is its own (`hzipc.h`, `hzsend.h`). It asks for the rest at the start of a line:

| Line | Made from |
| --- | --- |
| `HZ_SVC(SetHeapSize);` | `defsvc-decl` (`src/os/horizon/gen/svc.lisp`) |
| `HZ_IPC(fs_open_file, "nn::fssrv::sf::IFileSystem", "OpenFile");` | `defipc-command` (`src/os/horizon/service/`); only the head is read |
| `HZ_CONST(rc-fs-path-not-found);` | the `defconstant` of that name in a file of `xspe_hzgen_decls` |

`tools/horizon/hzgen.lisp` writes `<build>/gen/hzsys.h`. The fields of a message are `src/os/horizon/ipc/wire.lisp`,
which the kernel that answers a guest reads too. The generator refuses what it cannot pass: an object as an input, a
buffer of a list other than X, A or B, an SVC value in two registers.

`tools/ostrap/trapc.lisp` writes a trap function and names no system. A generator for LV2 (`sc`) or Orbis
(`syscall`) can use it.

## The shared layer of a console

`tools/ctil/resolute/console` holds what LV2 and Horizon do alike, over a few file primitives of each system:
`conhost.h` (the console and the log, the options' file, memory calls, the guest's files and host files),
`connone.h` (what a console's host has none of), `conscrn.h` (the screen over the window) and `mathcon.h`. A third
console adds its primitives and includes these.

## The recompiler's code

Horizon lets no memory be writable and executable at once. It shows one memory at two places: `horizon/codehz.c` makes
a CodeMemory object of a part of the heap (`svcCreateCodeMemory`), then maps it once to be written and once to run
(`svcControlCodeMemory`). A block is written through the first and flushed for the second, and no mapping changes while
the program runs. The region is `XSPE_HORIZON_CODE_MIB` (12 MiB). The blocks, stubs, links and counters are
`console/concode.h`, which LV2 uses too.

The loader must say that the program may call these (the config's hint of SVCs). Else the run ends and names
`--interp`. A program that returns removes the two views first; when Horizon refuses one, the process ends and not the
program alone, for the loader's heap is still lent. Horizon gives no auxiliary vector, so the host's crypto
instructions are not used.

The `nx` kit maps the two views as the same pages (the `codemem-alias` switch, [design.md](design.md)), though its
recompiler does not hear of code changed in place yet (#4571). Without `codemem-alias`, a view is a copy and this
kit's code would not run there.

## Host threads

`-DXSPE_THREADS_HOST=ON` builds `horizon/threadhz.c`: the machine lock, its waits and the threads of
`src/core/sched` over `svcCreateThread`, `svcArbitrateLock` and `svcWaitProcessWideKeyAtomic`. A run holds 32 threads
at once, each with 1 MiB of the heap for its stack and its thread-local block, with no guard page. The threads take
the process's cores in turn. The loader must give the main thread's handle.

**One host thread runs recompiled code.** The links between blocks and the pending exit are one set, and a reset of the
region waits for no thread. A second thread that runs a block ends the run with a message. A guest whose CPU threads
are host threads needs `--interp` or `--deterministic` here.

## What a run does

- The program's folder is the NRO's, from the loader's argv (else `/switch`).
- Options: `<name>.txt` in that folder, then the loader's argv. One of 4096 bytes or more is refused.
- An entry of the loader's config that is marked mandatory and has a key that the program does not know ends the run
  with the result of the homebrew ABI, and the key is said.
- Output: `<name>.log` there (the run before as `<name>.old.log`), and `svcOutputDebugString`.
- The guest's files are below `fs/` there, or `--fs-root`.
- The program returns to the loader when the loader gave a return address. Else it calls `svcExitProcess`. The
  loader's process goes on, so each way back closes the files and the services first, a trap's too.
- An exception of the processor (a wrong instruction, a wrong address) comes in at the NRO's first word. The log says
  its kind, its address and where the program lies. Then the system ends the process and reports the registers.
- The kit opens no applet service: it does not answer the system's request to close, and no pad can stop it. Start the
  menu over an application, not from the album, for the memory. Close a program that does not end from the system.

## What is left

| Part | State |
| --- | --- |
| Recompiler | built for the guests that have an `a64` pair (`cmake/recpairs.cmake`); one host thread runs blocks. No speed was measured |
| Host threads | asked for with `XSPE_THREADS_HOST=ON`; off by default. The `n64` kit ran with them on our test ROM; no other machine's did |
| Display | frames of the program's memory reach the display through `vi:u`, `nvdrv`'s nvmap and the buffer queue (`horizon/disphz.c`, in the test program alone; the nx kit shows its three frames byte for byte). Not on a console: the buffers are pitch linear, the graphic buffer has the fields of `service/layout.lisp`'s declarations alone, and no `am` applet layer is made. No kit presents through it |
| Pads | `XSPE_INPUT_HOST=horizon_pad`, the default (`horizon/padhz.c`): hid's shared memory, player K in slot K and the handheld controls in slot 0. No applet resource id is sent, the triggers have no travel, and there is no touch or keyboard |
| Sound | `XSPE_AUDIO_HOST=horizon_audout`, the default (`horizon/audhz.c`): an audout output, s16 stereo at 48 kHz, four buffers of 1024 frames. A machine that gives blocks of floats is refused by name. `--audio-out` writes no file. `XSPE_WINDOW_HOST` is `none` |
| Raw GPU | none |
| Date | not read: no time service is described. A run says so |
| Applet mode | the memory there is small *(unverified)* |

## Tests

`horizon_host_nro` builds the resolute with a main of its own (`tests/os/horizon/hzhost/fstest.c`) to an NRO.
`kit_nx_horizon_host` runs it in a kit of the `nx` machine. `kit_nx_horizon_host_strict` runs it as a console does,
where our emulator is kinder:

- The bss holds what the program before left there. The homebrew loader does not zero it.
- Each SVC clears `v0` to `v7` and `v16` to `v31`, as well as `x8` to `x17`. The console's kernel always clears the
  second group. It clears the first when it switched the thread during the SVC, and that can be any SVC. Our kernel
  switches the thread in some SVCs only (`src/os/horizon/kernel/thread.lisp`, `svc-switched-p`). It counts each
  request to a service as a switch, also one that it refuses. The console does not switch for a refused one.

`kit_nx_horizon_host_trap` and `kit_nx_horizon_host_exception` stop the program with files open, one of them to
write. The `nx` machine gives an NRO a return address as a loader does, and says how many handles stay open there.

`kit_nx_horizon_host_owner` starts a second thread that runs a recompiled block, and expects the refusal.

The build that runs them needs Clang, `ld.lld` and `llvm-objcopy`. A build with GNU cc does not register them, and
`ctest` does not say so. There, `cmake -P tests/os/horizon/hzhost/build.cmake` makes the NROs (its first lines name the
`-D` values), and any `nx` kit runs them.

## Not verified on a console

- The NRO's header, the self-relocation and the way back to the loader.
- `tpidr_el0` as the thread pointer.
- CMIF requests with no domain to `sm:` and `fsp-srv`.
- The code memory calls, the loader's hint of SVCs and the cache maintenance. The `nx` kit keeps no instruction cache,
  so a wrong flush cannot show there.
- Threads: the choice of cores and priority, the stacks, and `tpidr_el0` kept for each thread.
