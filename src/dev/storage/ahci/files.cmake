# SPDX-License-Identifier: GPL-3.0-or-later
# An AHCI SATA host bus adapter (ahci.lisp): its registers, six ports, command
# lists, received FISes, PRDTs and interrupts, its PCI function as ICH9's at
# 00:1F.2 (pci.lisp). Each port's device is an ATA disk or an ATAPI drive of
# src/dev/storage/ata over a medium of src/dev/storage/blk; its interrupts and configuration
# header are src/dev/bus/pci's: a machine lists dev/dev, dev/bus/pci, dev/storage/blk and
# dev/storage/ata before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ahci.lisp
    ${CMAKE_CURRENT_LIST_DIR}/pci.lisp)
