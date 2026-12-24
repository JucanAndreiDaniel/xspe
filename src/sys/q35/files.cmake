# SPDX-License-Identifier: GPL-3.0-or-later
# The Q35 machine (README.md), in load order: the sizes and clocks, the physical memory, the attach interface, the
# chipset's functions, the legacy devices, the APICs and the HPET, fw_cfg and its ACPI tables, then the glue files of the devices
# (README.md, "The attach interface": the AHCIs, the std VGA, the i8042), then the board made from every
# declaration, then the CPU's run loop. The devices' models are src/dev's (machine.cmake's
# XSPE_MACHINE_DEVICE_AREAS); the picture (show.lisp, over the presenter) and the entry (main.lisp) are
# XSPE_MACHINE_MAIN.
# the shared ACPI library (src/lib/acpi) first: acpi.lisp makes the tables with it
include(${CMAKE_CURRENT_LIST_DIR}/../../lib/acpi/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/params.lisp
    ${CMAKE_CURRENT_LIST_DIR}/attach.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/chipset.lisp
    ${CMAKE_CURRENT_LIST_DIR}/legacy.lisp
    ${CMAKE_CURRENT_LIST_DIR}/apic.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fwcfg.lisp
    ${CMAKE_CURRENT_LIST_DIR}/acpi.lisp
    # devices: their glue files here, before board.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sata.lisp
    ${CMAKE_CURRENT_LIST_DIR}/stdvga.lisp
    ${CMAKE_CURRENT_LIST_DIR}/i8042.lisp
    ${CMAKE_CURRENT_LIST_DIR}/isa.lisp
    ${CMAKE_CURRENT_LIST_DIR}/board.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cpu.lisp)
