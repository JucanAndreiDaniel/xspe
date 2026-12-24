# SPDX-License-Identifier: GPL-3.0-or-later
# The Xbox 360 machine (src/sys/x360), in a build of it (XSPE_MACHINE=x360):
# - x360_dev: Xenon threads/KPCR, 512 MiB physical/virtual allocators, xboxkrnl/xam ordinal HLE,
#   and refusal of encrypted / LZX-compressed XEX2 basefiles by name;
# - x360_low / lower_x360_low: assembled big-endian PPC64 program invokes xboxkrnl/xam ordinal
#   thunks, paints a 64x48 XRGB8888 framebuffer, swaps via VdSwap and exits cleanly;
# - x360_kit_xex / x360_kit_elf: runs a synthetic uncompressed XEX2 (with xboxkrnl/xam ordinal
#   imports) and a big-endian PPC64 ELF64 through the compiled kit.x360.xenon.hle binary.
if(XSPE_MACHINE STREQUAL "x360")
    set(x360_t ${CMAKE_CURRENT_LIST_DIR})
    set(x360_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_PPC_MACHINE} ${XSPE_X360KRNL} ${XSPE_X360})
    xspe_eval_test(x360_dev ${x360_lisp} ${x360_t}/dev.lisp)
    xspe_eval_test(x360_low ${x360_lisp} ${x360_t}/low.lisp ${x360_t}/run.lisp)
    xspe_lower_test(x360_low ${x360_lisp} ${x360_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "x360" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(x360_out ${CMAKE_CURRENT_BINARY_DIR}/x360)
        add_test(NAME x360_mkbin
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkbin.py
                ${x360_out}/test.xex ${x360_out}/test.elf)
        set_tests_properties(x360_mkbin PROPERTIES FIXTURES_SETUP x360_mkbin)
        add_test(NAME x360_kit_xex
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x00200000 ${x360_out}/test.xex)
        set_tests_properties(x360_kit_xex PROPERTIES FIXTURES_REQUIRED x360_mkbin
            PASS_REGULAR_EXPRESSION "size 64x48.*peek 00200000 02F90838\npeek 00200004 01000000\npeek 00200008 40000000\npeek 0020000C 00024497\npeek 00200010 0000A5A5\npeek 00200014 600D3600")
        add_test(NAME x360_kit_elf
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x00200000 ${x360_out}/test.elf)
        set_tests_properties(x360_kit_elf PROPERTIES FIXTURES_REQUIRED x360_mkbin
            PASS_REGULAR_EXPRESSION "size 64x48.*peek 00200000 02F90838\npeek 00200004 01000000\npeek 00200008 40000000\npeek 0020000C 00000001\npeek 00200010 0000A5A5\npeek 00200014 600D3600")
    endif()
endif()
