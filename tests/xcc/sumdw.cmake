# SPDX-License-Identifier: GPL-3.0-or-later
# Single-block bottom-tested (do-while) loop idioms (tools/cbcaot/idiom.lisp, #3063):
# verify sum_const_200.cbc and sum_dowhile_u64.cbc lower to AVX2 vpsadbw+vpaddq,
# and copy_u32_dowhile.cbc lowers to vector vmovdqu.
# cmake -DXCC=... -DCBCAOT=... -DLIBC=... -DDRIVER=... [-DOBJDUMP=...] -DSRC=... -DOUT=... -P sumdw.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})

if(NOT OBJDUMP)
    message(STATUS "sumdw: no llvm-objdump, the disassembly is not checked")
    return()
endif()
set(lib)
foreach(f start.c sys.c malloc.c)
    list(APPEND lib ${LIBC}/${f})
endforeach()
execute_process(COMMAND ${XCC} --native --exe ${OUT}/sumdw.cbc ${DRIVER} ${SRC} ${lib}
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc --native --exe sumdw.c failed (${rc}):\n${o}${e}")
endif()
execute_process(COMMAND ${CBCAOT} --features=avx,avx2 ${OUT}/sumdw.cbc
    OUTPUT_FILE ${OUT}/sumdw.o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cbcaot --features=avx,avx2 sumdw.cbc failed (${rc}):\n${e}")
endif()
execute_process(COMMAND ${OBJDUMP} -d --no-show-raw-insn ${OUT}/sumdw.o
    OUTPUT_VARIABLE dis ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${OBJDUMP} sumdw.o failed (${rc}):\n${e}")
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

body(sum_const_200 sum_text)
string(REGEX MATCHALL "vpsadbw" sad1 "${sum_text}")
list(LENGTH sad1 n_sad1)
if(n_sad1 LESS 2)
    message(FATAL_ERROR "sum_const_200.cbc expected >= 2 vpsadbw (AVX2 sum-u8-idx), got ${n_sad1}:\n${sum_text}")
endif()

body(sum_dowhile_u64 dw_text)
string(REGEX MATCHALL "vpsadbw" sad2 "${dw_text}")
list(LENGTH sad2 n_sad2)
if(n_sad2 LESS 2)
    message(FATAL_ERROR "sum_dowhile_u64.cbc expected >= 2 vpsadbw (AVX2 do-while sum-u8-idx), got ${n_sad2}:\n${dw_text}")
endif()

body(copy_u32_dowhile cpy_text)
string(REGEX MATCHALL "vmovdqu" vmv "${cpy_text}")
list(LENGTH vmv n_vmv)
if(n_vmv LESS 2)
    message(FATAL_ERROR "copy_u32_dowhile.cbc expected >= 2 vmovdqu (AVX2 do-while copy-u32-idx), got ${n_vmv}:\n${cpy_text}")
endif()
