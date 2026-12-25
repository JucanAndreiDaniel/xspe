# SPDX-License-Identifier: GPL-3.0-or-later
# The MOS 6569 VIC-II picture (src/isa/vic2/README.md): a pixel as instructions.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/pixel.lisp)
