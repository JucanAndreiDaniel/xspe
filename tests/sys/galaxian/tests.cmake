# SPDX-License-Identifier: GPL-3.0-or-later
# Galaxian-class Z80 arcade board (src/sys/galaxian), in a build of it (XSPE_MACHINE=galaxian).
if(XSPE_MACHINE STREQUAL "galaxian")
    set(gx_t ${CMAKE_CURRENT_LIST_DIR})
    set(gx_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_Z80} ${XSPE_GALVID} ${XSPE_AY8910} ${XSPE_GALAXIAN})
    xspe_eval_test(galaxian_dev ${gx_lisp} ${gx_t}/dev.lisp)
    xspe_eval_test(galaxian_low ${gx_lisp} ${gx_t}/low.lisp ${gx_t}/run.lisp)
    xspe_lower_test(galaxian_low ${gx_lisp} ${gx_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "galaxian" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(gx_out ${CMAKE_CURRENT_BINARY_DIR}/galaxian)
        add_test(NAME galaxian_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkrom.py ${gx_out}/test.galx)
        set_tests_properties(galaxian_mkrom PROPERTIES FIXTURES_SETUP galaxian_mkrom)
        add_test(NAME galaxian_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x4000 ${gx_out}/test.galx)
        set_tests_properties(galaxian_kit PROPERTIES FIXTURES_REQUIRED galaxian_mkrom
            PASS_REGULAR_EXPRESSION "frame 2 hash 9EB0D8F3F352A2CF size 224x256.*peek 00004000 00000247")
    endif()
endif()
