# SPDX-License-Identifier: GPL-3.0-or-later
# Generic SCSI target, LSI 53C895A, and NCR 53C9x ESP HBA tests (src/dev/storage/scsi).
set(xspe_scsi_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/bus/pci/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/storage/blk/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/storage/scsi/files.cmake)
set(xspe_scsi_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_scsi_saved})
xspe_eval_test(dev_scsi ${XSPE_CORE} ${XSPE_LIB} ${xspe_scsi_files} ${CMAKE_CURRENT_LIST_DIR}/scsi.lisp)
