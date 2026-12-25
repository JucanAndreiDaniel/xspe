# SPDX-License-Identifier: GPL-3.0-or-later
# Intel UHCI USB 1.1 host controller tests (src/dev/usb/uhci).
set(xspe_uhci_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/usb/core/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/usb/uhci/files.cmake)
set(xspe_uhci_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_uhci_saved})
xspe_eval_test(dev_uhci ${XSPE_CORE} ${XSPE_LIB} ${xspe_uhci_files} ${CMAKE_CURRENT_LIST_DIR}/uhci.lisp)
