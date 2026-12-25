# SPDX-License-Identifier: GPL-3.0-or-later
# The Switch's T210 SoC and board as a bus (soc.lisp): its memory map, the
# devices of src/dev it instantiates, the board's wiring. A device area
# (XSPE_MACHINE_DEVICE_AREAS): in the lle mode only.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_BUSMAP}
    ${XSPE_CORE_WAITTURN}
    ${CMAKE_CURRENT_LIST_DIR}/soc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ape.lisp
    ${CMAKE_CURRENT_LIST_DIR}/boot.lisp)
