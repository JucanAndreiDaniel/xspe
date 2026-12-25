# SPDX-License-Identifier: GPL-3.0-or-later
# TKG4 dual-CPU arcade board (src/sys/dkong), in a build of it (XSPE_MACHINE=dkong).
if(XSPE_MACHINE STREQUAL "dkong")
    set(dk_t ${CMAKE_CURRENT_LIST_DIR})
    set(dk_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_Z80} ${XSPE_MCS48} ${XSPE_DKVID} ${XSPE_I8255} ${XSPE_DKONG})
    xspe_eval_test(dkong_dev ${dk_lisp} ${dk_t}/dev.lisp)
    xspe_eval_test(dkong_low ${dk_lisp} ${dk_t}/low.lisp ${dk_t}/run.lisp)
    xspe_lower_test(dkong_low ${dk_lisp} ${dk_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "dkong" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(dk_out ${CMAKE_CURRENT_BINARY_DIR}/dkong)
        add_test(NAME dkong_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${dk_out}/test.dkg4)
        set_tests_properties(dkong_mkrom PROPERTIES FIXTURES_SETUP dkong_mkrom)
        add_test(NAME dkong_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x6000 ${dk_out}/test.dkg4)
        set_tests_properties(dkong_kit PROPERTIES FIXTURES_REQUIRED dkong_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash DF283D5C5A033E25 size 224x256.*peek 00006000 0000024B")
    endif()
endif()
