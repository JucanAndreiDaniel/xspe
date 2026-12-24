# SPDX-License-Identifier: GPL-3.0-or-later
# A Snapdragon cDSP (README.md): the QCS6490's compute DSP as QEMU's qcs6490-cdsp board models it, a V68
# with six threads and HVX of 128 bytes; the aDSP's machine (src/sys/adsp) with this machine's facts
# (params.lisp). The interpreter runs it.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Snapdragon cDSP")
set(XSPE_MACHINE_MAKER "Qualcomm")
set(XSPE_MACHINE_KIND chip)
set(XSPE_GUESTS hexagon)
if(NOT DEFINED CACHE{XSPE_HEXAGON_MODELS})
    set(XSPE_HEXAGON_MODELS v68 CACHE STRING "Hexagon CPU models: src/isa/hexagon/model/<model>.lisp, a list (cmake/models.cmake)")
endif()
set(XSPE_MACHINE_MODES lle)
# the DSP's devices in the physical address space: its accesses through the memory map (src/isa/hexagon/bus.lisp)
set(XSPE_HEXAGON_BUS ON)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/../adsp/pkg.lisp ${CMAKE_CURRENT_LIST_DIR}/params.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../adsp/main.lisp ${XSPE_CORE_BUSMAP} ${XSPE_CORE_DEVREG} ${CMAKE_CURRENT_LIST_DIR}/../adsp/dev.lisp)
