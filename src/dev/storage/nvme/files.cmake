# SPDX-License-Identifier: GPL-3.0-or-later
# An NVM Express controller (nvme.lisp: its registers, queues and resets;
# pci.lisp: its PCI Express configuration space, its interrupts src/dev/bus/pci's;
# admin.lisp: the Admin command set; nvm.lisp: its namespace and the NVM
# command set), on the baseline device (src/dev/dev), its namespace a
# medium of src/dev/storage/blk (a machine lists dev/bus/pci and dev/storage/blk before it). No machine maps
# one yet: its tests (tests/dev/storage/nvme) load it themselves.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_COMMANDS}
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/nvme.lisp
    ${CMAKE_CURRENT_LIST_DIR}/pci.lisp
    ${CMAKE_CURRENT_LIST_DIR}/admin.lisp
    ${CMAKE_CURRENT_LIST_DIR}/nvm.lisp)
