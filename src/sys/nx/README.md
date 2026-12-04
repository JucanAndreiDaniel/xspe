<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/nx: the Nintendo Switch

`XSPE_MACHINE=nx`. Packages `SYS.NX` (the machine) and `SYS.NX.MAIN` (the
binary's entry), on Horizon's shared area (`SYS.HORIZON`,
src/sys/horizon/README.md), which the build loads first
(`XSPE_MACHINE_BASE`).

Guests: `a64` (the CPU, src/isa/a64, interpreted: `XSPE_MACHINE_INTERP`)
and `sm53` (the GPU's shaders, src/isa/sm53). The binary takes an NRO or an
ExeFS folder, loads and relocates it in the wide space. In a build with
the kernel (the hle switch, the default), the step that boots the kernel
resets the kernel, IPC and the services, launches the file system (the
temporary storage emptied, the RomFS of the game folder, the parent of the
ExeFS folder) and runs the main thread on the kernel. In an lle build, the
main thread runs in the A64 interpreter until its first SVC, where it
stops. A build with the kernel refuses to load a save state: the state
does not hold the kernel's yet.

## Plan

The port of ScarletNX's HLE, in the order of the port plan: the kernel
(threads on the thread machinery and their sync are in
src/sys/horizon/kernel, which the binary runs; handles of other
objects, memory SVCs, TLS) on the
SVC table that the build generates from ScarletNX's `hos.svc`; IPC and the
first services (src/sys/horizon/ipc: HIPC, CMIF, domains; src/sys/horizon/service: sm, set and
fsp-srv, run by the binary); the file system; hid, time, am, acc; the nn hooks; nvdrv
and GPFIFO; the Maxwell ISA; SM53 to SPIR-V; vi, present and NVN.
