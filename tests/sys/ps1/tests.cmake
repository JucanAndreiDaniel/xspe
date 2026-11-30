# SPDX-License-Identifier: GPL-3.0-or-later
# The PS1 machine (src/sys/ps1), in a build of it (LPS3_MACHINE=ps1: its
# CPU accesses go through its memory map, src/isa/mips/bus.lisp): the
# devices on hand-made cases (ps1_dev), the MDEC against xps1emu's
# (ps1_mdecdiff), and a real disc in the emulator
# binary (ps1_disc, label disc, LPS3_TEST_PS1_DISC's .cue, skipped when
# absent): booted by the HLE BIOS, run headless and deterministic, the
# hashes of its displayed frames against ps1_disc.out; ps1_game the same
# into the first stage with a pad script (game.pad).
if(LPS3_MACHINE STREQUAL "ps1")
    set(ps1_t ${CMAKE_CURRENT_LIST_DIR})
    set(ps1_lisp ${LPS3_CORE} ${LPS3_LIB} ${LPS3_MIPS} ${LPS3_PSXGPU} ${LPS3_PS1})
    lps3_eval_test(ps1_dev ${ps1_lisp} ${ps1_t}/dev.lisp)

    # the MDEC against xps1emu's mdec.c (random colour macroblocks; mdecdiff.c)
    if(EXISTS ${LPS3_XPS1EMU_DIR}/mdec.c)
        set(cases ${CMAKE_CURRENT_BINARY_DIR}/ps1/mdeccases.lisp)
        add_test(NAME ps1_mdecdiff_cases
            COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} -DXPS1EMU=${LPS3_XPS1EMU_DIR}
                "-DSRCS=${ps1_t}/mdecdiff.c;${LPS3_XPS1EMU_DIR}/mdec.c" "-DARGS=12;1" -DOUT=${cases}
                -P ${PROJECT_SOURCE_DIR}/tests/isa/mips/refcases.cmake)
        set_tests_properties(ps1_mdecdiff_cases PROPERTIES FIXTURES_SETUP ps1_mdeccases)
        lps3_eval_test(ps1_mdecdiff ${ps1_lisp} ${cases} ${ps1_t}/mdecdiff.lisp ${ps1_t}/run.lisp)
        lps3_lower_test(ps1_mdecdiff ${ps1_lisp} ${cases} ${ps1_t}/mdecdiff.lisp)
        set_tests_properties(ps1_mdecdiff lower_ps1_mdecdiff PROPERTIES FIXTURES_REQUIRED ps1_mdeccases)
    endif()

    set(LPS3_TEST_PS1_CUE "/tank/ps1/Vib Ribbon (Europe) (En,Fr,De,Es,It)/Vib-Ribbon (Europe) (En,Fr,De,Es,It).cue"
        CACHE FILEPATH "a PS1 disc's CUE sheet for the test ps1_disc (golden: Vib-Ribbon (Europe)'s frames)")
    if(TARGET ${LPS3_PREFIX})
        add_test(NAME ps1_disc
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${LPS3_PREFIX}> "-DDISC=${LPS3_TEST_PS1_CUE}"
                -DEXPECTED=${LPS3_GOLDEN_DIR}/ps1_disc.out -DOUT=${CMAKE_CURRENT_BINARY_DIR}/ps1_disc
                -DFRAMES=1000 -DEVERY=100 ${lps3_golden_args} -P ${ps1_t}/boot.cmake)
        set_tests_properties(ps1_disc PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " TIMEOUT 600 LABELS "disc;golden")
        # into the game: the menus by a pad script, the first stage (CD-DA
        # playing, the SPU's capture buffers feeding the level generator)
        add_test(NAME ps1_game
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${LPS3_PREFIX}> "-DDISC=${LPS3_TEST_PS1_CUE}"
                -DEXPECTED=${LPS3_GOLDEN_DIR}/ps1_game.out -DOUT=${CMAKE_CURRENT_BINARY_DIR}/ps1_game
                -DFRAMES=3000 -DEVERY=250 -DPAD=${ps1_t}/game.pad ${lps3_golden_args} -P ${ps1_t}/boot.cmake)
        set_tests_properties(ps1_game PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " TIMEOUT 900 LABELS "disc;golden"
            RUN_SERIAL TRUE)
    endif()
endif()
