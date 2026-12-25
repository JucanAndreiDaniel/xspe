# SPDX-License-Identifier: GPL-3.0-or-later
# Emerson Arcadia 2001 (src/sys/arcadia), in a build of it (XSPE_MACHINE=arcadia).
if(XSPE_MACHINE STREQUAL "arcadia")
    set(arc_t ${CMAKE_CURRENT_LIST_DIR})
    set(arc_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_S2650} ${XSPE_S2637} ${XSPE_ARCADIA})
    xspe_picture_tests(arcadia ${arc_lisp})
    xspe_eval_test(arcadia_dev ${arc_lisp} ${arc_t}/dev.lisp)
    xspe_eval_test(arcadia_low ${arc_lisp} ${arc_t}/low.lisp ${arc_t}/run.lisp)
    xspe_lower_test(arcadia_low ${arc_lisp} ${arc_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "arcadia" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(arc_out ${CMAKE_CURRENT_BINARY_DIR}/arcadia)
        add_test(NAME arcadia_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${arc_out}/test.bin)
        set_tests_properties(arcadia_mkrom PROPERTIES FIXTURES_SETUP arcadia_mkrom)
        add_test(NAME arcadia_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x19C0 ${arc_out}/test.bin)
        set_tests_properties(arcadia_kit PROPERTIES FIXTURES_REQUIRED arcadia_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash 41AC7D9CDD7A0EE5 size 128x208.*peek 000019C0 000002A2")
    endif()
endif()
