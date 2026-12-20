# SPDX-License-Identifier: GPL-3.0-or-later
# Shared OS-independent NVIDIA RM interfaces and Linux /dev/nvidia* backend (src/hostisa/nvrm):
#   XSPE_HOSTISA_NVRM_CORE: OS-independent RM classes, control commands, GPFIFO/PB, QMD v3.00
#   XSPE_HOSTISA_NVRM:      core plus Linux /dev/nvidia* ioctl structs, defhosts and ref kernel
set(XSPE_HOSTISA_NVRM_CORE
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/qmd3.lisp
    ${CMAKE_CURRENT_LIST_DIR}/kernels.lisp)
set(XSPE_HOSTISA_NVRM
    ${XSPE_HOSTISA_NVRM_CORE}
    ${CMAKE_CURRENT_LIST_DIR}/linux.lisp)
