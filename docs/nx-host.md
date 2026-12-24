<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# The Switch as a host

A build with `-DXSPE_PLATFORM=horizon` makes a kit that runs on the Switch's Horizon as homebrew: `<kit>.nro`. The
build uses clang, `ld.lld` and `llvm-objcopy` only. It needs no SDK.

Nothing here ran on a console. The tests run the NRO in a PC kit of the `nx` machine ([tests.md](tests.md)).

## Build

```sh
cmake -S . -B build-hz -G Ninja -DCMAKE_C_COMPILER=clang -DXSPE_PLATFORM=horizon -DXSPE_MACHINE=subleq \
    -DXSPE_GPU=sw -DXSPE_MACHINE_INTERP=ON
cmake --build build-hz --target kit
```

`XSPE_HOST` is `a64`. Guest memory is a window (`XSPE_HOST_MEM_WINDOW`, default 256 MiB or the machine's
`XSPE_MACHINE_MEM_WINDOW`). The window is taken from the heap.

## The calls come from the descriptions

The resolute (`tools/ctil/resolute/horizon`) holds no SVC number, no register and no place in an IPC message. It asks
for each one at the start of a line:

| Line | Made from |
| --- | --- |
| `HZ_SVC(SetHeapSize);` | `defsvc-decl` (`src/os/horizon/gen/svc.lisp`) |
| `HZ_IPC(fs_open_file, "nn::fssrv::sf::IFileSystem", "OpenFile");` | `defipc-command` (`src/os/horizon/service/`); only the head is read |
| `HZ_CONST(rc-fs-path-not-found);` | the `defconstant` of that name |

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

## What a run does

- The program's folder is the NRO's, from the loader's argv (else `/switch`).
- Options: `<name>.txt` in that folder, then the loader's argv.
- Output: `<name>.log` there (the run before as `<name>.old.log`), and `svcOutputDebugString`.
- The guest's files are below `fs/` there, or `--fs-root`.
- The program returns to the loader when the loader gave a return address. Else it calls `svcExitProcess`.

## What is left

| Part | State |
| --- | --- |
| Recompiler | not built: no executable memory yet. Configure refuses without `XSPE_MACHINE_INTERP=ON`. The code memory SVCs need a process handle and a permission from the loader |
| Host threads | not built: the guest's threads take turns on one |
| Display, pads, sound | not built: `XSPE_WINDOW_HOST`, `XSPE_INPUT_HOST` and `XSPE_AUDIO_HOST` are `none` |
| Raw GPU | none |
| Date | not read: no time service is described. A run says so |
| Applet mode | the memory there is small *(unverified)* |

## Not verified on a console

- The NRO's header, the self-relocation and the way back to the loader.
- `tpidr_el0` as the thread pointer.
- CMIF requests with no domain to `sm:` and `fsp-srv`.
