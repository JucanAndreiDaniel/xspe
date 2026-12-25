# SPDX-License-Identifier: GPL-3.0-or-later
# Intel 440FX PMC (82441FX) and PIIX3 PCI-to-ISA Bridge (82371SB).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/i440fx.lisp)
