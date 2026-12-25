# SPDX-License-Identifier: GPL-3.0-or-later
# Recolour 2-address RMW/copy affinity (tools/cbcaot/recolour.lisp) and bottom-tested loop
# LICM/IV optimisation (tools/xcc/src/opt.lisp, #3063):
# verify fnv_crc_const.cbc hoists the 64-bit FNV prime (0x100000001b3) out of the loop and
# executes both the FNV xor->imul and CRC shr->xor in place without 3-instruction copy triples.
# cmake -DXCC=... -DCBCAOT=... -DLIBC=... -DDRIVER=... [-DOBJDUMP=...] -DSRC=... -DOUT=... -P recolaff.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})

if(NOT OBJDUMP)
    message(STATUS "recolaff: no llvm-objdump, the disassembly is not checked")
    return()
endif()
set(lib)
foreach(f start.c sys.c malloc.c)
    list(APPEND lib ${LIBC}/${f})
endforeach()
execute_process(COMMAND ${XCC} --native --exe ${OUT}/recolaff.cbc ${DRIVER} ${SRC} ${lib}
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc --native --exe recolaff.c failed (${rc}):\n${o}${e}")
endif()
execute_process(COMMAND ${CBCAOT} ${OUT}/recolaff.cbc
    OUTPUT_FILE ${OUT}/recolaff.o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cbcaot recolaff.cbc failed (${rc}):\n${e}")
endif()
execute_process(COMMAND ${OBJDUMP} -d --no-show-raw-insn ${OUT}/recolaff.o
    OUTPUT_VARIABLE dis ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${OBJDUMP} recolaff.o failed (${rc}):\n${e}")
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

body(fnv_crc_const text)
# 64-bit FNV prime hoisted before the loop (movabs appears once, before the first xor/imul pair)
string(REGEX MATCHALL "movabsq[ \t]+\\$0x100000001b3," primes "${text}")
list(LENGTH primes n_primes)
if(NOT n_primes EQUAL 1)
    message(FATAL_ERROR "fnv_crc_const.cbc expected 1 hoisted movabsq $0x100000001b3, got ${n_primes}:\n${text}")
endif()
# In-place FNV xorq + imulq on the same accumulator register with no intervening movq
string(REGEX MATCH "xorq[ \t]+(%[a-z0-9]+),[ \t]*(%[a-z0-9]+)\n[ \t]*[0-9a-f]+:[ \t]*imulq[ \t]+%[a-z0-9]+,[ \t]*(%[a-z0-9]+)" fnv_match "${text}")
if(NOT fnv_match OR NOT CMAKE_MATCH_2 STREQUAL CMAKE_MATCH_3)
    message(FATAL_ERROR "fnv_crc_const.cbc did not keep FNV xorq+imulq in-place on one register:\n${text}")
endif()
# In-place CRC shrl $0x8 + xorl (base,idx,4) on the same 32-bit CRC register with no intervening movq
string(REGEX MATCH "shrl[ \t]+\\$0x8,[ \t]*(%[a-z0-9]+)\n[ \t]*[0-9a-f]+:[ \t]*xorl[ \t]+\\([^)\n]+\\),[ \t]*(%[a-z0-9]+)" crc_match "${text}")
if(NOT crc_match OR NOT CMAKE_MATCH_1 STREQUAL CMAKE_MATCH_2)
    message(FATAL_ERROR "fnv_crc_const.cbc did not keep CRC shrl+xorl in-place on one register:\n${text}")
endif()

# Bottom-tested constant-entry byte sum must pointer-strength-reduce (no movslq inside loop)
body(sum_const_bytes sum_text)
if(sum_text MATCHES "movslq")
    message(FATAL_ERROR "sum_const_bytes.cbc still emits movslq instead of pointer IV:\n${sum_text}")
endif()
