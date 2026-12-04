<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/horizon/kernel: Horizon's kernel, high-level emulated

Package `SYS.HORIZON.KERNEL`, an HLE area of the Switch (`XSPE_MACHINE=nx`,
`XSPE_MACHINE_HLE_AREAS`): the threads of a process and their
synchronization, on the thread machinery (src/sched/README.md), which runs
them deterministically on one host thread or each on a host thread
(`XSPE_THREADS`). The area needs the SVC table the build generates from
ScarletNX's `hos.svc` (`XSPE_SCARLETNX_DIR`, cmake/horizon.cmake): without
it the area is empty. The binary (src/sys/nx/main.lisp) boots the program
on it (`boot.lisp`).

| File | What |
|---|---|
| `package.lisp` | `SYS.HORIZON.KERNEL` |
| `svc.lisp` | `defsvc`: an SVC's body, its arguments and results in the registers the table gives |
| `thread.lisp` | the results, the threads beside the machinery's table (A64 registers, entry, stack, TLS, handle), the handles and their kinds (a thread, an IPC session), the policy hooks, the thread SVCs |
| `sync.lisp` | mutexes and condition variables in guest memory, address arbitration, WaitSynchronization |
| `dispatch.lisp` | the SVC dispatch, made from the `defsvc` forms |
| `boot.lisp` | a binary's launch on the kernel (`horizon-boot`: the kernel, IPC and the services reset, the file system's launch, the main thread) and its run (`horizon-run`), loaded after every area |

The SVCs: CreateThread, StartThread, ExitThread, SleepThread (a sleep, or
the three yields), GetThreadPriority, SetThreadPriority, GetThreadCoreMask,
SetThreadCoreMask, CloseHandle (of a thread or a session), ExitProcess, ArbitrateLock,
ArbitrateUnlock, WaitProcessWideKeyAtomic, SignalProcessWideKey,
WaitForAddress, SignalToAddress, WaitSynchronization (on threads). Their
checks, results and their order are ScarletNX's (`svc.c`, `sync.c`, ported
from Eden), with the process's defaults before an NPDM says: cores 0-3,
priorities 4-63. IPC (src/sys/horizon/ipc, with the services of src/sys/horizon/service,
loaded inside this area before `dispatch.lisp`) adds ConnectToNamedPort and SendSyncRequest; its sessions
are handles of the kind `handle-session`, and CloseHandle frees one
(`handle-closed`, which the IPC area defines again).

The policy: in the deterministic mode the four cores take turns, each
running its ready thread of highest priority whose core mask has it, the
least recently run among equals; a woken thread of higher priority ends
the running thread's slice. In the host mode the host's scheduler runs
every ready thread, and the kernel's read-modify-writes of guest words are
host compare-and-swaps, as the guest's exclusives are (the `a64-cas`
switch).

Not done yet: priority inheritance, the memory map's checks (a word's page
mapped), events and the other objects WaitSynchronization takes,
CancelSynchronization, the thread's TLS contents beyond its address, and
the binary's use of the kernel.

Tests (tests/sys/horizon): `horizon_kernel` runs the four parts of
`kern.s` (an NRO that `mkfix.cmake` makes, no game content) in the
deterministic mode, and `lower_horizon_kernel_host` lowers the same in the
host mode; both print the results the parts wrote, with golden files.
