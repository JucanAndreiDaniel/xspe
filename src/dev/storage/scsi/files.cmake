# SPDX-License-Identifier: GPL-3.0-or-later
# Generic SCSI target core + LSI/Symbios 53C895A & NCR 53C9x ESP HBAs.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/target.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hba.lisp)
