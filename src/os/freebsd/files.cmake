# SPDX-License-Identifier: GPL-3.0-or-later
# FreeBSD (README.md): what the Unix systems share, then FreeBSD's tables (gen/, tools/osgen), conventions and layouts.
include(${CMAKE_CURRENT_LIST_DIR}/../unix/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/tables.lisp
    ${CMAKE_CURRENT_LIST_DIR}/freebsd.lisp
    ${CMAKE_CURRENT_LIST_DIR}/struct.lisp)
