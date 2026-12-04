# SPDX-License-Identifier: GPL-3.0-or-later
# The PPU recompiler (src/rec): emitters against their isel plans, and
# recompiled runs (the C ctil emits, whose blocks are real x86-64) against
# golden output (under XSPE_ECL_ORACLE also against ECL, which interprets).
# Only for a build whose CPU host has a recompiler (XSPE_REC, docs/isa.md)
# and whose guest is the PPU (the Vita's recompiler build has the AArch32
# guest's glue in XSPE_REC, which these tests do not load).
if(NOT XSPE_REC OR NOT "ppc" IN_LIST XSPE_GUESTS)
    return()
endif()
set(rec_t ${CMAKE_CURRENT_LIST_DIR})
set(rec_lisp ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${XSPE_ISEL_PPCX86} ${isel_ppu_plans} ${XSPE_REC})
xspe_eval_test(rec_enc ${rec_lisp} ${rec_t}/enc.lisp)
# the tests below run the recompiled code: the build's own x86 selection
# (its cost model, the building CPU's features; tests/CMakeLists.txt), and
# so the kit's plans, searched once per build (cmake/kit.cmake), when the
# build makes them
set(rec_plans)
if(kit_plans)
    set(rec_plans ${kit_plans})
endif()
set(rec_lisp ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86_BUILD} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${XSPE_ISEL_PPCX86} ${rec_plans} ${XSPE_REC})
xspe_lower_run(rec_diff rec_diff ${rec_lisp} ${rec_t}/diff.lisp)
# 128-bit operands and a declared space in recompiled code: every SPU instruction isel covers on the
# x86-64 table, emitted from its plan and run against the interpreter (the recompiler's core with the
# test's own SPU glue: the build's PowerPC pair is not in it)
set(rec_core ${PROJECT_SOURCE_DIR}/src/rec)
set(rec_spu ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86} ${rec_core}/package.lisp ${rec_core}/regmap.lisp
    ${rec_t}/spuvecm.lisp ${rec_core}/hosts.lisp ${rec_core}/emit.lisp ${rec_core}/vec.lisp ${rec_core}/space.lisp
    ${rec_core}/gen.lisp ${rec_core}/guest.lisp ${rec_t}/spuglue.lisp)
xspe_lower_run(rec_spuvec rec_spuvec ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86_BUILD} ${rec_spu} ${rec_t}/spuvec.lisp)
# the same emitters' bytes decoded and compared with their plans' forms
xspe_eval_test(rec_spuenc ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${rec_spu} ${rec_t}/spuenc.lisp)
# a second guest's map that differs in a shared role: refused, both said
xspe_eval_test(rec_regmapmix ${rec_lisp} ${rec_t}/regmapmix.lisp)

# the real disc (tests/sys/ps3/loader/tests.cmake's XSPE_TEST_DISC), compiled,
# interpreted and recompiled: both runs must end alike. A game run
# (gamerun_rec_disc), not a test, so the suite runs anywhere
include(${PROJECT_SOURCE_DIR}/tests/input.cmake)
xspe_test_input(XSPE_TEST_DISC FILEPATH "a PS3 disc image the game runs gamerun_kit_disc and gamerun_rec_disc boot" gamerun_rec_disc)
if(XSPE_TEST_DISC_GIVEN)
add_custom_target(gamerun_rec_disc
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DPREFIX=${XSPE_PREFIX} ${XSPE_CC_ARG}
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/disc
        "-DDISC=${XSPE_TEST_DISC}"
        "-DINPUT=${XSPE_CORE};${XSPE_LIB};${XSPE_PPC};${XSPE_SPU};${XSPE_SPIRV};${XSPE_X86_BUILD};${XSPE_RSX};${XSPE_LV2};${XSPE_LOADER};${XSPE_ISEL_CORE};${XSPE_ISEL_SPV};${XSPE_ISEL_SPUSPV};${XSPE_ISEL_X86};${XSPE_ISEL_PPCX86};${rec_plans};${XSPE_REC};${rec_t}/disc.lisp"
        -P ${rec_t}/disc.cmake
    DEPENDS ctil USES_TERMINAL VERBATIM)
endif()

# the speed of recompiled code against the interpreter's (prints its times)
add_test(NAME rec_bench
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DPREFIX=${XSPE_PREFIX} ${XSPE_CC_ARG}
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/bench
        "-DINPUT=${rec_lisp};${rec_t}/bench.lisp" -P ${rec_t}/bench.cmake)
