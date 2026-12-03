# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's services (README.md), in load order: their DEFSERVICE bodies on the
# IPC area's interface table. ipc/files.cmake includes this file before its
# dispatch.lisp, which makes each interface's dispatch from the bodies.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/set.lisp)
