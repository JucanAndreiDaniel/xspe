# SPDX-License-Identifier: GPL-3.0-or-later
# The Xbox's GPU, the NVIDIA NV2A (README.md): MMIO, the PFIFO pusher, the Kelvin methods,
# the vertex program. dispatch.lisp comes after every file that defines methods.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mmio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/format.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defkel.lisp
    ${CMAKE_CURRENT_LIST_DIR}/kelvin.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dispatch.lisp
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/pfifo.lisp
    ${CMAKE_CURRENT_LIST_DIR}/combine.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ffvp.lisp)
