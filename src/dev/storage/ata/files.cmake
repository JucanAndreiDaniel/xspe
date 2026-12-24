# SPDX-License-Identifier: GPL-3.0-or-later
# An ATA channel (ata.lisp): its task file, an ATA disk over an image file, an
# ATAPI DVD-ROM drive over an ISO (atapi.lisp), and the PCI IDE bus master
# DMA (bmdma.lisp), on the baseline device (src/dev/dev), its media those of
# src/dev/storage/blk (a machine lists dev/storage/blk before it). No machine maps one
# yet: the Xbox's IDE and the PS2's DEV9 disk are the ones that would.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_COMMANDS}
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ata.lisp
    ${CMAKE_CURRENT_LIST_DIR}/atapi.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bmdma.lisp)
