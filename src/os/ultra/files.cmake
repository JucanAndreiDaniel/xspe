# SPDX-License-Identifier: GPL-3.0-or-later
# The Nintendo 64's libultra OS and SDK HLE layer (src/os/ultra/README.md),
# in load order: package, core hook/ABI machinery, ABI structs, subsystems,
# and final matcher/dispatcher tables.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ultra.lisp
    ${CMAKE_CURRENT_LIST_DIR}/structs.lisp
    ${CMAKE_CURRENT_LIST_DIR}/thread.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mesg.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/io.lisp
    ${CMAKE_CURRENT_LIST_DIR}/libc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dispatch.lisp)
