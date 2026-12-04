# SPDX-License-Identifier: GPL-3.0-or-later
# The PPU recompiler (src/rec): emitters against their isel plans, and
# recompiled runs (the C ctil emits, whose blocks are real x86-64) against
# golden output (under XSPE_ECL_ORACLE also against ECL, which interprets).
# Only for a build whose CPU host has a recompiler (XSPE_REC, docs/isa.md)
# and whose guest is the PPU (the Vita's recompiler build has the AArch32
# guest's glue in XSPE_REC, which these tests do not load).
# The VR4300 recompiled onto IA-32 (src/rec/mipsi386*.lisp) against its interpreter, in any build: lowered
# to C with -m32 -march=i486 where the compiler can (XSPE_HAVE_I486, tests/CMakeLists.txt), so the blocks
# are i486 code; the machine's part is tests/rec/vrn64.lisp's
if(XSPE_HAVE_I486)
    xspe_mips_files(rec_vr vr4300 ON)
    i386_files(rec_vr_i386 i486 ${PROJECT_SOURCE_DIR}/tests/isa/i386/feat0.lisp)
    set(rec_vr_lisp ${XSPE_CORE} ${rec_vr} ${CMAKE_CURRENT_LIST_DIR}/vrn64.lisp ${rec_vr_i386}
        ${PROJECT_SOURCE_DIR}/src/isa/i386/cost/i486.lisp ${PROJECT_SOURCE_DIR}/src/isa/i386/cost.lisp
        ${XSPE_ISEL_CORE} ${XSPE_ISEL_I386} ${XSPE_ISEL_MIPSI386})
    foreach(f package regmap mipsi386m hosts emit vec space gen block mipsi386)
        list(APPEND rec_vr_lisp ${PROJECT_SOURCE_DIR}/src/rec/${f}.lisp)
    endforeach()
    string(REPLACE ";" "\\;" rec_vr_cc "-DCC=${CMAKE_C_COMPILER};-m32;-march=i486")
    add_test(NAME rec_vr4300_i486
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DPREFIX=${XSPE_PREFIX} ${rec_vr_cc}
            -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/lower
            "-DINPUT=${rec_vr_lisp};${CMAKE_CURRENT_LIST_DIR}/vrdiff.lisp" -DNAME=rec_vr4300_i486
            -DEXPECTED=${XSPE_GOLDEN_DIR}/rec_vr4300_i486.out -P ${PROJECT_SOURCE_DIR}/tests/lowcmp.cmake)
    set_tests_properties(rec_vr4300_i486 PROPERTIES LABELS golden)
endif()

if(NOT XSPE_REC OR NOT "ppc" IN_LIST XSPE_GUESTS)
    return()
endif()
set(rec_t ${CMAKE_CURRENT_LIST_DIR})
set(rec_lisp ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${XSPE_ISEL_PPCX86} ${XSPE_ISEL_SPUX86} ${isel_ppu_plans} ${XSPE_REC})
xspe_eval_test(rec_enc ${rec_lisp} ${rec_t}/enc.lisp)
# the tests below run the recompiled code: the build's own x86 selection
# (its cost model, the building CPU's features; tests/CMakeLists.txt), and
# so the kit's plans, searched once per build (cmake/kit.cmake), when the
# build makes them
set(rec_plans)
if(kit_plans)
    set(rec_plans ${kit_plans})
endif()
set(rec_lisp ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86_BUILD} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${XSPE_ISEL_PPCX86} ${XSPE_ISEL_SPUX86} ${rec_plans} ${XSPE_REC})
xspe_lower_run(rec_diff rec_diff ${rec_lisp} ${rec_t}/diff.lisp)
# four host threads run one program's blocks at once, translating them as they meet them
xspe_lower_run(rec_threads rec_threads ${rec_lisp} ${rec_t}/threads.lisp ${rec_t}/threads.h ${rec_t}/threads.c)
# 128-bit operands and a declared space in recompiled code: every SPU instruction isel covers on the
# x86-64 table, emitted from its plan and run against the interpreter (the recompiler's core with the
# test's own SPU glue: the build's PowerPC pair is not in it)
set(rec_core ${PROJECT_SOURCE_DIR}/src/rec)
set(rec_spu ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86} ${rec_core}/package.lisp ${rec_core}/regmap.lisp
    ${rec_t}/spuvecm.lisp ${rec_core}/hosts.lisp ${rec_core}/emit.lisp ${rec_core}/vec.lisp ${rec_core}/space.lisp
    ${rec_core}/gen.lisp ${rec_core}/guest.lisp ${rec_t}/spuglue.lisp)
