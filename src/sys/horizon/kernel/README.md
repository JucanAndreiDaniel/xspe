<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/horizon/kernel: Horizon's kernel, high-level emulated

Package `SYS.HORIZON.KERNEL`, an HLE area of the Switch (`XSPE_MACHINE=nx`,
`XSPE_MACHINE_HLE_AREAS`): the threads of a process and their
synchronization, on the thread machinery (src/sched/README.md), which runs
them deterministically on one host thread or each on a host thread
(`XSPE_THREADS_HOST`, and a run's `--deterministic`). The area reads the SVC table made from
ScarletNX's `hos.svc` and committed (src/sys/horizon/gen/svc.lisp,
cmake/horizon.cmake). The binary (src/sys/nx/main.lisp) boots the program
on it (`boot.lisp`).

| File | What |
|---|---|
| `package.lisp` | `SYS.HORIZON.KERNEL` |
| `svc.lisp` | `defsvc`: an SVC's body, its arguments and results in the registers the table gives |
| `thread.lisp` | the results, the threads beside the machinery's table (A64 registers, entry, stack, TLS, handle), the handles and their kinds (a thread, an IPC session), the policy hooks, the thread SVCs, a request that waits in the kernel (`request-park`: its SVC runs again when the wait ends, its reply written then); an SVC of 0x8000 or above goes to the nn hooks' trap (`hook-trap`, src/sys/horizon/nn) |
| `sync.lisp` | mutexes and condition variables in guest memory, address arbitration, WaitSynchronization (on threads and events) |
| `event.lisp` | events that the services keep and signal (kind `handle-event`), ClearEvent, ResetSignal. The machine's parameters fix the table (`+event-max+`, src/sys/horizon/params.lisp): each device's events at fixed slots from the boot on, then one slot for each handle and each service object, for the events a request makes |
| `shmem.lisp` | shared memory that the services write and the program maps (kind `handle-shmem`), its bytes in a backing block (`+shm-base+`); MapSharedMemory, UnmapSharedMemory: mle copies the block to the mapping and back, hle makes the mapping a second view of the block (the `shm-alias` switch, `../alias.lisp`) |
| `dispatch.lisp` | the SVC dispatch, made from the `defsvc` forms |
| `boot.lisp` | a binary's launch on the kernel (`horizon-boot`: the kernel, IPC and the services reset, the file system's launch, the nn hooks' install, the main thread) and its run (`horizon-run`; a stop is said, and a deadlock names each thread that waits, its wait kind and the word or address it waits on: `horizon-say-waits`), loaded after every area |

The SVCs: CreateThread, StartThread, ExitThread, SleepThread (a sleep, or
the three yields), GetThreadPriority, SetThreadPriority, GetThreadCoreMask,
SetThreadCoreMask, CloseHandle (of a thread or a session), ExitProcess, ArbitrateLock,
ArbitrateUnlock, WaitProcessWideKeyAtomic, SignalProcessWideKey,
WaitForAddress, SignalToAddress, WaitSynchronization (on threads and
events), ClearEvent, ResetSignal, MapSharedMemory, UnmapSharedMemory. Their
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
mapped, the region of a shared memory's map), CreateEvent and
SignalEvent, the other objects WaitSynchronization takes,
CancelSynchronization, the thread's TLS contents beyond its address, and
the binary's use of the kernel.

Tests (tests/sys/horizon): `horizon_kernel` runs the four parts of
`kern.s` (an NRO that `mkfix.cmake` makes, no game content) in the
deterministic mode, and `lower_horizon_kernel_host` lowers the same in the
host mode; both print the results the parts wrote, with golden files.
`horizon_kobj` calls the SVCs of events and shared memory on a thread's
registers: the waits, the clears, the maps and their refusals; then the
event table's size, a device's event that an unref does not free, and a
handle table full of events with slots still free. `horizon_kobj_hle` runs
the same in an hle build, whose maps share the pages (the `shm-alias`
switch); `horizon_alias` and `lower_horizon_alias` check those shared pages
on the reference and on the unix resolute. `horizon_nvdrv` (the services'
tests) parks a request and lets it come again. With the request parked with no
deadline and a second thread on an address, it runs the threads: the run stops
at once as a deadlock, and the report names both waits.
