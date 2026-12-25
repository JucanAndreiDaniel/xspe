# SPDX-License-Identifier: GPL-3.0-or-later
# The Commodore 64 machine (src/sys/c64), in a build of it (XSPE_MACHINE=c64):
# - c64_dev: 6510 $00/$01 PLA banking, CIA1/CIA2 timers & IRQ/NMI, VIC-II bank select and text/bitmap modes,
#   the SID's tone through the bus and its state;
# - c64_low / lower_c64_low: boots a real 6502 .prg (BASIC SYS 2064 stub), draws text + raster-split border via VIC-II IRQ;
# - c64_kit: runs a generated .prg file through the c64 binary and checks --peek and --frame-hash;
# - c64_tone, c64_statesnd: a generated .prg plays a tone: its pitch in --audio-out's file, and a state saved while it plays.
if(XSPE_MACHINE STREQUAL "c64")
    set(c64_t ${CMAKE_CURRENT_LIST_DIR})
    set(c64_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M6502} ${XSPE_VIC2} ${XSPE_SID} ${XSPE_C64})
    # with the kit's main.lisp, whose DEFINE-STATE the sound's test saves and loads by
    xspe_eval_test(c64_dev ${c64_lisp} ${XSPE_SPIRV} ${XSPE_VK} ${XSPE_PRESENT} ${XSPE_RUN}
        ${PROJECT_SOURCE_DIR}/src/present/nopixelpicture.lisp
        ${PROJECT_SOURCE_DIR}/src/sys/c64/show.lisp ${PROJECT_SOURCE_DIR}/src/sys/c64/main.lisp
        ${PROJECT_SOURCE_DIR}/tests/lib/soundcatch.lisp ${c64_t}/dev.lisp)
    xspe_eval_test(c64_low ${c64_lisp} ${c64_t}/low.lisp ${c64_t}/run.lisp)
    xspe_lower_test(c64_low ${c64_lisp} ${c64_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "c64" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(c64_out ${CMAKE_CURRENT_BINARY_DIR}/c64)
        add_test(NAME c64_mkprg
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkprg.py ${c64_out}/test.prg)
        set_tests_properties(c64_mkprg PROPERTIES FIXTURES_SETUP c64_mkprg)
        add_test(NAME c64_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x0200 ${c64_out}/test.prg)
        set_tests_properties(c64_kit PROPERTIES FIXTURES_REQUIRED c64_mkprg
            PASS_REGULAR_EXPRESSION "frame 2 hash A69CF4C4378E972A size 384x272.*peek 00000200 00000342")
        add_test(NAME c64_mksnd
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkprg.py ${c64_out}/sound.prg sound)
        set_tests_properties(c64_mksnd PROPERTIES FIXTURES_SETUP c64_mksnd)
        # the SID is heard at its pitch (tests/run/tone.cmake), and its state comes back with an early one (statesnd.cmake)
        add_test(NAME c64_tone
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DIMAGE=${c64_out}/sound.prg -DHZ=440.03
                -DFRAMES=60 -DPYTHON=${Python3_EXECUTABLE} -DOUT=${c64_out}/tone -P ${PROJECT_SOURCE_DIR}/tests/run/tone.cmake)
        add_test(NAME c64_statesnd
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DIMAGE=${c64_out}/sound.prg -DPEEK=0x0200
                -DON=000000FF -DOFF=00000000 -DPYTHON=${Python3_EXECUTABLE} -DOUT=${c64_out}/statesnd
                -P ${PROJECT_SOURCE_DIR}/tests/run/statesnd.cmake)
        set_tests_properties(c64_tone c64_statesnd PROPERTIES FIXTURES_REQUIRED c64_mksnd)
    endif()
endif()
