# SPDX-License-Identifier: GPL-3.0-or-later
# Sega System 16B arcade board (src/sys/segas16), in a build of it (XSPE_MACHINE=segas16).
if(XSPE_MACHINE STREQUAL "segas16")
    set(segas16_t ${CMAKE_CURRENT_LIST_DIR})
    set(segas16_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M68K} ${XSPE_Z80} ${XSPE_S16BVID}
                     ${XSPE_YM2151} ${XSPE_SEGAS16})
    xspe_eval_test(segas16_dev ${segas16_lisp} ${segas16_t}/dev.lisp)
    xspe_eval_test(segas16_low ${segas16_lisp} ${segas16_t}/low.lisp ${segas16_t}/run.lisp)
    xspe_lower_test(segas16_low ${segas16_lisp} ${segas16_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "segas16" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(segas16_out ${CMAKE_CURRENT_BINARY_DIR}/segas16)
        add_test(NAME segas16_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${segas16_out}/test.s16b)
        set_tests_properties(segas16_mkrom PROPERTIES FIXTURES_SETUP segas16_mkrom)
        add_test(NAME segas16_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0xFF0000 ${segas16_out}/test.s16b)
        set_tests_properties(segas16_kit PROPERTIES FIXTURES_REQUIRED segas16_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash ADB5AFEB8178BAA5 size 320x224.*peek 00FF0000 00160002")
    endif()
endif()
