# SPDX-License-Identifier: GPL-3.0-or-later
# The picture of the Intel 8244/8245 VDC (src/isa/i8244/README.md): a pixel as instructions.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/picture.lisp)
