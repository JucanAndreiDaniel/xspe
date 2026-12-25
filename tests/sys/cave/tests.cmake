# SPDX-License-Identifier: GPL-3.0-or-later
# CAVE 1st-Generation arcade board (src/sys/cave), in a build of it (XSPE_MACHINE=cave).
if(XSPE_MACHINE STREQUAL "cave")
    set(cave_t ${CMAKE_CURRENT_LIST_DIR})
    set(cave_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M68K} ${XSPE_CAVEVID} ${XSPE_MSM6295} ${XSPE_CAVE})
    xspe_eval_test(cave_dev ${cave_lisp} ${cave_t}/dev.lisp)
    xspe_eval_test(cave_low ${cave_lisp} ${cave_t}/low.lisp ${cave_t}/run.lisp)
    xspe_lower_test(cave_low ${cave_lisp} ${cave_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "cave" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(cave_out ${CMAKE_CURRENT_BINARY_DIR}/cave)
        add_test(NAME cave_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${cave_out}/test.cave)
        set_tests_properties(cave_mkrom PROPERTIES FIXTURES_SETUP cave_mkrom)
        add_test(NAME cave_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x100000 ${cave_out}/test.cave)
        set_tests_properties(cave_kit PROPERTIES FIXTURES_REQUIRED cave_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash 7EDD71A464AEF325 size 320x240.*peek 00100000 CA7E0002")
    endif()
endif()
