# SPDX-License-Identifier: GPL-3.0-or-later
# The Nintendo Switch (README.md): its CPU runs A64 (src/isa/a64 as a guest,
# interpreted: no A64 -> x86-64 pair yet), its GPU's shaders are SM53
# (src/isa/sm53), its GPU's channels read GPFIFO entries and pushbuffers
# (src/isa/maxwell). Horizon's shared area (src/sys/horizon: the loader, later
# the kernel and the services) comes first, XSPE_MACHINE_BASE, with its
# parameters (src/sys/horizon/params.lisp, XSPE_HORIZON_PARAMS).
set(XSPE_GUESTS a64 sm53 maxwell)
set(XSPE_MACHINE_INTERP ON)
set(XSPE_MACHINE_BASE sys/horizon)
# the kernel's threads and their synchronization, on the thread machinery
# (src/sys/horizon/kernel, with the SVC table only), IPC, the services and the
# file system: the binary boots the program on them (main.lisp)
set(XSPE_MACHINE_MODES hle lle mle)
set(XSPE_MACHINE_AREAS sys/horizon/kernel)
set(XSPE_MACHINE_HLE_AREAS sys/horizon/kernel)
# the kernel's threads on host threads, unless a run is --deterministic (src/sched)
set(XSPE_THREADS_HOST ON)
# the hardware (mle and lle: the devices switch): the devices of src/dev the
# T210 has, its bus and board (sys/nx/soc); mle starts a payload in IRAM
# with no boot ROM (the boot-direct switch, sys/nx/soc/boot.lisp)
set(XSPE_MACHINE_DEVICE_AREAS dev/dev dev/i2c dev/gpio dev/fb dev/sdcard dev/sdhci dev/tegra sys/nx/soc)
# mle: the BPMP, an ARM7TDMI (src/isa/a32 as a guest, the model arm7tdmi), every access of it through the
# T210's bus (the a32-bus switch, sys/nx/bpmp)
if(XSPE_MODE STREQUAL "mle")
    list(APPEND XSPE_GUESTS a32)
    set(XSPE_A32_BUS ON)
    if(NOT DEFINED CACHE{XSPE_A32_MODEL})
        set(XSPE_A32_MODEL arm7tdmi CACHE STRING "AArch32 CPU model: src/isa/a32/model/<model>.lisp")
    endif()
    list(APPEND XSPE_MACHINE_DEVICE_AREAS sys/nx/bpmp)
endif()
# the binary only: the entry
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
