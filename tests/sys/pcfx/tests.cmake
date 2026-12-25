# SPDX-License-Identifier: GPL-3.0-or-later
# The NEC PC-FX machine (src/sys/pcfx), in a build of it (XSPE_MACHINE=pcfx):
# - pcfx_dev: V810 memory/I/O bus separation, Backup RAM gating, HuC6261 YUV844 palette &
#   priority compositor, dual HuC6270 VDCs & VRAM DMA, HuC6272 KING KRAM, ICU & Timer;
# - pcfx_low / lower_pcfx_low: V810 program configures HuC6261 + dual HuC6270 VDC-A/VDC-B +
#   SATB DMA + Timer & VDC-A VBlank IRQs, renders 3 frames and checks hash/pixels/counters;
# - pcfx_kit: runs a generated V810 ELF32 image through kit.pcfx.v810.lle.
if(XSPE_MACHINE STREQUAL "pcfx")
    set(pcfx_t ${CMAKE_CURRENT_LIST_DIR})
    set(pcfx_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_V810} ${XSPE_HUC6261} ${XSPE_PCFX})
    xspe_eval_test(pcfx_dev ${pcfx_lisp} ${pcfx_t}/dev.lisp)
    xspe_eval_test(pcfx_low ${pcfx_lisp} ${pcfx_t}/low.lisp ${pcfx_t}/run.lisp)
    xspe_lower_test(pcfx_low ${pcfx_lisp} ${pcfx_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "pcfx" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(pcfx_out ${CMAKE_CURRENT_BINARY_DIR}/pcfx)
        add_test(NAME pcfx_mkbin
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkbin.py ${pcfx_out}/test.elf)
        set_tests_properties(pcfx_mkbin PROPERTIES FIXTURES_SETUP pcfx_mkbin)
        add_test(NAME pcfx_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 3
                --frame-hash 1 --peek 0x1000 ${pcfx_out}/test.elf)
        set_tests_properties(pcfx_kit PROPERTIES FIXTURES_REQUIRED pcfx_mkbin
            PASS_REGULAR_EXPRESSION "frame 3 hash BAC061A80E1A2613 size 256x240.*peek 00001000 50434658")
    endif()
endif()
