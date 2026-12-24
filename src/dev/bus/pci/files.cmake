# SPDX-License-Identifier: GPL-3.0-or-later
# A PCI function's interrupts (irq.lisp): its MSI and MSI-X capabilities, the
# MSI-X table and PBA with their masking, INTx when neither is enabled, and
# the messages they send, queued for the machine to route; and the type 0
# configuration header (cfg.lisp) of a conventional function. Every PCI device
# of src/dev takes its interrupts from here (src/dev/storage/nvme): a machine lists
# it after src/dev/dev and before them.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/irq.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cfg.lisp)
