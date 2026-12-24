# SPDX-License-Identifier: GPL-3.0-or-later
# Arm's Generic Interrupt Controller version 2 with the Security Extensions,
# sized as the GIC-400 of the Switch's T210 (gic.lisp: its distributor and
# CPU interfaces, its interrupt lines in and out). On the baseline device
# (src/dev/dev).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/gic.lisp)