xspe_lower_run(rec_spuvec rec_spuvec ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86_BUILD} ${rec_spu} ${rec_t}/spuvec.lisp)
# the same emitters' bytes decoded and compared with their plans' forms
# the same on the single-precision instructions alone, in an hle build (no FPSCR flags): fm, fa and fs
# and fma on random states and on every pair of edge lanes, with squares and a result over an operand
xspe_lower_run(rec_spuvecf rec_spuvecf ${XSPE_CORE} ${CMAKE_CURRENT_LIST_DIR}/../isa/spu/hlebuild.lisp ${XSPE_SPU}
    ${XSPE_X86_BUILD} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86} ${rec_t}/spufloat.lisp
    ${rec_core}/package.lisp ${rec_core}/regmap.lisp ${rec_t}/spuvecm.lisp ${rec_core}/hosts.lisp
    ${rec_core}/emit.lisp ${rec_core}/vec.lisp ${rec_core}/space.lisp ${rec_core}/gen.lisp ${rec_core}/guest.lisp
    ${rec_t}/spuglue.lisp ${rec_t}/spuvec.lisp)
xspe_eval_test(rec_spuenc ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${rec_spu} ${rec_t}/spuenc.lisp)
# a full constant pool stops the run with its counts
xspe_eval_test(rec_poolfull ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${rec_core}/package.lisp
    ${rec_core}/regmap.lisp ${rec_t}/spuvecm.lisp ${rec_core}/hosts.lisp ${rec_core}/emit.lisp ${rec_core}/vec.lisp
    ${rec_core}/space.lisp ${rec_t}/poolfull.lisp)
xspe_eval_test(rec_poolreads ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${rec_core}/package.lisp
    ${rec_core}/regmap.lisp ${rec_t}/spuvecm.lisp ${rec_core}/hosts.lisp ${rec_core}/emit.lisp ${rec_core}/vec.lisp
    ${rec_core}/space.lisp ${rec_t}/poolreads.lisp)
# a covered instruction the map cannot hold says so, with the numbers
xspe_eval_test(rec_unfit ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${rec_core}/package.lisp
    ${rec_core}/regmap.lisp ${rec_t}/unfitm.lisp ${rec_core}/hosts.lisp ${rec_core}/emit.lisp ${rec_core}/vec.lisp
    ${rec_core}/space.lisp ${rec_core}/gen.lisp ${rec_t}/unfit.lisp)
# which operands of a form may be read from the pool
xspe_eval_test(rec_poolops ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${rec_core}/package.lisp
    ${rec_core}/regmap.lisp ${rec_t}/spuvecm.lisp ${rec_core}/hosts.lisp ${rec_core}/emit.lisp ${rec_core}/vec.lisp
    ${rec_core}/space.lisp ${rec_core}/gen.lisp ${rec_t}/poolops.lisp)
# a second guest's map that differs in a shared role: refused, both said
xspe_eval_test(rec_regmapmix ${rec_lisp} ${rec_t}/regmapmix.lisp)
# the vector scratch, all sixteen XMM registers, shared by the build's guests
xspe_eval_test(rec_regmapvec ${rec_lisp} ${rec_t}/regmapvec.lisp)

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
        "-DINPUT=${XSPE_CORE};${XSPE_LIB};${XSPE_PPC};${XSPE_SPU};${XSPE_SPIRV};${XSPE_X86_BUILD};${XSPE_RSX};${XSPE_LV2};${XSPE_LOADER};${XSPE_ISEL_CORE};${XSPE_ISEL_SPV};${XSPE_ISEL_SPUSPV};${XSPE_ISEL_X86};${XSPE_ISEL_PPCX86};${XSPE_ISEL_SPUX86};${rec_plans};${XSPE_REC};${rec_t}/disc.lisp"
        -P ${rec_t}/disc.cmake
    DEPENDS ctil USES_TERMINAL VERBATIM)
endif()

# the speed of recompiled code against the interpreter's (prints its times)
add_test(NAME rec_bench
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DPREFIX=${XSPE_PREFIX} ${XSPE_CC_ARG}
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/bench
        "-DINPUT=${rec_lisp};${rec_t}/bench.lisp" -P ${rec_t}/bench.cmake)

# blocks of code in a guest's own memory (lcode.lisp), found by content, on
# SPU local stores: jobs loaded over each other, writes told and not told
xspe_lower_run(rec_lcode rec_lcode ${rec_lisp} ${rec_t}/lcode.lisp)
# the same table found, filled and written by four host threads at once
xspe_lower_run(rec_lcode_threads rec_lcode_threads ${rec_lisp} ${rec_t}/lcodethreads.lisp ${rec_t}/threads.h ${rec_t}/threads.c)
# fewer instances in the table than the machine runs: refused, both counts said
xspe_eval_test(rec_lcodemach ${rec_lisp} ${rec_t}/lcodemach.lisp)
# each SPU instruction's price on the CPU host and on the GPU, and programs
# priced whole at a job chain's parallelism (place.lisp)
xspe_eval_test(rec_place ${rec_lisp} ${rec_t}/place.lisp)
# the SPU recompiled (spux86.lisp) against interpreted: every slot of the
# state after each program, and each block in lockstep
xspe_lower_run(rec_spudiff rec_spudiff ${rec_lisp} ${rec_t}/spudiff.lisp)
# four SPUs' blocks run, translated and found by content on four host threads at once
xspe_lower_run(rec_sputhreads rec_sputhreads ${rec_lisp} ${rec_t}/sputhreads.lisp ${rec_t}/threads.h ${rec_t}/threads.c)
