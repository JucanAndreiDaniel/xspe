# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's IPC and its first services (README.md), in load order, inside the
# kernel's area (kernel/files.cmake includes this file before its
# dispatch.lisp, which makes the SVC dispatch from every DEFSVC). The
# interface table is committed (gen/ifaces.lisp, from tools/swipcgen);
# dispatch.lisp, made from the table and the DEFSERVICE bodies, stays last.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/object.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hipc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cmif.lisp
    ${CMAKE_CURRENT_LIST_DIR}/iface.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/ifaces.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/set.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dispatch.lisp)
