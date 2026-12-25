# SPDX-License-Identifier: GPL-3.0-or-later
# Yamaha YM2612 OPN2 6-ch FM + Ch3 special + LFO + SSG-EG + DAC + Timer A/B (src/dev/audio/ym2612),
# tested standalone in every build.
set(xspe_ym2612_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/audio/ym2612/files.cmake)
set(xspe_ym2612_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_ym2612_saved})
xspe_eval_test(dev_ym2612 ${XSPE_CORE} ${xspe_ym2612_files} ${CMAKE_CURRENT_LIST_DIR}/ym2612.lisp)
