# SPDX-License-Identifier: GPL-3.0-or-later
# Linux (README.md): what the Unix systems share, then Linux's tables (gen/, tools/osgen), conventions and layouts.
include(${CMAKE_CURRENT_LIST_DIR}/../unix/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/x64.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/x86.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/a32.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/a64.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/rv64.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/ppc64.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/o32.lisp
    ${CMAKE_CURRENT_LIST_DIR}/linux.lisp
    ${CMAKE_CURRENT_LIST_DIR}/struct.lisp)
