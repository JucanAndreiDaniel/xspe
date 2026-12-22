# SPDX-License-Identifier: GPL-3.0-or-later
# Shared OS-independent NVIDIA RM interfaces and Linux /dev/nvidia* backend (src/hostisa/nvrm):
#   XSPE_HOSTISA_NVRM_CORE: OS-independent RM classes, control commands, GPFIFO/PB, QMD v2.01, v2.03 and v3.00
#   XSPE_HOSTISA_NVRM:      core plus Linux /dev/nvidia* ioctl structs, defhosts and ref kernel
set(XSPE_HOSTISA_NVRM_CORE
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/qmd.lisp
    ${CMAKE_CURRENT_LIST_DIR}/qmd3.lisp
    ${CMAKE_CURRENT_LIST_DIR}/qmd1.lisp
    ${CMAKE_CURRENT_LIST_DIR}/qmd2.lisp
    ${CMAKE_CURRENT_LIST_DIR}/kernels.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/sm61k.lisp)
set(XSPE_HOSTISA_NVRM
    ${XSPE_HOSTISA_NVRM_CORE}
    ${CMAKE_CURRENT_LIST_DIR}/linux.lisp)
# Pascal's launches on the reference GPU: the ISA's executor (after XSPE_NVSASS_SM61 and XSPE_HOSTISA_NVRM)
set(XSPE_HOSTISA_NVRM_SM61REF ${CMAKE_CURRENT_LIST_DIR}/sm61ref.lisp)
