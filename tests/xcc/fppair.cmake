# SPDX-License-Identifier: GPL-3.0-or-later
# AVX 2-wide packed f64 pair dataflow, redundant vunpcklpd/vmovddup elision, and 2-wide scalar-reg
# scaled RMW (tools/cbcaot/fpreg.lisp, #3063):
# verify pair_step_and_energy.cbc uses 2-wide vsubpd on the register-promoted velocity pair without
# redundant vunpcklpd in the hot inner loop, and axpy_unrolled4.cbc broadcasts dt once across 4 AXPYs.
# cmake -DXCC=... -DCBCAOT=... -DLIBC=... -DDRIVER=... [-DOBJDUMP=...] -DSRC=... -DOUT=... -P fppair.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})

if(NOT OBJDUMP)
    message(STATUS "fppair: no llvm-objdump, the disassembly is not checked")
    return()
endif()
set(lib)
foreach(f start.c sys.c malloc.c)
    list(APPEND lib ${LIBC}/${f})
endforeach()
execute_process(COMMAND ${XCC} --native --exe ${OUT}/fppair.cbc ${DRIVER} ${SRC} ${lib}
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc --native --exe fppair.c failed (${rc}):\n${o}${e}")
endif()
execute_process(COMMAND ${CBCAOT} --features=avx ${OUT}/fppair.cbc
    OUTPUT_FILE ${OUT}/fppair.o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cbcaot --features=avx fppair.cbc failed (${rc}):\n${e}")
endif()
execute_process(COMMAND ${OBJDUMP} -d --no-show-raw-insn ${OUT}/fppair.o
    OUTPUT_VARIABLE dis ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${OBJDUMP} fppair.o failed (${rc}):\n${e}")
endif()

function(body name out_var)
    string(FIND "${dis}" "<${name}.cbc>:\n" at)
    if(at EQUAL -1)
        message(FATAL_ERROR "no ${name}.cbc in the disassembly")
    endif()
    string(SUBSTRING "${dis}" ${at} -1 tail)
    string(FIND "${tail}" "\n\n" end)
    string(SUBSTRING "${tail}" 0 ${end} text)
    set(${out_var} "${text}" PARENT_SCOPE)
endfunction()

body(pair_step_and_energy text)
# Both peeled entry and inner loop body must emit 2-wide vsubpd on the velocity register pair
# (not just memory vsubpd for dx/dy): count vsubpd reg, reg, reg (no parentheses)
string(REGEX MATCHALL "vsubpd[ \t]+%xmm[0-9]+,[ \t]*%xmm[0-9]+,[ \t]*%xmm[0-9]+" reg_vsubpd "${text}")
list(LENGTH reg_vsubpd n_reg_vsubpd)
if(n_reg_vsubpd LESS 2)
    message(FATAL_ERROR "pair_step_and_energy.cbc expected >= 2 register-pair vsubpd (peel + loop), got ${n_reg_vsubpd}:\n${text}")
endif()
# Redundant vunpcklpd must be elided from the hot pair loop (at most 1 in cold energy() spill if any)
string(REGEX MATCHALL "vunpcklpd" unpcks "${text}")
list(LENGTH unpcks n_unpck)
if(n_unpck GREATER 1)
    message(FATAL_ERROR "pair_step_and_energy.cbc emitted ${n_unpck} vunpcklpd (expected <= 1):\n${text}")
endif()

body(axpy_unrolled4 axpy_text)
# 4 consecutive packed AXPYs must broadcast dt into xmm1 only once
string(REGEX MATCHALL "vmovddup" dups "${axpy_text}")
list(LENGTH dups n_dups)
if(NOT n_dups EQUAL 1)
    message(FATAL_ERROR "axpy_unrolled4.cbc expected 1 cached vmovddup across 4 AXPYs, got ${n_dups}:\n${axpy_text}")
endif()
string(REGEX MATCHALL "vmulpd" muls "${axpy_text}")
list(LENGTH muls n_muls)
if(NOT n_muls EQUAL 4)
    message(FATAL_ERROR "axpy_unrolled4.cbc expected 4 vmulpd, got ${n_muls}:\n${axpy_text}")
endif()
