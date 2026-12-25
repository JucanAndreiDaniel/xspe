# SPDX-License-Identifier: GPL-3.0-or-later
# Intel 82540EM E1000 Ethernet controller tests (src/dev/net/e1000).
set(xspe_e1000_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/net/e1000/files.cmake)
set(xspe_e1000_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_e1000_saved})
xspe_eval_test(dev_e1000 ${XSPE_CORE} ${XSPE_LIB} ${xspe_e1000_files} ${CMAKE_CURRENT_LIST_DIR}/e1000.lisp)
