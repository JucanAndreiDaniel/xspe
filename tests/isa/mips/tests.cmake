# SPDX-License-Identifier: GPL-3.0-or-later
# MIPS (src/isa/mips): encodings against LLVM's and the decoder per model,
# semantics on sample values in every model, a program run by both models'
# interpreters (ctil --eval, and lowered to C), and gen/ against a fresh
# run of mipsgen.
set(mips_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(mips_enc ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/enc.lisp)
xspe_eval_test(mips_sem ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/sem.lisp)
xspe_eval_test(mips_prog ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/prog.lisp ${mips_t}/run.lisp)
xspe_lower_test(mips ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/prog.lisp)

# the R5900's own: encodings against LLVM (MIPS III) and PCSX2's decode
# tables (every instruction with semantics), semantics on sample values
xspe_eval_test(mips_eeenc ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/pcsx2.lisp ${mips_t}/eeenc.lisp)
xspe_eval_test(mips_ee ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/ee.lisp)

# the committed src/isa/mips/gen against a fresh run of the generator
if(XSPE_REGEN AND TARGET mipsgen)
    add_test(NAME mips_regen
        COMMAND ${CMAKE_COMMAND} -DMIPSGEN=$<TARGET_FILE:mipsgen> "-DARGS=${XSPE_MIPSGEN_ARGS}"
            -DOPC=${XSPE_MIPS_OPC} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/mipsgen
            -DREF=${PROJECT_SOURCE_DIR}/src/isa/mips/gen/opcodes.lisp -P ${mips_t}/regen.cmake)
endif()

# the R3000A (the PS1's CPU): MIPS I complete, against LLVM and the manuals
xspe_eval_test(mips_enc1 ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/enc1.lisp)
xspe_eval_test(mips_sem1 ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/sem1.lisp)
if(r3000a IN_LIST XSPE_MIPS_MODELS)
    # the load delay slot: evaluated and lowered
    xspe_eval_test(mips_delay ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/delay.lisp ${mips_t}/run.lisp)
    xspe_lower_test(mips_delay ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/delay.lisp)
    # coprocessor 0: exceptions, interrupts
    xspe_eval_test(mips_cop0 ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/cop0.lisp)
    # the GTE on values from [PSXSPX]
    xspe_eval_test(mips_gte ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/gte.lisp)
endif()

# The GTE and the R3000A against an independent implementation: xps1emu (the
# PS1 emulator of xpos, its core derived from psxe), whose gte.c and cpu.c
# refcases.cmake builds on the host from XSPE_XPS1EMU_DIR into the case
# generators gtediff.c (random GTE commands) and cpudiff.c (random programs
# on its interpreter). gtediff.lisp and cpudiff.lisp run the cases through
# the description and compare, evaluated and lowered. Skipped when the
# directory has no gte.c.
set(XSPE_XPS1EMU_DIR $ENV{HOME}/xpos/src/bin/xps1emu CACHE PATH
    "xps1emu's sources (gte.c, cpu.c), the reference of the tests mips_gtediff and mips_cpudiff")
if(r3000a IN_LIST XSPE_MIPS_MODELS AND EXISTS ${XSPE_XPS1EMU_DIR}/gte.c)
    foreach(t gte cpu)
        set(cases ${CMAKE_CURRENT_BINARY_DIR}/mips/${t}cases.lisp)
        if(t STREQUAL gte)
            set(srcs ${mips_t}/gtediff.c)
            set(args 2000 1)                    # cases, seed
        else()
            set(srcs ${mips_t}/cpudiff.c ${XSPE_XPS1EMU_DIR}/cpu.c ${XSPE_XPS1EMU_DIR}/gte.c)
            set(args 600 100 1)                 # programs, steps, seed
        endif()
        add_test(NAME mips_${t}diff_cases
            COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} -DXPS1EMU=${XSPE_XPS1EMU_DIR}
                "-DSRCS=${srcs}" "-DARGS=${args}" -DOUT=${cases} -P ${mips_t}/refcases.cmake)
        set_tests_properties(mips_${t}diff_cases PROPERTIES FIXTURES_SETUP mips_${t}cases)
        xspe_eval_test(mips_${t}diff ${XSPE_CORE} ${XSPE_MIPS} ${cases} ${mips_t}/${t}diff.lisp ${mips_t}/run.lisp)
        xspe_lower_test(mips_${t}diff ${XSPE_CORE} ${XSPE_MIPS} ${cases} ${mips_t}/${t}diff.lisp)
        set_tests_properties(mips_${t}diff lower_mips_${t}diff PROPERTIES FIXTURES_REQUIRED mips_${t}cases)
    endforeach()
endif()

# Real code: the boot executable of a PS1 disc (XSPE_TEST_PS1_DISC, the
# MODE2/2352 .bin of its data track; skipped when absent), extracted by
# psexe.c (only the sectors it needs), decoded word by word and run from its
# entry until its first BIOS call (disc.lisp). The golden file is
# Vib-Ribbon (Europe)'s; another disc accepts its own (XSPE_GOLDEN_DIR).
set(XSPE_TEST_PS1_DISC "/tank/ps1/Vib Ribbon (Europe) (En,Fr,De,Es,It)/Vib-Ribbon (Europe) (En,Fr,De,Es,It) (Track 1).bin"
    CACHE FILEPATH "a PS1 disc's data track (MODE2/2352 .bin) for the test mips_disc")
if(r3000a IN_LIST XSPE_MIPS_MODELS AND EXISTS "${XSPE_TEST_PS1_DISC}")
    set(mips_exe ${CMAKE_CURRENT_BINARY_DIR}/mips/exe.lisp)
    add_test(NAME mips_disc_exe
        COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} -DXPS1EMU=${mips_t} -DSRCS=${mips_t}/psexe.c
            "-DARGS=${XSPE_TEST_PS1_DISC}" -DOUT=${mips_exe} -P ${mips_t}/refcases.cmake)
    set_tests_properties(mips_disc_exe PROPERTIES FIXTURES_SETUP mips_exe)
    xspe_eval_test(mips_disc ${XSPE_CORE} ${XSPE_MIPS} ${mips_exe} ${mips_t}/disc.lisp)
    set_tests_properties(mips_disc PROPERTIES FIXTURES_REQUIRED mips_exe)
endif()
xspe_eval_test(mips_mmi ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/mmi.lisp)
xspe_eval_test(mips_fpu ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/fpu.lisp)
# eefloat.lisp (primitives and rules) against the integer implementation it replaced
xspe_eval_test(mips_eefloat ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/eeref.lisp)
xspe_eval_test(mips_vu0 ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/vu0.lisp)
# an R5900 program (MIPS III, MMI, FPU, VU0) evaluated and lowered to C
xspe_eval_test(mips_eeprog ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/eeprog.lisp ${mips_t}/run.lisp)
xspe_lower_test(mips_ee ${XSPE_CORE} ${XSPE_MIPS} ${mips_t}/eeprog.lisp)
