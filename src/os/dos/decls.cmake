# SPDX-License-Identifier: GPL-3.0-or-later
# DOS's declarations alone (files.cmake): the package, the error codes and INT 21h's table.
set(XSPE_DOS_DECLS
    ${CMAKE_CURRENT_LIST_DIR}/../svcdef.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/codes.lisp
    ${CMAKE_CURRENT_LIST_DIR}/svc.lisp)
