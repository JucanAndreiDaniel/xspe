# SPDX-License-Identifier: GPL-3.0-or-later
# An OpenHCI USB host controller (ohci.lisp): its registers, root hub, frames,
# lists and done queue, with no device on its ports, on the baseline device
# (src/dev/dev). The PS2 maps one for its IOP (its XSPE_MACHINE_BASE).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ohci.lisp)
