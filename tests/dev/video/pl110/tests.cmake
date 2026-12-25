# SPDX-License-Identifier: GPL-3.0-or-later
# ARM PrimeCell PL110 / PL111 color LCD controller tests (src/dev/video/pl110).
set(xspe_pl110_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/video/fb/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/video/pl110/files.cmake)
set(xspe_pl110_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_pl110_saved})
xspe_eval_test(dev_pl110 ${XSPE_CORE} ${XSPE_LIB} ${xspe_pl110_files} ${CMAKE_CURRENT_LIST_DIR}/pl110.lisp)
