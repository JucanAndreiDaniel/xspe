# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's services (README.md), in load order: their DEFSERVICE bodies on the
# IPC area's interface table, after the storage of fsp-srv (../fs). hooks.lisp
# comes last. ipc/files.cmake includes this file before its
# dispatch.lisp, which makes each interface's dispatch from the bodies.
include(${CMAKE_CURRENT_LIST_DIR}/../fs/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/set.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fsp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/time.lisp
    ${CMAKE_CURRENT_LIST_DIR}/acc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/am.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hidlay.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hid.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hooks.lisp)
