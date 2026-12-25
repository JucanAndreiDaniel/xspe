# SPDX-License-Identifier: GPL-3.0-or-later
# The Panasonic 3DO machine (src/sys/threedo), in a build of it (XSPE_MACHINE=threedo):
# - threedo_dev: DRAM/VRAM/NVRAM byte-strided map, MADAM SPORT fill/copy, CLIO timers &
#   INT0/IRQ/FIQ routing, VDL chain with CLUT override & LRFORM, and AIF/Opera detection;
# - threedo_low / lower_threedo_low: boots a real ARM60 (arm7di) AIF binary with SPORT fill,
#   2-node VDL split screen, and CLIO VBlank + Timer 1 ARM IRQ handler for 2 frames;
# - threedo_kit: runs a generated .aif file through the threedo binary and checks --peek and --frame-hash;
# - threedo_pf / lower_threedo_pf: Portfolio's calls (src/os/portfolio), each behaviour and refusal (pf.lisp);
# - threedo_pfkit: --portfolio on our own programs and Opera volumes (pfprog.s, pfgen.py).
if(XSPE_MACHINE STREQUAL "threedo")
    set(td_t ${CMAKE_CURRENT_LIST_DIR})
    set(td_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_A32} ${XSPE_VDLVID} ${XSPE_PORTFOLIO} ${XSPE_THREEDO})
    xspe_eval_test(threedo_dev ${td_lisp} ${td_t}/dev.lisp)
    xspe_eval_test(threedo_low ${td_lisp} ${td_t}/low.lisp ${td_t}/run.lisp)
    xspe_lower_test(threedo_low ${td_lisp} ${td_t}/low.lisp)
    xspe_eval_test(threedo_pf ${td_lisp} ${td_t}/pf.lisp ${td_t}/run.lisp)
    xspe_lower_test(threedo_pf ${td_lisp} ${td_t}/pf.lisp)
endif()
if(XSPE_MACHINE STREQUAL "threedo" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(td_out ${CMAKE_CURRENT_BINARY_DIR}/threedo)
        add_test(NAME threedo_mkbin
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkbin.py ${td_out}/test.aif)
        set_tests_properties(threedo_mkbin PROPERTIES FIXTURES_SETUP threedo_mkbin)
        add_test(NAME threedo_kit
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x0800 ${td_out}/test.aif)
        set_tests_properties(threedo_kit PROPERTIES FIXTURES_REQUIRED threedo_mkbin
            PASS_REGULAR_EXPRESSION "frame 2 hash 9EA135827C5BC29F size 320x240.*peek 00000800 3D000042.*peek 00000804 00000002.*peek 00000808 00000005")
        add_test(NAME threedo_pfkit
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DPYTHON=${Python3_EXECUTABLE}
                -DOUT=${td_out}/pf -DEXPECTED=${XSPE_GOLDEN_DIR}/threedo_pfkit.out -DEXPECT_NONZERO=ON ${xspe_golden_args}
                -P ${CMAKE_CURRENT_LIST_DIR}/pfkit.cmake)
        set_tests_properties(threedo_pfkit PROPERTIES LABELS golden)
    endif()
endif()
