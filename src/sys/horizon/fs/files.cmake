# SPDX-License-Identifier: GPL-3.0-or-later
# The storage of Horizon's file system service (README.md), in load order.
# service/files.cmake includes this file before fsp.lisp, which serves it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/host.lisp
    ${CMAKE_CURRENT_LIST_DIR}/path.lisp
    ${CMAKE_CURRENT_LIST_DIR}/romfs.lisp
    ${CMAKE_CURRENT_LIST_DIR}/files.lisp)
