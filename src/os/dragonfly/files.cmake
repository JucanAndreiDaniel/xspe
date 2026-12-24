# SPDX-License-Identifier: GPL-3.0-or-later
# DragonFly BSD (README.md): what the Unix systems share, then its tables (gen/, tools/osgen), convention and layouts.
include(${CMAKE_CURRENT_LIST_DIR}/../unix/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/tables.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dfly.lisp
    ${CMAKE_CURRENT_LIST_DIR}/struct.lisp)
