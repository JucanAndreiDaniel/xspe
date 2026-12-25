# SPDX-License-Identifier: GPL-3.0-or-later
# The CPS-1 arcade board (src/sys/cps1), in a build of it (XSPE_MACHINE=cps1):
# - cps1_dev: CPS-A/B registers & 16x16 hardware multiplier, GFX RAM palette/Scroll1/OBJ,
#   68k-to-Z80 sound latch, YM2151 OPM & OKI MSM6295 wiring;
# - cps1_low / lower_cps1_low: runs a dual-CPU 68000+Z80 bundle drawing Scroll1 + OBJ sprites,
#   handling 68000 Level 2 VBlank IRQs, playing YM2151 FM + MSM6295 ADPCM, verifying pixels & hash;
# - cps1_mkrom / cps1_kit: runs a generated .cps1 bundle in kit.cps1.m68000.hle.
if(XSPE_MACHINE STREQUAL "cps1")
    set(cps1_t ${CMAKE_CURRENT_LIST_DIR})
    set(cps1_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M68K} ${XSPE_Z80} ${XSPE_CPS1PPU}
                  ${XSPE_YM2151} ${XSPE_MSM6295} ${XSPE_CPS1})
    xspe_eval_test(cps1_dev ${cps1_lisp} ${cps1_t}/dev.lisp)
    xspe_eval_test(cps1_low ${cps1_lisp} ${cps1_t}/low.lisp ${cps1_t}/run.lisp)
    xspe_lower_test(cps1_low ${cps1_lisp} ${cps1_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "cps1" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(cps1_out ${CMAKE_CURRENT_BINARY_DIR}/cps1)
        add_test(NAME cps1_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${cps1_out}/test.cps1)
        set_tests_properties(cps1_mkrom PROPERTIES FIXTURES_SETUP cps1_mkrom)
        add_test(NAME cps1_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0xFF0000 ${cps1_out}/test.cps1)
        set_tests_properties(cps1_kit PROPERTIES FIXTURES_REQUIRED cps1_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash 5DECEF19B2058C25 size 384x224.*peek 00FF0000 00C10002")
    endif()
endif()
