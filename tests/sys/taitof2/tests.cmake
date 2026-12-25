# SPDX-License-Identifier: GPL-3.0-or-later
# Taito F2 System arcade board (src/sys/taitof2), in a build of it (XSPE_MACHINE=taitof2).
if(XSPE_MACHINE STREQUAL "taitof2")
    set(tf2_t ${CMAKE_CURRENT_LIST_DIR})
    set(tf2_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M68K} ${XSPE_Z80} ${XSPE_TF2VID} ${XSPE_AY8910} ${XSPE_YM2610} ${XSPE_TAITOF2})
    xspe_eval_test(taitof2_dev ${tf2_lisp} ${PROJECT_SOURCE_DIR}/tests/lib/soundcatch.lisp ${tf2_t}/dev.lisp)
    xspe_eval_test(taitof2_low ${tf2_lisp} ${tf2_t}/low.lisp ${tf2_t}/run.lisp)
    xspe_lower_test(taitof2_low ${tf2_lisp} ${tf2_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "taitof2" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(tf2_out ${CMAKE_CURRENT_BINARY_DIR}/taitof2)
        add_test(NAME taitof2_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${tf2_out}/test.tf2)
        set_tests_properties(taitof2_mkrom PROPERTIES FIXTURES_SETUP taitof2_mkrom)
        add_test(NAME taitof2_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x100000 ${tf2_out}/test.tf2)
        set_tests_properties(taitof2_kit PROPERTIES FIXTURES_REQUIRED taitof2_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash 253D452224298325 size 320x224.*peek 00100000 F2000002")
    endif()
endif()
