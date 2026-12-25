# SPDX-License-Identifier: GPL-3.0-or-later
# Intel PIIX4 / ICH SMBus host controller tests (src/dev/bus/smbus).
set(xspe_smbus_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/bus/pci/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/bus/i2c/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/bus/smbus/files.cmake)
set(xspe_smbus_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_smbus_saved})
xspe_eval_test(dev_smbus ${XSPE_CORE} ${XSPE_LIB} ${xspe_smbus_files} ${CMAKE_CURRENT_LIST_DIR}/smbus.lisp)
