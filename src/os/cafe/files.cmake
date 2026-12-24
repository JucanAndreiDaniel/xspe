# SPDX-License-Identifier: GPL-3.0-or-later
# Cafe OS, the Wii U's operating system (README.md), in load order: the package, every call
# declared once, and the calls that are implemented. The board gives its hooks after them
# (src/sys/wiiu/cafehw.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/../svcdef.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/svc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hle.lisp)
