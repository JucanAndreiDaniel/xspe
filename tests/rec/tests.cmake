# SPDX-License-Identifier: GPL-3.0-or-later
# The PPU recompiler (src/rec): emitters against their isel plans, and
# recompiled runs (the C ctil emits, whose blocks are real x86-64) against
# golden output (under LPS3_ECL_ORACLE also against ECL, which interprets).
# Only for a build whose CPU host has a recompiler (LPS3_REC, docs/isa.md).
if(NOT LPS3_REC)
    return()
endif()
set(rec_t ${CMAKE_CURRENT_LIST_DIR})
set(rec_lisp ${LPS3_CORE} ${LPS3_PPC} ${LPS3_SPU} ${LPS3_SPIRV} ${LPS3_X86} ${LPS3_ISEL_CORE} ${LPS3_ISEL_SPUSPV} ${LPS3_ISEL_X86} ${LPS3_ISEL_PPCX86} ${LPS3_REC})
lps3_eval_test(rec_enc ${rec_lisp} ${rec_t}/enc.lisp)
# the tests below run the recompiled code: the build's own x86 selection
# (its cost model, the building CPU's features; tests/CMakeLists.txt), and
# so the kit's plans, searched once per build (cmake/kit.cmake), when the
# build makes them
set(rec_plans)
if(kit_plans)
    set(rec_plans ${kit_plans})
endif()
set(rec_lisp ${LPS3_CORE} ${LPS3_PPC} ${LPS3_SPU} ${LPS3_SPIRV} ${LPS3_X86_BUILD} ${LPS3_ISEL_CORE} ${LPS3_ISEL_SPUSPV} ${LPS3_ISEL_X86} ${LPS3_ISEL_PPCX86} ${rec_plans} ${LPS3_REC})
lps3_lower_run(rec_diff rec_diff ${rec_lisp} ${rec_t}/diff.lisp)

# the real disc (tests/sys/ps3/loader/tests.cmake's LPS3_TEST_DISC), compiled,
# interpreted and recompiled: both runs must end alike
add_test(NAME rec_disc
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DPREFIX=${LPS3_PREFIX} ${LPS3_CC_ARG}
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/disc
        "-DDISC=${LPS3_TEST_DISC}"
        "-DINPUT=${LPS3_CORE};${LPS3_LIB};${LPS3_PPC};${LPS3_SPU};${LPS3_SPIRV};${LPS3_X86_BUILD};${LPS3_RSX};${LPS3_LV2};${LPS3_LOADER};${LPS3_ISEL_CORE};${LPS3_ISEL_SPUSPV};${LPS3_ISEL_X86};${LPS3_ISEL_PPCX86};${rec_plans};${LPS3_REC};${rec_t}/disc.lisp"
        -P ${rec_t}/disc.cmake)
set_tests_properties(rec_disc PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " TIMEOUT 600)

# the speed of recompiled code against the interpreter's (prints its times)
add_test(NAME rec_bench
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DPREFIX=${LPS3_PREFIX} ${LPS3_CC_ARG}
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/bench
        "-DINPUT=${rec_lisp};${rec_t}/bench.lisp" -P ${rec_t}/bench.cmake)
