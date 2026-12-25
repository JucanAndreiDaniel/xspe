# SPDX-License-Identifier: GPL-3.0-or-later
# Intel ICH AC'97 audio controller tests (src/dev/audio/ac97).
set(xspe_ac97_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/audio/ac97/files.cmake)
set(xspe_ac97_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_ac97_saved})
xspe_eval_test(dev_ac97 ${XSPE_CORE} ${XSPE_LIB} ${xspe_ac97_files} ${CMAKE_CURRENT_LIST_DIR}/ac97.lisp)
