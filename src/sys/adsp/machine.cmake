# SPDX-License-Identifier: GPL-3.0-or-later
# A Snapdragon aDSP (README.md): the Hexagon core of the QCS6490's audio DSP, one hardware
# thread in system mode from reset, the DDR as plain memory, an ELF32 image at its physical
# addresses, ARM-compatible semihosting through trap0(#0) as QEMU's hexagon machines answer it.
# The L2VIC and the QTimer at the cDSP's addresses (dev.lisp, *unverified* for the aDSP). The
# interpreter runs it.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "Snapdragon aDSP")
set(XSPE_MACHINE_MAKER "Qualcomm")
set(XSPE_MACHINE_KIND chip)
set(XSPE_GUESTS hexagon)
# the core: V68 (QEMU's qcs6490-cdsp is a V68; the aDSP's own version is unverified), unless the
# user's -DXSPE_HEXAGON_MODELS says otherwise
if(NOT DEFINED CACHE{XSPE_HEXAGON_MODELS})
    set(XSPE_HEXAGON_MODELS v68 CACHE STRING "Hexagon CPU models: src/isa/hexagon/model/<model>.lisp, a list (cmake/models.cmake)")
endif()
set(XSPE_MACHINE_MODES lle)
# the DSP's devices in the physical address space: its accesses through the memory map (src/isa/hexagon/bus.lisp)
set(XSPE_HEXAGON_BUS ON)
# the DSP machines' package, this machine's facts, their shared main (src/sys/cdsp uses it too)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/pkg.lisp ${CMAKE_CURRENT_LIST_DIR}/params.lisp
    ${CMAKE_CURRENT_LIST_DIR}/main.lisp ${XSPE_CORE_BUSMAP} ${XSPE_CORE_DEVREG} ${CMAKE_CURRENT_LIST_DIR}/dev.lisp)
