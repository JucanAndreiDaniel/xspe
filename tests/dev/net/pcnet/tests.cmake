# SPDX-License-Identifier: GPL-3.0-or-later
# AMD Am79C970A PCnet-PCI II Ethernet controller tests (src/dev/net/pcnet).
set(xspe_pcnet_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/net/pcnet/files.cmake)
set(xspe_pcnet_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_pcnet_saved})
xspe_eval_test(dev_pcnet ${XSPE_CORE} ${XSPE_LIB} ${xspe_pcnet_files} ${CMAKE_CURRENT_LIST_DIR}/pcnet.lisp)
