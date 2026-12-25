# SPDX-License-Identifier: GPL-3.0-or-later
# ARM PrimeCell PL011 UART tests (src/dev/io/pl011).
set(xspe_pl011_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/io/pl011/files.cmake)
set(xspe_pl011_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_pl011_saved})
xspe_eval_test(dev_pl011 ${XSPE_CORE} ${XSPE_LIB} ${xspe_pl011_files} ${CMAKE_CURRENT_LIST_DIR}/pl011.lisp)
