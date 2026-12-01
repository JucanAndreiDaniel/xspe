# SPDX-License-Identifier: GPL-3.0-or-later
# The PlayStation 3: the Cell's PPU (PowerPC, Cell model) and SPUs, the
# RSX; LV2 and the sce libraries as HLE, the loader. src/files.cmake loads
# the guest ISAs, then src/sys/ps3/files.cmake (the machine's glue to the
# presenter), then these areas in order.
set(XSPE_GUESTS ppc spu rsx)
# the PPU is the PowerPC model cell (src/isa/ppc/model/cell.lisp)
set(XSPE_PPC_MODEL cell CACHE STRING "PowerPC CPU model: src/isa/ppc/model/<model>.lisp")
set(XSPE_MACHINE_AREAS sys/ps3/lv2 sys/ps3/loader)
# the entry of the emulator binary (main.lisp: boot, the run loop, the summary)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
