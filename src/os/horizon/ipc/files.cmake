# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's IPC (README.md), in load order, inside the
# kernel's area (kernel/files.cmake includes this file before its
# dispatch.lisp, which makes the SVC dispatch from every DEFSVC). The
# interfaces are declared in ifaces.lisp, their commands in the service area;
# dispatch.lisp, made from the table and the commands' bodies, stays last.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/object.lisp
    ${CMAKE_CURRENT_LIST_DIR}/wire.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hipc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cmif.lisp
    ${CMAKE_CURRENT_LIST_DIR}/iface.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ifaces.lisp)
# the services' bodies (src/os/horizon/service), before the dispatch
include(${CMAKE_CURRENT_LIST_DIR}/../service/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/dispatch.lisp)
