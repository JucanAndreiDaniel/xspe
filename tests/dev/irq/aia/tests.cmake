# SPDX-License-Identifier: GPL-3.0-or-later
# RISC-V AIA (APLIC + IMSIC) interrupt controller tests (src/dev/irq/aia).
set(xspe_aia_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/irq/aia/files.cmake)
set(xspe_aia_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_aia_saved})
xspe_eval_test(dev_aia ${XSPE_CORE} ${XSPE_LIB} ${xspe_aia_files} ${CMAKE_CURRENT_LIST_DIR}/aia.lisp)
