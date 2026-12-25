# SPDX-License-Identifier: GPL-3.0-or-later
# Intel 82077AA / NEC uPD765 floppy disk controller tests (src/dev/storage/fdc).
set(xspe_fdc_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/storage/blk/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/storage/fdc/files.cmake)
set(xspe_fdc_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_fdc_saved})
xspe_eval_test(dev_fdc ${XSPE_CORE} ${XSPE_LIB} ${xspe_fdc_files} ${CMAKE_CURRENT_LIST_DIR}/fdc.lisp)
