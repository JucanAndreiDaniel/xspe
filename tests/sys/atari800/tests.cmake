# SPDX-License-Identifier: GPL-3.0-or-later
# Atari 800 home computer (src/sys/atari800), in a build of it (XSPE_MACHINE=atari800).
if(XSPE_MACHINE STREQUAL "atari800")
    set(a8_t ${CMAKE_CURRENT_LIST_DIR})
    set(a8_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M6502} ${XSPE_ANTIC} ${XSPE_POKEY} ${XSPE_M6821} ${XSPE_ATARI800})
    xspe_picture_tests(atari800 ${a8_lisp})
    xspe_eval_test(atari800_dev ${a8_lisp} ${a8_t}/dev.lisp)
    xspe_eval_test(atari800_low ${a8_lisp} ${a8_t}/low.lisp ${a8_t}/run.lisp)
    xspe_lower_test(atari800_low ${a8_lisp} ${a8_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "atari800" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(a8_out ${CMAKE_CURRENT_BINARY_DIR}/atari800)
        add_test(NAME atari800_mkxex
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkxex.py ${a8_out}/test.xex)
        set_tests_properties(atari800_mkxex PROPERTIES FIXTURES_SETUP atari800_mkxex)
        add_test(NAME atari800_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x0300 ${a8_out}/test.xex)
        set_tests_properties(atari800_kit PROPERTIES FIXTURES_REQUIRED atari800_mkxex
            PASS_REGULAR_EXPRESSION "frame 2 hash D70FE32A13C4AA99 size 320x192.*peek 00000300 000102A8")
    endif()
endif()
