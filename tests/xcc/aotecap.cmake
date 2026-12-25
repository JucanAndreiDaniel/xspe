# SPDX-License-Identifier: GPL-3.0-or-later
# Per-function extra GPR alias expansion (src/rec/aot.lisp, tools/cbcaot/fpreg.lisp, #964):
# loop11_pure.cbc (11 live integers, no calls) borrows extra scratch slots %rsi and %rdx on x86-64;
# without per-function ecap expansion (base cap 4), %rsi and %rdx are never pinned in loop11_pure.cbc.
# cmake -DXCC=... -DCBCAOT=... -DLIBC=... -DDRIVER=... [-DOBJDUMP=...] -DSRC=... -DOUT=... -P aotecap.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})

if(NOT OBJDUMP)
    message(STATUS "aotecap: no llvm-objdump, the disassembly is not checked")
    return()
endif()
set(lib)
foreach(f start.c sys.c malloc.c)
    list(APPEND lib ${LIBC}/${f})
endforeach()
execute_process(COMMAND ${XCC} --native --exe ${OUT}/aotecap.cbc ${DRIVER} ${SRC} ${lib}
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc --native --exe aotecap.c failed (${rc}):\n${o}${e}")
endif()
execute_process(COMMAND ${CBCAOT} ${OUT}/aotecap.cbc
    OUTPUT_FILE ${OUT}/aotecap.o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cbcaot aotecap.cbc failed (${rc}):\n${e}")
endif()
execute_process(COMMAND ${OBJDUMP} -d --no-show-raw-insn ${OUT}/aotecap.o
    OUTPUT_VARIABLE dis ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${OBJDUMP} aotecap.o failed (${rc}):\n${e}")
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

body(loop11_pure text)
string(REGEX MATCHALL "%[re]?si([^a-z0-9_]|$)" rsi_uses "${text}")
list(LENGTH rsi_uses n_rsi)
if(n_rsi LESS 1)
    message(FATAL_ERROR "loop11_pure.cbc did not borrow extra alias %rsi (found ${n_rsi} uses):\n${text}")
endif()
string(REGEX MATCHALL "%[re]?dx([^a-z0-9_]|$)" rdx_uses "${text}")
list(LENGTH rdx_uses n_rdx)
if(n_rdx LESS 1)
    message(FATAL_ERROR "loop11_pure.cbc did not borrow extra alias %rdx (found ${n_rdx} uses):\n${text}")
endif()
