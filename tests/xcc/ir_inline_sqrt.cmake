# SPDX-License-Identifier: GPL-3.0-or-later
# Shared-IR libc sqrt inlining test (tools/xcc/src/optinl.lisp):
#   1. Verifies norm3 and sqrt_abs inline sqrt (and fabs) to direct fsqrt64 with no call/hcall in --bitcode.
#   2. Verifies sqrt_gen inlines sqrt (no call to sqrt) while preserving EDOM + NaN semantics on negative input.
#   3. Runs -O0 and -O2 executables and checks identical output ("13000 5000 4000 1 1").
cmake_minimum_required(VERSION 3.28)
file(MAKE_DIRECTORY "${OUT}")

set(libc_srcs "${LIBC}/start.c" "${LIBC}/sys.c" "${LIBC}/malloc.c")

execute_process(COMMAND "${XCC}" -O2 --native --bitcode "${SRC}" ${libc_srcs}
    OUTPUT_VARIABLE bc ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -O2 --native --bitcode failed (rc=${rc}):\n${err}")
endif()

string(REGEX MATCH "\nnorm3:\n[^:]*" norm3_body "\n${bc}")
if(NOT norm3_body)
    message(FATAL_ERROR "norm3 not found in bitcode listing")
endif()
if(NOT norm3_body MATCHES "fsqrt64")
    message(FATAL_ERROR "expected fsqrt64 in norm3 after IR inline of sqrt:\n${norm3_body}")
endif()
if(norm3_body MATCHES "(call |hcall )")
    message(FATAL_ERROR "expected zero call/hcall in norm3 after IR inline of sqrt:\n${norm3_body}")
endif()

string(REGEX MATCH "\nsqrt_abs:\n[^:]*" abs_body "\n${bc}")
if(NOT abs_body)
    message(FATAL_ERROR "sqrt_abs not found in bitcode listing")
endif()
if(NOT abs_body MATCHES "fsqrt64")
    message(FATAL_ERROR "expected fsqrt64 in sqrt_abs after IR inline of fabs+sqrt:\n${abs_body}")
endif()
if(abs_body MATCHES "(call |hcall )")
    message(FATAL_ERROR "expected zero call/hcall in sqrt_abs after IR inline of fabs+sqrt:\n${abs_body}")
endif()

string(REGEX MATCH "\nsqrt_gen:\n[^:]*" gen_body "\n${bc}")
if(NOT gen_body)
    message(FATAL_ERROR "sqrt_gen not found in bitcode listing")
endif()
if(NOT gen_body MATCHES "fsqrt64")
    message(FATAL_ERROR "expected fsqrt64 in sqrt_gen after IR inline of sqrt:\n${gen_body}")
endif()
if(gen_body MATCHES "  call ")
    message(FATAL_ERROR "expected sqrt_gen to inline sqrt with no direct call:\n${gen_body}")
endif()

set(prog_o0 "${OUT}/sqrt_o0")
set(prog_o2 "${OUT}/sqrt_o2")

execute_process(COMMAND "${XCC}" -O0 -o "${prog_o0}" "${SRC}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -O0 -o failed (rc=${rc}):\n${o}${e}")
endif()

execute_process(COMMAND "${XCC}" -O2 -o "${prog_o2}" "${SRC}"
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
if(NOT out0 STREQUAL "13000 5000 4000 1 1" OR NOT out2 STREQUAL "13000 5000 4000 1 1")
    message(FATAL_ERROR "unexpected output (O0='${out0}', O2='${out2}')")
endif()
message(STATUS "xcc_ir_inline_sqrt PASS: ${out2}")
