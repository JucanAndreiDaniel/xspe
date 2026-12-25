# SPDX-License-Identifier: GPL-3.0-or-later
# The Atari ST machine (src/sys/st), in a build of it (XSPE_MACHINE=st):
# - st_dev: 24-bit bus map & Bus Error exception, Shifter low/med/high planar video & palette,
#   MC68901 MFP timers & vectored IRQs, the YM2149's tone through the bus and its state, and GEMDOS .PRG relocation;
# - st_low / lower_st_low: boots a real 68000 GEMDOS .PRG with relocation fixups, draws
#   4-plane pixels, runs MFP Timer B raster-split + VBlank IRQ handlers for 2 frames;
# - st_kit: runs a generated .prg file through the st binary and checks --peek and --frame-hash;
# - st_tone, st_statesnd: a generated .prg plays a tone: its pitch in --audio-out's file, and a state saved while it plays.
if(XSPE_MACHINE STREQUAL "st")
    set(st_t ${CMAKE_CURRENT_LIST_DIR})
    set(st_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M68K} ${XSPE_STSHIFTER} ${XSPE_AY8910} ${XSPE_ST})
    # with the kit's main.lisp, whose DEFINE-STATE the sound's test saves and loads by
    xspe_eval_test(st_dev ${st_lisp} ${XSPE_SPIRV} ${XSPE_VK} ${XSPE_PRESENT} ${XSPE_RUN}
        ${PROJECT_SOURCE_DIR}/src/present/nopixelpicture.lisp
        ${PROJECT_SOURCE_DIR}/src/sys/st/show.lisp ${PROJECT_SOURCE_DIR}/src/sys/st/main.lisp
        ${PROJECT_SOURCE_DIR}/tests/lib/soundcatch.lisp ${st_t}/dev.lisp)
    xspe_eval_test(st_low ${st_lisp} ${st_t}/low.lisp ${st_t}/run.lisp)
    xspe_lower_test(st_low ${st_lisp} ${st_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "st" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(st_out ${CMAKE_CURRENT_BINARY_DIR}/st)
        add_test(NAME st_mkprg
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkprg.py ${st_out}/test.prg)
        set_tests_properties(st_mkprg PROPERTIES FIXTURES_SETUP st_mkprg)
        add_test(NAME st_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x0800 ${st_out}/test.prg)
        set_tests_properties(st_kit PROPERTIES FIXTURES_REQUIRED st_mkprg
            PASS_REGULAR_EXPRESSION "frame 2 hash 4996B25DA0B76D65 size 640x400.*peek 00000800 53540042.*peek 00000804 00020001")
        add_test(NAME st_mksnd
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkprg.py ${st_out}/sound.prg sound)
        set_tests_properties(st_mksnd PROPERTIES FIXTURES_SETUP st_mksnd)
        # the YM2149 is heard at its pitch (tests/run/tone.cmake), and its state comes back with an early one (statesnd.cmake)
        add_test(NAME st_tone
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DIMAGE=${st_out}/sound.prg -DHZ=441.31
                -DFRAMES=60 -DPYTHON=${Python3_EXECUTABLE} -DOUT=${st_out}/tone -P ${PROJECT_SOURCE_DIR}/tests/run/tone.cmake)
        add_test(NAME st_statesnd
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DIMAGE=${st_out}/sound.prg -DPEEK=0x0800
                -DON=0F000000 -DOFF=00000000 -DPYTHON=${Python3_EXECUTABLE} -DOUT=${st_out}/statesnd
                -P ${PROJECT_SOURCE_DIR}/tests/run/statesnd.cmake)
        set_tests_properties(st_tone st_statesnd PROPERTIES FIXTURES_REQUIRED st_mksnd)
    endif()
endif()
