# SPDX-License-Identifier: GPL-3.0-or-later
# Realtek RTL8139 Ethernet controller tests (src/dev/net/rtl8139).
set(xspe_rtl8139_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/net/rtl8139/files.cmake)
set(xspe_rtl8139_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_rtl8139_saved})
xspe_eval_test(dev_rtl8139 ${XSPE_CORE} ${XSPE_LIB} ${xspe_rtl8139_files} ${CMAKE_CURRENT_LIST_DIR}/rtl8139.lisp)
