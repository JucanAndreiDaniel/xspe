# SPDX-License-Identifier: GPL-3.0-or-later
# The PS2 kernels' calls (README.md): the declarations alone, which a kit that makes them loads too. The HLE that
# answers them is ee/ and iop/, which the machine lists in its load order (src/sys/ps2/files.cmake).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/../svcdef.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/svc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/iopsvc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rpcsvc.lisp)
