<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/nx: the Nintendo Switch

`XSPE_MACHINE=nx`. Packages `SYS.NX` (the machine) and `SYS.NX.MAIN` (the
binary's entry), on Horizon's shared area (`SYS.HORIZON`,
src/sys/horizon/README.md), which the build loads first
(`XSPE_MACHINE_BASE`).

Guests: `a64` (the CPU, src/isa/a64, interpreted: `XSPE_MACHINE_INTERP`)
and `sm53` (the GPU's shaders, src/isa/sm53). The binary takes an NRO or an
ExeFS folder, loads and relocates it in the wide space, and runs the main
thread in the A64 interpreter until its first SVC, where it stops: there is
no kernel yet.

## Plan

The port of ScarletNX's HLE, in the order of the port plan: the kernel
(threads on the thread machinery and their sync are in
src/sys/horizon/kernel, not run by the binary yet; handles of other
objects, memory SVCs, TLS) on the
SVC table that the build generates from ScarletNX's `hos.svc`; IPC and the
first services (src/sys/horizon/ipc: HIPC, CMIF, domains; src/sys/horizon/service: sm and set; not
run by the binary yet); the file system; hid, time, am, acc; the nn hooks; nvdrv
and GPFIFO; the Maxwell ISA; SM53 to SPIR-V; vi, present and NVN.
