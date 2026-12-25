# SPDX-License-Identifier: GPL-3.0-or-later
# Shared-IR 3-way compare fold (tools/xcc/src/opt.lisp) and specialised clone function symbols
# (tools/xcc/src/optinl.lisp, lstmt.lisp): verify cmp3_s32_gt, cmp3_u64_le, and cmp3_le_form fold
# ((x > y) - (x < y)) cmp 0 to a single compare with no sub32/sub64, and count_ord__spec0 is exported
# as a static function symbol so cbcaot compiles each specialised clone as its own frame.
# cmake -DXCC=... -DSRC=<tests/xcc/cmp3way.c> -P cmp3way.cmake
cmake_minimum_required(VERSION 3.28)
execute_process(COMMAND ${XCC} --bitcode ${SRC} OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc --bitcode ${SRC} ended with ${rc}:\n${err}")
endif()

function(fn_body name out_var)
    string(FIND "${out}" "\n${name}:\n" at)
    if(at EQUAL -1)
        string(FIND "${out}" "${name}:\n" at0)
        if(NOT at0 EQUAL 0)
            message(FATAL_ERROR "no function ${name} in bitcode listing")
        endif()
        set(at 0)
    endif()
    string(SUBSTRING "${out}" ${at} -1 tail)
    string(REGEX MATCH "^(\n)?${name}:\n([0-9a-f]+ [^\n]*\n)+" body "${tail}")
    if(NOT body)
        message(FATAL_ERROR "could not extract body of ${name}")
    endif()
    set(${out_var} "${body}" PARENT_SCOPE)
endfunction()

foreach(fn cmp3_s32_gt cmp3_s32_le cmp3_u64_le cmp3_le_form)
    fn_body(${fn} b)
    if(b MATCHES " sub(32|64) ")
        message(FATAL_ERROR "${fn} did not fold 3-way compare (still contains sub32/sub64):\n${b}")
    endif()
endforeach()

if(NOT out MATCHES "static function count_ord__spec0 ")
    message(FATAL_ERROR "specialised clone symbol count_ord__spec0 missing from bitcode listing")
endif()
