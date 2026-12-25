# SPDX-License-Identifier: GPL-3.0-or-later
# The picture of the HuC6261 VCE and dual HuC6270 VDCs (src/isa/huc6261/README.md): a pixel as instructions.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/picture.lisp)
