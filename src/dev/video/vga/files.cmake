# SPDX-License-Identifier: GPL-3.0-or-later
# A standard VGA with the Bochs VBE, as QEMU's PCI 1234:1111. The machine lists dev/dev and dev/bus/pci before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/vga.lisp
    ${CMAKE_CURRENT_LIST_DIR}/pci.lisp
    ${CMAKE_CURRENT_LIST_DIR}/draw.lisp)
