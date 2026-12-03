# SPDX-License-Identifier: GPL-3.0-or-later
# x86-64: semantics on sample values and the emitter's bytes (ctil --eval, golden output).
set(x86_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(x86_sem ${XSPE_CORE} ${XSPE_X86} ${x86_t}/sem.lisp)
xspe_eval_test(x86_vec ${XSPE_CORE} ${XSPE_X86} ${x86_t}/vec.lisp)
xspe_eval_test(x86_enc ${XSPE_CORE} ${XSPE_X86} ${x86_t}/enc.lisp)
xspe_eval_test(x86_semall ${XSPE_CORE} ${XSPE_X86} ${x86_t}/semall.lisp)

# the emitter and decoder lowered to C (as the recompiler uses them)
xspe_lower_test(x86 ${XSPE_CORE} ${XSPE_X86} ${x86_t}/lower.lisp)

# the generated Lisp against its generator (the SDM's PDF and pdftotext, -DXSPE_REGEN=ON)
if(XSPE_REGEN AND TARGET sdmgen)
    add_test(NAME x86_regen
        COMMAND ${CMAKE_COMMAND} -DSDMGEN=$<TARGET_FILE:sdmgen> -DPDFTOTEXT=${XSPE_PDFTOTEXT} -DPDF=${XSPE_SDM_PDF}
            -DSHA=${XSPE_SDM_SHA256} "-DOVERRIDES=${XSPE_SDM_OVERRIDES}" -DOUT=${CMAKE_CURRENT_BINARY_DIR}/x86_regen
            -DREF=${PROJECT_SOURCE_DIR}/src/isa/x86/gen -P ${x86_t}/regen.cmake)
endif()

# the cost model the build selected (XSPE_COST_CPU), and every committed one
xspe_eval_test(x86_cost ${XSPE_CORE} ${XSPE_X86} ${x86_t}/cost.lisp)
file(GLOB x86_cost_models ${PROJECT_SOURCE_DIR}/src/isa/x86/cost/*.lisp)
list(REMOVE_ITEM x86_cost_models ${PROJECT_SOURCE_DIR}/src/isa/x86/cost/xclass.lisp)
list(SORT x86_cost_models)
xspe_eval_test(x86_costall ${XSPE_CORE} ${XSPE_X86} ${x86_cost_models} ${x86_t}/costall.lisp)
# the forms under core's generic CPU model (XSPE_COST_CPU=generic, or auto on an unknown core)
xspe_eval_test(x86_costgeneric ${XSPE_CORE} ${XSPE_X86} ${x86_t}/costgeneric.lisp)
# the costs the search remembers are dropped when a table or the model changes under them
xspe_eval_test(x86_costmemo ${XSPE_CORE} ${XSPE_X86} ${x86_t}/costmemo.lisp)

# the cost models against their generator (ucas's sources, -DXSPE_REGEN=ON -DXSPE_UCAS_DIR=...)
if(XSPE_REGEN AND TARGET costgen)
    add_test(NAME cost_regen
        COMMAND ${CMAKE_COMMAND} -DCOSTGEN=$<TARGET_FILE:costgen> "-DARGS=${XSPE_COSTGEN_ARGS}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/cost_regen -DX86=${PROJECT_SOURCE_DIR}/src/isa/x86/cost
            -DSPIRV=${PROJECT_SOURCE_DIR}/src/isa/spirv/cost -DCORE=${PROJECT_SOURCE_DIR}/src/core/cost
            -P ${x86_t}/costgen.cmake)
endif()

# The float forms against this machine's CPU (an x86-64 host only): fpdiff.c
# runs each through its C intrinsic on random operands under a random MXCSR
# (rounding control, DAZ, FTZ) and writes the results and MXCSR after;
# fpdiff.lisp runs the generated semantics on them (docs/float.md).
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(amd64|AMD64|x86_64)$")
    set(x86_fp_cases ${CMAKE_CURRENT_BINARY_DIR}/x86/fpcases.lisp)
    add_test(NAME x86_fpdiff_cases
        COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} "-DFLAGS=${XSPE_NATIVE_CFLAGS};${xspe_strict_fp}"
            -DSRC=${x86_t}/fpdiff.c "-DARGS=200;1" -DOUT=${x86_fp_cases} -P ${PROJECT_SOURCE_DIR}/tests/core/fltcases.cmake)
    set_tests_properties(x86_fpdiff_cases PROPERTIES FIXTURES_SETUP x86_fp_cases)
    xspe_eval_test(x86_fpdiff ${XSPE_CORE} ${XSPE_X86} ${x86_fp_cases} ${x86_t}/fpdiff.lisp)
    set_tests_properties(x86_fpdiff PROPERTIES FIXTURES_REQUIRED x86_fp_cases)
endif()

# the guest role's step (src/isa/x86/guest.lisp), only where x86 is a guest
if("x86" IN_LIST XSPE_GUESTS)
    xspe_eval_test(x86_step ${XSPE_CORE} ${XSPE_X86} ${x86_t}/sem.lisp ${x86_t}/step.lisp)
endif()
