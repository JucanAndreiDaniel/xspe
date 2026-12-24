# SPDX-License-Identifier: GPL-3.0-or-later
# The Xbox 360's kernel and XAM (README.md), in load order: the package and constants, every call declared once,
# the memory manager and the calls that are implemented. The board gives its hooks after them
# (src/sys/x360/krnlhw.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/../svcdef.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/consts.lisp
    ${CMAKE_CURRENT_LIST_DIR}/svc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hle.lisp)
