# SPDX-License-Identifier: GPL-3.0-or-later
# Williams 6809 arcade board (src/sys/williams), in a build of it (XSPE_MACHINE=williams).
if(XSPE_MACHINE STREQUAL "williams")
    set(wms_t ${CMAKE_CURRENT_LIST_DIR})
    set(wms_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M6809} ${XSPE_WMSVID} ${XSPE_M6821} ${XSPE_WILLIAMS})
    xspe_eval_test(williams_dev ${wms_lisp} ${wms_t}/dev.lisp)
    xspe_eval_test(williams_low ${wms_lisp} ${wms_t}/low.lisp ${wms_t}/run.lisp)
    xspe_lower_test(williams_low ${wms_lisp} ${wms_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "williams" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(wms_out ${CMAKE_CURRENT_BINARY_DIR}/williams)
        add_test(NAME williams_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${wms_out}/test.rom)
        set_tests_properties(williams_mkrom PROPERTIES FIXTURES_SETUP williams_mkrom)
        add_test(NAME williams_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x9800 ${wms_out}/test.rom)
        set_tests_properties(williams_kit PROPERTIES FIXTURES_REQUIRED williams_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash A8101D4E1AA6912B size 304x256.*peek 00009800 68020000")
    endif()
endif()
