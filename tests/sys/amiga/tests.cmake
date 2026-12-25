# SPDX-License-Identifier: GPL-3.0-or-later
# The Amiga 500 (OCS) machine (src/sys/amiga), in a build of it (XSPE_MACHINE=amiga):
# - amiga_dev: Chip/Slow RAM, Paula SET/CLR & IPL, CIA-A timer IRQ, Agnus Blitter & Copper, Denise bitplanes;
# - amiga_low / lower_amiga_low: real 68000 code runs Blitter fill, Copper raster splits, Denise bitplane & VERTB IRQ;
# - amiga_kit_hunk: loads a 2-hunk AmigaDOS executable (HUNK_CODE + HUNK_RELOC32 + HUNK_DATA Copper list) in kit.amiga.m68000.hle.
if(XSPE_MACHINE STREQUAL "amiga")
    set(ami_t ${CMAKE_CURRENT_LIST_DIR})
    set(ami_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M68K} ${XSPE_DENISE} ${XSPE_AMIGA})
    xspe_picture_tests(amiga ${ami_lisp})
    xspe_eval_test(amiga_dev ${ami_lisp} ${ami_t}/dev.lisp)
    xspe_eval_test(amiga_low ${ami_lisp} ${ami_t}/low.lisp ${ami_t}/run.lisp)
    xspe_lower_test(amiga_low ${ami_lisp} ${ami_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "amiga" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(ami_out ${CMAKE_CURRENT_BINARY_DIR}/amiga)
        add_test(NAME amiga_mkimg
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkamiga.py ${ami_out}/test.exe)
        set_tests_properties(amiga_mkimg PROPERTIES FIXTURES_SETUP amiga_mkimg)
        add_test(NAME amiga_kit_hunk
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x030000 ${ami_out}/test.exe)
        set_tests_properties(amiga_kit_hunk PROPERTIES FIXTURES_REQUIRED amiga_mkimg
            PASS_REGULAR_EXPRESSION "size 320x256.*peek 00030000 00FF0000\npeek 00030004 600D600D")
    endif()
endif()
