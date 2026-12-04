# SPDX-License-Identifier: GPL-3.0-or-later
# The Nintendo Switch (README.md): its CPU runs A64 (src/isa/a64 as a guest,
# interpreted: no A64 -> x86-64 pair yet), its GPU's shaders are SM53
# (src/isa/sm53). Horizon's shared area (src/sys/horizon: the loader, later
# the kernel and the services) comes first, XSPE_MACHINE_BASE, with its
# parameters (src/sys/horizon/params.lisp, XSPE_HORIZON_PARAMS).
set(XSPE_GUESTS a64 sm53)
set(XSPE_MACHINE_INTERP ON)
set(XSPE_MACHINE_BASE sys/horizon)
# the kernel's threads and their synchronization, on the thread machinery
# (src/sys/horizon/kernel, with the SVC table only; the binary does not run
# it yet); the services are the next steps
set(XSPE_MACHINE_MODES hle lle)
set(XSPE_MACHINE_AREAS sys/horizon/kernel)
set(XSPE_MACHINE_HLE_AREAS sys/horizon/kernel)
# the kernel's threads on host threads, unless a run is --deterministic (src/sched)
set(XSPE_THREADS_HOST ON)
# the binary only: the entry
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
