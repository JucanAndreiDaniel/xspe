# SPDX-License-Identifier: GPL-3.0-or-later
# The FM Towns Marty machine (src/sys/towns), in a build of it (XSPE_MACHINE=towns):
# - towns_dev: physical memory map, CRTC/palette/layers/sprites compositor, I/O ports and MP loader;
# - towns_low / lower_towns_low: IA-32 code runs I/O ports, INT 21h/90h, renders Layer 0/1 + sprite and exits;
# - towns_kit_exp / towns_kit_elf: runs generated Phar Lap .EXP and IA-32 ELF32 through kit.towns.i486.hle.
if(XSPE_MACHINE STREQUAL "towns")
    set(tw_t ${CMAKE_CURRENT_LIST_DIR})
    set(tw_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_I386_MACHINE} ${XSPE_TOWNSVID} ${XSPE_RF5C68}
        ${XSPE_TOWNSOS} ${XSPE_TOWNS})
    xspe_eval_test(towns_dev ${tw_lisp} ${PROJECT_SOURCE_DIR}/tests/lib/soundcatch.lisp ${tw_t}/dev.lisp)
    xspe_eval_test(towns_low ${tw_lisp} ${tw_t}/low.lisp ${tw_t}/run.lisp)
    xspe_lower_test(towns_low ${tw_lisp} ${tw_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "towns" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(tw_out ${CMAKE_CURRENT_BINARY_DIR}/towns)
        add_test(NAME towns_mkimg
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mktowns.py
                ${tw_out}/test.exp ${tw_out}/test.elf)
        set_tests_properties(towns_mkimg PROPERTIES FIXTURES_SETUP towns_mkimg)
        add_test(NAME towns_kit_exp
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x00020000 ${tw_out}/test.exp)
        set_tests_properties(towns_kit_exp PROPERTIES FIXTURES_REQUIRED towns_mkimg
            PASS_REGULAR_EXPRESSION "hash B131F5C40211AE25 size 320x240.*peek 00020000 00000004\npeek 00020004 00000005\npeek 00020008 0000544F\npeek 0002000C 00180000\npeek 00020010 00000140\npeek 00020014 000000F0\npeek 00020018 544F574E")
        add_test(NAME towns_kit_elf
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x00020000 ${tw_out}/test.elf)
        set_tests_properties(towns_kit_elf PROPERTIES FIXTURES_REQUIRED towns_mkimg
            PASS_REGULAR_EXPRESSION "hash B131F5C40211AE25 size 320x240.*peek 00020000 00000004\npeek 00020004 00000005\npeek 00020008 0000544F\npeek 0002000C 00180000\npeek 00020010 00000140\npeek 00020014 000000F0\npeek 00020018 544F574E")
        add_test(NAME towns_mksnd
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mktowns.py sound ${tw_out}/sound.exp)
        set_tests_properties(towns_mksnd PROPERTIES FIXTURES_SETUP towns_mksnd)
        # the PCM chip is in the state: a byte of its wave RAM comes back with an early state (tests/run/statesnd.cmake)
        add_test(NAME towns_statesnd
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DIMAGE=${tw_out}/sound.exp -DPEEK=0x20000
                -DON=0000005A -DOFF=00000000 -DPYTHON=${Python3_EXECUTABLE} -DOUT=${tw_out}/statesnd
                -P ${PROJECT_SOURCE_DIR}/tests/run/statesnd.cmake)
        set_tests_properties(towns_statesnd PROPERTIES FIXTURES_REQUIRED towns_mksnd)
    endif()
endif()
