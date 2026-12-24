# SPDX-License-Identifier: GPL-3.0-or-later
# The XPS H266 (README.md), in load order: the sizes and clocks, the memory (the SIMM rows, PAM, SMRAM, the
# flash), the 82441FX, the PIIX3's functions, the legacy devices on its ISA side, the IDE channels, the VGA card,
# the board's decode, then the CPU's run loop. The picture (show.lisp) and the entry (main.lisp) are
# XSPE_MACHINE_MAIN.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/params.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/pmc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/piix3.lisp
    ${CMAKE_CURRENT_LIST_DIR}/legacy.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ide.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vgacard.lisp
    ${CMAKE_CURRENT_LIST_DIR}/board.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cpu.lisp)
