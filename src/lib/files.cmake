# SPDX-License-Identifier: GPL-3.0-or-later
# File formats and codecs any machine may use, in load order.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/util.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gstruct.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hosts.lisp
    ${CMAKE_CURRENT_LIST_DIR}/media.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sha1.lisp
    ${CMAKE_CURRENT_LIST_DIR}/aes.lisp
    ${CMAKE_CURRENT_LIST_DIR}/inflate.lisp
    ${CMAKE_CURRENT_LIST_DIR}/elf.lisp
    ${CMAKE_CURRENT_LIST_DIR}/iso.lisp)
