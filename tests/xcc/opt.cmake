# SPDX-License-Identifier: GPL-3.0-or-later
# End-to-end correctness & code-reduction test for tools/xcc/src/opt.lisp:
#   1. Compiles tests/xcc/opt.c with xcc -O0 and xcc -O2 (default), runs both binaries,
#      and verifies bit-exact identical output (also against host CC when provided).
#   2. Verifies --bitcode word count strictly shrinks under -O2 vs -O0 on small.c.
cmake_minimum_required(VERSION 3.28)
file(MAKE_DIRECTORY "${OUT}")

set(prog_o0 "${OUT}/opt_o0")
set(prog_o2 "${OUT}/opt_o2")
set(prog_def "${OUT}/opt_def")

execute_process(COMMAND "${XCC}" -O0 -o "${prog_o0}" "${SRC}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0 OR NOT e STREQUAL "")
    message(FATAL_ERROR "xcc -O0 -o failed (rc=${rc}):\n${o}${e}")
endif()

execute_process(COMMAND "${XCC}" -O2 -o "${prog_o2}" "${SRC}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0 OR NOT e STREQUAL "")
    message(FATAL_ERROR "xcc -O2 -o failed (rc=${rc}):\n${o}${e}")
endif()

execute_process(COMMAND "${XCC}" -o "${prog_def}" "${SRC}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0 OR NOT e STREQUAL "")
    message(FATAL_ERROR "xcc (default) -o failed (rc=${rc}):\n${o}${e}")
endif()

execute_process(COMMAND "${prog_o0}" OUTPUT_VARIABLE out_o0 ERROR_VARIABLE e0 RESULT_VARIABLE rc0 TIMEOUT 30)
if(NOT rc0 EQUAL 0 OR NOT e0 STREQUAL "")
    message(FATAL_ERROR "opt_o0 failed (rc=${rc0}):\n${out_o0}${e0}")
endif()

execute_process(COMMAND "${prog_o2}" OUTPUT_VARIABLE out_o2 ERROR_VARIABLE e2 RESULT_VARIABLE rc2 TIMEOUT 30)
if(NOT rc2 EQUAL 0 OR NOT e2 STREQUAL "")
    message(FATAL_ERROR "opt_o2 failed (rc=${rc2}):\n${out_o2}${e2}")
endif()

execute_process(COMMAND "${prog_def}" OUTPUT_VARIABLE out_def ERROR_VARIABLE ed RESULT_VARIABLE rcd TIMEOUT 30)
if(NOT rcd EQUAL 0 OR NOT ed STREQUAL "")
    message(FATAL_ERROR "opt_def failed (rc=${rcd}):\n${out_def}${ed}")
endif()

if(NOT out_o0 STREQUAL out_o2)
    message(FATAL_ERROR "xcc -O0 vs -O2 output mismatch!\n  -O0: ${out_o0}\n  -O2: ${out_o2}")
endif()
if(NOT out_o2 STREQUAL out_def)
    message(FATAL_ERROR "xcc -O2 vs default output mismatch!\n  -O2: ${out_o2}\n  def: ${out_def}")
endif()

# Also cross-check against host C compiler if available
if(CC)
    set(prog_cc "${OUT}/opt_cc")
    execute_process(COMMAND "${CC}" -O2 "${SRC}" -lm -o "${prog_cc}"
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
    if(rc EQUAL 0)
        execute_process(COMMAND "${prog_cc}" OUTPUT_VARIABLE out_cc ERROR_VARIABLE ec RESULT_VARIABLE rcc TIMEOUT 30)
        if(NOT rcc EQUAL 0 OR NOT out_cc STREQUAL out_o2)
            message(FATAL_ERROR "xcc -O2 vs host CC output mismatch!\n  xcc: ${out_o2}\n   cc: ${out_cc}")
        endif()
    endif()
endif()

# Verify -O2 strictly reduces CBC word count vs -O0 on small.c
execute_process(COMMAND "${XCC}" -O0 --bitcode "${SMALL}"
    OUTPUT_VARIABLE bc0 ERROR_VARIABLE e0 RESULT_VARIABLE rc0 TIMEOUT 30)
execute_process(COMMAND "${XCC}" -O2 --bitcode "${SMALL}"
    OUTPUT_VARIABLE bc2 ERROR_VARIABLE e2 RESULT_VARIABLE rc2 TIMEOUT 30)
if(NOT rc0 EQUAL 0 OR NOT rc2 EQUAL 0)
    message(FATAL_ERROR "xcc --bitcode failed (rc0=${rc0}, rc2=${rc2})")
endif()
string(REGEX MATCHALL "\n[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] " words0 "${bc0}")
string(REGEX MATCHALL "\n[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] " words2 "${bc2}")
list(LENGTH words0 n0)
list(LENGTH words2 n2)
if(NOT n2 LESS n0)
    message(FATAL_ERROR "expected -O2 to reduce bitcode words vs -O0 (got O0=${n0}, O2=${n2})")
endif()

# Verify single-predecessor load forwarding eliminates both redundant reloads in test_dom_load_fwd_diamond
# (4 ld32 without opt-pass-dom-load-fwd -> 2 ld32 with it) while preserving reloads across stores/volatile
execute_process(COMMAND "${XCC}" -O2 --bitcode "${SRC}"
    OUTPUT_VARIABLE bc_opt ERROR_VARIABLE e_opt RESULT_VARIABLE rc_opt TIMEOUT 60)
if(NOT rc_opt EQUAL 0)
    message(FATAL_ERROR "xcc -O2 --bitcode ${SRC} failed (rc=${rc_opt}): ${e_opt}")
endif()
function(opt_fn_ld32_count name out_var)
    string(FIND "${bc_opt}" "\n${name}:\n" at)
    if(at EQUAL -1)
        message(FATAL_ERROR "missing function ${name} in opt.c bitcode")
    endif()
    string(SUBSTRING "${bc_opt}" ${at} -1 tail)
    string(REGEX MATCH "^\n${name}:\n([0-9a-f]+ [^\n]*\n)+" body "${tail}")
    if(NOT body)
        message(FATAL_ERROR "failed to extract body of ${name}")
    endif()
    string(REGEX MATCHALL " ld32 " lds "${body}")
    list(LENGTH lds cnt)
    set(${out_var} "${cnt}" PARENT_SCOPE)
endfunction()
opt_fn_ld32_count(test_dom_load_fwd_diamond ld_diam)
opt_fn_ld32_count(test_dom_load_fwd_alias ld_alias)
opt_fn_ld32_count(test_dom_load_fwd_volatile ld_vol)
opt_fn_ld32_count(test_dom_load_fwd_self_loop ld_loop)
if(NOT ld_diam EQUAL 2)
    message(FATAL_ERROR "test_dom_load_fwd_diamond expected 2 ld32 after single-pred load forwarding, got ${ld_diam}")
endif()
if(ld_alias LESS 4)
    message(FATAL_ERROR "test_dom_load_fwd_alias must keep reloads after aliasing stores (got ${ld_alias} ld32)")
endif()
if(ld_vol LESS 4)
    message(FATAL_ERROR "test_dom_load_fwd_volatile must keep volatile reloads (got ${ld_vol} ld32)")
endif()
if(ld_loop LESS 2)
    message(FATAL_ERROR "test_dom_load_fwd_self_loop must keep pre-loop and self-loop loads (got ${ld_loop} ld32)")
endif()
message(STATUS "xcc_opt PASS: -O0 == -O2 == default == host CC (${n0} -> ${n2} words on small.c; dom-load-fwd ld32=${ld_diam})")
