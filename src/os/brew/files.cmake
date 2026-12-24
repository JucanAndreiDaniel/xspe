# SPDX-License-Identifier: GPL-3.0-or-later
# BREW (README.md), in load order: the package, every method declared once and the methods that are implemented.
# The board gives its hooks after them (src/sys/zeebo/brewhw.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/../svcdef.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/svc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hle.lisp)
