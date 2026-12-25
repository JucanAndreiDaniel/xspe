# SPDX-License-Identifier: GPL-3.0-or-later
# Cross-unit shared-IR inlining and function-pointer clone specialisation test (tools/xcc/src/optinl.lisp):
#   1. Verifies call_mix inlines xunit_mix across translation units (no call to xunit_mix).
#   2. Verifies call_kept respects __attribute__((noinline)) on xunit_kept.
#   3. Verifies call_apply calls a specialised clone of xunit_apply (with add_ten devirtualised and inlined).
#   4. Compiles and runs both -O0 and -O2 executables and checks identical output ("25 18 32 65").
cmake_minimum_required(VERSION 3.28)
file(MAKE_DIRECTORY "${OUT}")

execute_process(COMMAND "${XCC}" -O2 --bitcode "${SRC_A}" "${SRC_B}"
    OUTPUT_VARIABLE bc ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -O2 --bitcode failed (rc=${rc}):\n${err}")
endif()

string(REGEX MATCHALL "\n[a-z_0-9]+:\n[0-9a-f]+ " heads "\n${bc}")
foreach(h ${heads})
    string(REGEX MATCH "([a-z_0-9]+):\n([0-9a-f]+)" m "${h}")
    set(at_${CMAKE_MATCH_1} ${CMAKE_MATCH_2})
endforeach()
foreach(f xunit_mix xunit_kept xunit_apply call_mix call_kept call_apply)
    if(NOT at_${f})
        message(FATAL_ERROR "function ${f} missing from bitcode listing")
    endif()
endforeach()

string(REGEX MATCH "\ncall_mix:\n[^:]*" mix_body "\n${bc}")
if(mix_body MATCHES "call ${at_xunit_mix}")
    message(FATAL_ERROR "call_mix still calls xunit_mix (${at_xunit_mix}) across units:\n${mix_body}")
endif()

string(REGEX MATCH "\ncall_kept:\n[^:]*" kept_body "\n${bc}")
if(NOT kept_body MATCHES "(call|tail) ${at_xunit_kept}")
    message(FATAL_ERROR "call_kept lost call/tail to noinline xunit_kept (${at_xunit_kept}):\n${kept_body}")
endif()

string(REGEX MATCH "\ncall_apply:\n[^:]*" apply_body "\n${bc}")
if(apply_body MATCHES "(call|tail) ${at_xunit_apply}")
    message(FATAL_ERROR "call_apply still calls unspecialised xunit_apply (${at_xunit_apply}):\n${apply_body}")
endif()
if(NOT apply_body MATCHES "(call|tail) ([0-9a-f]+)")
    message(FATAL_ERROR "call_apply has no call/tail to specialised clone:\n${apply_body}")
endif()
set(clone_addr "${CMAKE_MATCH_2}")
string(REGEX MATCH "\n${clone_addr} .*" clone_tail "\n${bc}")
if(NOT clone_tail)
    message(FATAL_ERROR "specialised clone at ${clone_addr} not found in bitcode listing")
endif()
string(REGEX MATCH "\n${clone_addr} [^\n]*(\n[0-9a-f]+ [^\n]*)*" clone_body "${clone_tail}")
if(clone_body MATCHES "callr ")
    message(FATAL_ERROR "specialised clone at ${clone_addr} still contains indirect callr:\n${clone_body}")
endif()

set(prog_o0 "${OUT}/xunit_o0")
set(prog_o2 "${OUT}/xunit_o2")

execute_process(COMMAND "${XCC}" -O0 -o "${prog_o0}" "${SRC_A}" "${SRC_B}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -O0 -o failed (rc=${rc}):\n${o}${e}")
endif()

execute_process(COMMAND "${XCC}" -O2 -o "${prog_o2}" "${SRC_A}" "${SRC_B}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -O2 -o failed (rc=${rc}):\n${o}${e}")
endif()

execute_process(COMMAND "${prog_o0}" OUTPUT_VARIABLE out0 ERROR_VARIABLE e0 RESULT_VARIABLE rc0 TIMEOUT 30)
execute_process(COMMAND "${prog_o2}" OUTPUT_VARIABLE out2 ERROR_VARIABLE e2 RESULT_VARIABLE rc2 TIMEOUT 30)
string(STRIP "${out0}" out0)
string(STRIP "${out2}" out2)
if(NOT rc0 EQUAL 0 OR NOT rc2 EQUAL 0)
    message(FATAL_ERROR "run failed (rc0=${rc0} rc2=${rc2}):\n${e0}${e2}")
endif()
if(NOT out0 STREQUAL "25 18 32 65 130" OR NOT out2 STREQUAL "25 18 32 65 130")
    message(FATAL_ERROR "unexpected output (O0='${out0}', O2='${out2}')")
endif()
message(STATUS "xcc_ir_inline_xunit PASS: ${out2} (clone at ${clone_addr})")
