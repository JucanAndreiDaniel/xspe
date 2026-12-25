# SPDX-License-Identifier: GPL-3.0-or-later
# The PC Engine / TurboGrafx-16 machine (src/sys/pce), in a build of it (XSPE_MACHINE=pce):
# - pce_dev: HuC6280 opcodes (CSH, TAM, SXY/SAX/SAY, ST0-ST2, TII), VCE GRB333 palette & VDC DMA;
# - pce_low / lower_pce_low: HuC6280 ROM uploads BG tiles & sprites via ST0-ST2 + TIA, triggers SATB DMA,
#   handles VDC VBlank (FFF8h) and Timer (FFFAh) IRQs and renders a 256x240 frame;
# - pce_kit: runs a generated 512-byte-headered .pce HuCard ROM through kit.pce.huc6280.hle.
if(XSPE_MACHINE STREQUAL "pce")
    set(pce_t ${CMAKE_CURRENT_LIST_DIR})
    set(pce_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M6502} ${XSPE_HUC6270} ${XSPE_PCE})
    xspe_eval_test(pce_dev ${pce_lisp} ${pce_t}/dev.lisp)
    xspe_eval_test(pce_low ${pce_lisp} ${pce_t}/low.lisp ${pce_t}/run.lisp)
    xspe_lower_test(pce_low ${pce_lisp} ${pce_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "pce" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(pce_out ${CMAKE_CURRENT_BINARY_DIR}/pce)
        add_test(NAME pce_mkrom
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkpce.py ${pce_out}/test.pce)
        set_tests_properties(pce_mkrom PROPERTIES FIXTURES_SETUP pce_mkrom)
        add_test(NAME pce_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 3
                --frame-hash 1 --peek 0x1F0000 ${pce_out}/test.pce)
        set_tests_properties(pce_kit PROPERTIES FIXTURES_REQUIRED pce_mkrom
            PASS_REGULAR_EXPRESSION "frame 3 hash 35112B277654C985 size 256x240.*peek 001F0000 000A0242")
    endif()
endif()
