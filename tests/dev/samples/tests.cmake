# SPDX-License-Identifier: GPL-3.0-or-later
# The instructional devices (src/dev/<category>/sample) in every build, all of them in one image: no machine loads one.
set(xspe_samples_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
list(APPEND XSPE_LISP ${XSPE_CORE_DEVREG} ${XSPE_CORE_BUSMAP})
foreach(category audio bus coproc crypto gpu input io irq mem misc net soc storage timer usb video)
    include(${PROJECT_SOURCE_DIR}/src/dev/${category}/sample/files.cmake)
endforeach()
set(xspe_samples_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_samples_saved})
xspe_eval_test(dev_samples ${XSPE_CORE} ${XSPE_LIB} ${xspe_samples_files} ${CMAKE_CURRENT_LIST_DIR}/samples.lisp)
