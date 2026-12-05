# SPDX-License-Identifier: GPL-3.0-or-later
# The PlayStation 3: the Cell's PPU (PowerPC, Cell model) and SPUs, the
# RSX; LV2 and the sce libraries as HLE, the loader. src/files.cmake loads
# the guest ISAs, then src/sys/ps3/files.cmake (the machine's glue to the
# presenter), then these areas in order.
set(XSPE_GUESTS ppc spu rsx)
# the PPU is the PowerPC model cell (src/isa/ppc/model/cell.lisp)
set(XSPE_PPC_MODEL cell CACHE STRING "PowerPC CPU model: src/isa/ppc/model/<model>.lisp")
set(XSPE_MACHINE_AREAS sys/ps3/lv2 sys/ps3/loader)
# high-level emulated only: LV2 and the sce libraries are HLE (cmake/switch.cmake);
# the loader boots through them, so there is no lle PS3 yet
set(XSPE_MACHINE_MODES hle)
# the main CPU's model, which a window's title names after the machine (cmake/switch.cmake): the PPU's model
set(XSPE_MACHINE_CPU ${XSPE_PPC_MODEL})
set(XSPE_MACHINE_HLE_AREAS sys/ps3/lv2)
# the PPU and the SPUs on host threads, unless a run is --deterministic (src/sched)
set(XSPE_THREADS_HOST ON)
# the entry of the emulator binary (main.lisp: boot, the run loop, the summary)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
