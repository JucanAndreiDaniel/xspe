# SPDX-License-Identifier: GPL-3.0-or-later
# Toaplan 1 arcade board (src/sys/toaplan1), in a build of it (XSPE_MACHINE=toaplan1).
if(XSPE_MACHINE STREQUAL "toaplan1")
    set(tp1_t ${CMAKE_CURRENT_LIST_DIR})
    set(tp1_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M68K} ${XSPE_Z80} ${XSPE_TP1VID} ${XSPE_DEV} ${XSPE_OPL} ${XSPE_TOAPLAN1})
    xspe_eval_test(toaplan1_dev ${tp1_lisp} ${tp1_t}/dev.lisp)
    xspe_eval_test(toaplan1_low ${tp1_lisp} ${tp1_t}/low.lisp ${tp1_t}/run.lisp)
    xspe_lower_test(toaplan1_low ${tp1_lisp} ${tp1_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "toaplan1" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(tp1_out ${CMAKE_CURRENT_BINARY_DIR}/toaplan1)
        add_test(NAME toaplan1_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${tp1_out}/test.tp1)
        set_tests_properties(toaplan1_mkrom PROPERTIES FIXTURES_SETUP toaplan1_mkrom)
        add_test(NAME toaplan1_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x080000 ${tp1_out}/test.tp1)
        set_tests_properties(toaplan1_kit PROPERTIES FIXTURES_REQUIRED toaplan1_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash 4035B5C92B491325 size 320x240.*peek 00080000 7A010002")
    endif()
endif()
