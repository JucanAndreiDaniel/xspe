# SPDX-License-Identifier: GPL-3.0-or-later
# The 6502 family (src/isa/m6502): semantics on sample values per model,
# a program assembled and run by every model, and the models against Tom Harte's SingleStepTests ([SST65X02],
# [SST65816]), sampled, every bus cycle compared, evaluated and lowered.
set(m6502_t ${CMAKE_CURRENT_LIST_DIR})
set(m6502_all mos6502 mos6507 mos6510 mos8500 mos8502 rp2a03 rp2a07 w65c02s r65c02 sy65c02 g65sc02 w65c816)
xspe_m6502_files(m6502_sem_l "${m6502_all}" ON)
xspe_eval_test(m6502_sem ${XSPE_CORE} ${m6502_sem_l} ${m6502_t}/sem.lisp ${m6502_t}/run.lisp)
xspe_eval_test(m6502_sys ${XSPE_CORE} ${m6502_sem_l} ${m6502_t}/sys.lisp)
# the run-time encoders (enc.lisp) against the opcode table, evaluated and lowered
xspe_eval_test(m6502_enc ${XSPE_CORE} ${m6502_sem_l} ${m6502_t}/enc.lisp ${m6502_t}/run.lisp)
xspe_lower_test(m6502_enc ${XSPE_CORE} ${m6502_sem_l} ${m6502_t}/enc.lisp)
# the cycle facts (cost.lisp) against the interpreter, every opcode of every model
xspe_eval_test(m6502_cycles ${XSPE_CORE} ${m6502_sem_l} ${m6502_t}/cycles.lisp ${m6502_t}/run.lisp)
# one program assembled for every model (asm.lisp), run, evaluated and lowered
xspe_eval_test(m6502_prog ${XSPE_CORE} ${m6502_sem_l} ${m6502_t}/prog.lisp ${m6502_t}/run.lisp)
xspe_lower_test(m6502_prog ${XSPE_CORE} ${m6502_sem_l} ${m6502_t}/prog.lisp)

# SingleStepTests (XSPE_M6502_SST, cmake/deps.cmake): a set of the
# checkout, the model it runs on, the file suffix, the registers. 4 cases
# of each opcode, every 97th of its 10000: the full sets (1.8 GB of JSON)
# stay out of ctest. The data is a test input (tests/input.cmake):
# XSPE_M6502_SST=ON fetches it into XSPE_SST65X02_DIR, or the variable names
# a checkout; empty leaves the tests out, a checkout without a set stops
# configure.
include(${PROJECT_SOURCE_DIR}/tests/input.cmake)
xspe_test_input(XSPE_SST65X02_DIR PATH "a SingleStepTests/65x02 checkout (XSPE_M6502_SST=ON fetches it)"
    m6502_sst_6502 m6502_sst_nes6502 m6502_sst_wdc65c02 m6502_sst_rockwell65c02 m6502_sst_synertek65c02)
set(m6502_sst_sets
    "6502|mos6502|.json|pc,s,a,x,y,p"
    "nes6502|rp2a03|.json|pc,s,a,x,y,p"
    "wdc65c02|w65c02s|.json|pc,s,a,x,y,p"
    "rockwell65c02|r65c02|.json|pc,s,a,x,y,p"
    "synertek65c02|sy65c02|.json|pc,s,a,x,y,p")
foreach(s ${m6502_sst_sets})
    if(NOT XSPE_SST65X02_DIR_GIVEN)
        break()
    endif()
    string(REPLACE "|" ";" s "${s}")
    list(GET s 0 set)
    list(GET s 1 model)
    list(GET s 2 suffix)
    list(GET s 3 regs)
    set(dir ${XSPE_SST65X02_DIR}/${set}/v1)
    if(NOT EXISTS ${dir}/a9${suffix})
        message(FATAL_ERROR "XSPE_SST65X02_DIR=${XSPE_SST65X02_DIR} has no ${set}/v1 (the m6502_sst_${set} tests need it)")
    endif()
    set(cases ${CMAKE_CURRENT_BINARY_DIR}/m6502/sst_${set}.lisp)
    add_test(NAME m6502_sst_${set}_cases
        COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} -DSST=${m6502_t}/sst.c -DDIR=${dir}
            -DSUFFIX=${suffix} -DREGS=${regs} -DN=4 -DSTRIDE=97 -DNAME=${set} -DOUT=${cases}
            -P ${m6502_t}/sstcases.cmake)
    set_tests_properties(m6502_sst_${set}_cases PROPERTIES FIXTURES_SETUP m6502_sst_${set})
    xspe_m6502_files(l ${model} ON)
    xspe_eval_test(m6502_sst_${set} ${XSPE_CORE} ${l} ${cases} ${m6502_t}/sstdiff.lisp ${m6502_t}/run.lisp)
    xspe_lower_test(m6502_sst_${set} ${XSPE_CORE} ${l} ${cases} ${m6502_t}/sstdiff.lisp)
    set_tests_properties(m6502_sst_${set} lower_m6502_sst_${set} PROPERTIES FIXTURES_REQUIRED m6502_sst_${set})
endforeach()

xspe_test_input(XSPE_SST65816_DIR PATH "a SingleStepTests/65816 checkout (XSPE_M6502_SST=ON fetches it)"
    m6502_sst_65816e m6502_sst_65816n)
set(m6502_sst816_sets
    "65816e|w65c816|.e.json|pc,s,a,x,y,p,dbr,d,pbr,e"
    "65816n|w65c816|.n.json|pc,s,a,x,y,p,dbr,d,pbr,e")
foreach(s ${m6502_sst816_sets})
    if(NOT XSPE_SST65816_DIR_GIVEN)
        break()
    endif()
    string(REPLACE "|" ";" s "${s}")
    list(GET s 0 set)
    list(GET s 1 model)
    list(GET s 2 suffix)
    list(GET s 3 regs)
    set(dir ${XSPE_SST65816_DIR}/v1)
    if(NOT EXISTS ${dir}/a9${suffix})
        message(FATAL_ERROR "XSPE_SST65816_DIR=${XSPE_SST65816_DIR} has no v1/a9${suffix} (the m6502_sst_${set} tests need it)")
    endif()
    set(cases ${CMAKE_CURRENT_BINARY_DIR}/m6502/sst_${set}.lisp)
    add_test(NAME m6502_sst_${set}_cases
        COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} -DSST=${m6502_t}/sst.c -DDIR=${dir}
            -DSUFFIX=${suffix} -DREGS=${regs} -DN=4 -DSTRIDE=97 -DNAME=${set} -DOUT=${cases}
            -P ${m6502_t}/sstcases.cmake)
    set_tests_properties(m6502_sst_${set}_cases PROPERTIES FIXTURES_SETUP m6502_sst_${set})
    xspe_m6502_files(l ${model} ON)
    xspe_eval_test(m6502_sst_${set} ${XSPE_CORE} ${l} ${cases} ${m6502_t}/sstdiff.lisp ${m6502_t}/run.lisp)
    xspe_lower_test(m6502_sst_${set} ${XSPE_CORE} ${l} ${cases} ${m6502_t}/sstdiff.lisp)
    set_tests_properties(m6502_sst_${set} lower_m6502_sst_${set} PROPERTIES FIXTURES_REQUIRED m6502_sst_${set})
endforeach()
