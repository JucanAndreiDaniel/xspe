# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's kernel, high-level emulated (README.md), in load order, on the
# thread machinery (src/sched, first). It needs the SVC table, which the
# build generates from ScarletNX's hos.svc (cmake/horizon.cmake): the area is
# empty without it. IPC and its services (src/sys/horizon/ipc) load inside it;
# dispatch.lisp stays last.
if(XSPE_SVC_LISP)
    include(${CMAKE_CURRENT_LIST_DIR}/../../../sched/files.cmake)
    list(APPEND XSPE_LISP
        ${CMAKE_CURRENT_LIST_DIR}/package.lisp
        ${CMAKE_CURRENT_LIST_DIR}/svc.lisp
        ${CMAKE_CURRENT_LIST_DIR}/thread.lisp
        ${CMAKE_CURRENT_LIST_DIR}/sync.lisp)
    # IPC and its services (src/sys/horizon/ipc): their SVCs come before the dispatch
    include(${CMAKE_CURRENT_LIST_DIR}/../ipc/files.cmake)
    list(APPEND XSPE_LISP
        ${CMAKE_CURRENT_LIST_DIR}/dispatch.lisp)
endif()
