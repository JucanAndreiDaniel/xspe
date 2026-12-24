# SPDX-License-Identifier: GPL-3.0-or-later
# What the Game Boy Advance and the DS share (src/sys/gbads/README.md), in load
# order. The machine's parameters (XSPE_GBADS_PARAMS, its machine.cmake) come
# right after the package; runmain.lisp is loaded with the machine's entry
# (its XSPE_MACHINE_MAIN, after its main.lisp).
if(NOT XSPE_GBADS_PARAMS)
    message(FATAL_ERROR "src/sys/gbads: the machine sets no XSPE_GBADS_PARAMS")
endif()
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_GBADS_PARAMS}
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/savemem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/board.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cpu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/timers.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bios.lisp)
