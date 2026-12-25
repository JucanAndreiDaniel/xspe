# SPDX-License-Identifier: GPL-3.0-or-later
# Magnavox Odyssey 2 / Videopac G7000 (src/sys/odyssey2), in a build of it (XSPE_MACHINE=odyssey2).
if(XSPE_MACHINE STREQUAL "odyssey2")
    set(o2_t ${CMAKE_CURRENT_LIST_DIR})
    set(o2_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_MCS48} ${XSPE_I8244} ${XSPE_ODYSSEY2})
    xspe_picture_tests(odyssey2 ${o2_lisp})
    xspe_eval_test(odyssey2_dev ${o2_lisp} ${o2_t}/dev.lisp)
    xspe_eval_test(odyssey2_low ${o2_lisp} ${o2_t}/low.lisp ${o2_t}/run.lisp)
    xspe_lower_test(odyssey2_low ${o2_lisp} ${o2_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "odyssey2" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(o2_out ${CMAKE_CURRENT_BINARY_DIR}/odyssey2)
        add_test(NAME odyssey2_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${o2_out}/test.bin)
        set_tests_properties(odyssey2_mkrom PROPERTIES FIXTURES_SETUP odyssey2_mkrom)
        add_test(NAME odyssey2_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x2000 ${o2_out}/test.bin)
        set_tests_properties(odyssey2_kit PROPERTIES FIXTURES_REQUIRED odyssey2_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash C60D1A53FE208FE5 size 160x200.*peek 00002000 0000024F")
    endif()
endif()
