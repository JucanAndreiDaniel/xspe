# SPDX-License-Identifier: GPL-3.0-or-later
# The Macintosh Quadra 800 machine (src/sys/mac/quadra800), in a build of it
# (XSPE_MACHINE=mac/quadra800 or short alias XSPE_MACHINE=quadra800):
# - mac_dev: VIA1 PA4 ROM overlay toggle, VIA1/VIA2 Timer 1 & IPL 1/2 IRQs, DAFB 1/8/16/32bpp
#   & RAMDAC CLUT rendering, and MC68040 VBR + Format 0 interrupt frame delivery;
# - mac_low / lower_mac_low: boots a real MC68040 binary with DAFB 8bpp CLUT, MOVEC VBR,
#   and VIA1/VIA2 VBlank IRQ handlers over 2 frames;
# - mac_kit: runs a generated 68040 binary through the quadra800 binary and checks --peek and --frame-hash.
if(XSPE_MACHINE_PATH STREQUAL "mac/quadra800")
    set(mac_t ${CMAKE_CURRENT_LIST_DIR})
    set(mac_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_M68K} ${XSPE_DAFBVID} ${XSPE_QUADRA800})
    xspe_eval_test(mac_dev ${mac_lisp} ${mac_t}/dev.lisp)
    xspe_eval_test(mac_low ${mac_lisp} ${mac_t}/low.lisp ${mac_t}/run.lisp)
    xspe_lower_test(mac_low ${mac_lisp} ${mac_t}/low.lisp)
endif()
if(XSPE_MACHINE_PATH STREQUAL "mac/quadra800" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(mac_out ${CMAKE_CURRENT_BINARY_DIR}/mac)
        add_test(NAME mac_mkbin
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkbin.py ${mac_out}/test.bin)
        set_tests_properties(mac_mkbin PROPERTIES FIXTURES_SETUP mac_mkbin)
        add_test(NAME mac_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x0800 ${mac_out}/test.bin)
        set_tests_properties(mac_kit PROPERTIES FIXTURES_REQUIRED mac_mkbin
            PASS_REGULAR_EXPRESSION "frame 2 hash 696241E10D445E3C size 640x480.*peek 00000800 04008000.*peek 00000804 00020002")
    endif()
endif()
