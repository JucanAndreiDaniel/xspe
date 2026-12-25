# SPDX-License-Identifier: GPL-3.0-or-later
# The 304x256 4-bpp bitmap picture of the Williams 6809 arcade board (src/isa/wmsvid/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/screen.lisp)
