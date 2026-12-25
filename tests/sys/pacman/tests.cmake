# SPDX-License-Identifier: GPL-3.0-or-later
# Namco Z80 arcade board (src/sys/pacman), in a build of it (XSPE_MACHINE=pacman).
if(XSPE_MACHINE STREQUAL "pacman")
    set(pacman_t ${CMAKE_CURRENT_LIST_DIR})
    set(pacman_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_Z80} ${XSPE_PACVID} ${XSPE_NAMCOWSG} ${XSPE_PACMAN})
    xspe_eval_test(pacman_dev ${pacman_lisp} ${pacman_t}/dev.lisp)
    xspe_eval_test(pacman_low ${pacman_lisp} ${pacman_t}/low.lisp ${pacman_t}/run.lisp)
    xspe_lower_test(pacman_low ${pacman_lisp} ${pacman_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "pacman" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(pacman_out ${CMAKE_CURRENT_BINARY_DIR}/pacman)
        add_test(NAME pacman_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${pacman_out}/test.pac)
        set_tests_properties(pacman_mkrom PROPERTIES FIXTURES_SETUP pacman_mkrom)
        add_test(NAME pacman_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x4C00 ${pacman_out}/test.pac)
        set_tests_properties(pacman_kit PROPERTIES FIXTURES_REQUIRED pacman_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash E0BFDA635617DFE5 size 224x288.*peek 00004C00 000014A5")
    endif()
endif()
