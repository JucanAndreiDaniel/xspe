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
string(REPLACE "\n" ";" clone_lines "${clone_tail}")
set(clone_body "")
foreach(ln ${clone_lines})
    if(ln STREQUAL "")
        continue()
    endif()
    if(NOT ln MATCHES "^[0-9a-f]+ ")
        break()
    endif()
    string(APPEND clone_body "${ln}\n")
    if(ln MATCHES " (jr r254|tail [0-9a-f]+)$")
        break()
    endif()
endforeach()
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
if(NOT out0 STREQUAL "25 18 32 65 130 21 314 12345678" OR NOT out2 STREQUAL "25 18 32 65 130 21 314 12345678")
    message(FATAL_ERROR "unexpected output (O0='${out0}', O2='${out2}')")
endif()

# Verify CBCDISP1 dispatch targets are never inlined before load-time patching
set(disp_c "${OUT}/disp_target.c")
file(WRITE "${disp_c}"
"#include <stdio.h>
#include \"dispatch.h\"
static int fast(int x) { return x + 100; }
int target(int x) { return x - 500; }
static const struct cbc_dispatch_tier tiers[1] = { { 0, (cbc_dispatch_fn_t)fast } };
CBC_DISPATCH_TIERS(desc, target, tiers, 1, 0);
int main(void) { printf(\"%d\\n\", target(10)); return 0; }
")
execute_process(COMMAND "${XCC}" -O2 -I "${INC}" --bitcode "${disp_c}"
    OUTPUT_VARIABLE dbc ERROR_VARIABLE derr RESULT_VARIABLE drc TIMEOUT 120)
if(NOT drc EQUAL 0)
    message(FATAL_ERROR "xcc -O2 --bitcode disp_target.c failed (rc=${drc}):\n${derr}")
endif()
string(REGEX MATCH "\ntarget:\n([0-9a-f]+) " dm "\n${dbc}")
set(at_target "${CMAKE_MATCH_1}")
string(REGEX MATCH "\nmain:\n[^:]*" main_body "\n${dbc}")
if(NOT at_target OR NOT main_body MATCHES "(call|tail) ${at_target}")
    message(FATAL_ERROR "CBCDISP1 target (${at_target}) was inlined into main:\n${main_body}")
endif()
if(CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux")
    set(disp_exe "${OUT}/disp_target")
    execute_process(COMMAND "${XCC}" -O2 -I "${INC}" -o "${disp_exe}" "${disp_c}"
        OUTPUT_VARIABLE do ERROR_VARIABLE de RESULT_VARIABLE drc TIMEOUT 120)
    if(NOT drc EQUAL 0)
        message(FATAL_ERROR "xcc -O2 -o disp_target failed (rc=${drc}):\n${do}${de}")
    endif()
    execute_process(COMMAND "${disp_exe}" OUTPUT_VARIABLE dout ERROR_VARIABLE derr RESULT_VARIABLE drc TIMEOUT 30)
    string(STRIP "${dout}" dout)
    if(NOT drc EQUAL 0 OR NOT dout STREQUAL "110")
        message(FATAL_ERROR "CBCDISP1 dispatch target returned '${dout}' (rc=${drc}), expected '110'")
    endif()
endif()

# Verify function-scope and nested-block static CBCDISP1 dispatch targets are never inlined (#5027)
set(disp_fn_c "${OUT}/disp_fn_target.c")
file(WRITE "${disp_fn_c}"
"#include <stdio.h>
#include \"dispatch.h\"
static int fast(int x) { return x + 100; }
int target(int x) { return x - 500; }
static int use(int x) {
    static const struct cbc_dispatch_tier tiers[1] = { { 0, (cbc_dispatch_fn_t)fast } };
    static CBC_DISPATCH_TIERS(desc, target, tiers, 1, 0);
    (void)desc;
    return target(x);
}
static int fast2(int x) { return x + 200; }
int target2(int x) { return x - 600; }
static int use_nested(int x) {
    if (x > 0) {
        static const struct cbc_dispatch_tier tiers2[1] = { { 0, (cbc_dispatch_fn_t)fast2 } };
        static CBC_DISPATCH_TIERS(desc2, target2, tiers2, 1, 0);
        (void)desc2;
    }
    return target2(x);
}
int main(void) { printf(\"%d %d %d\\n\", use(10), target(20), use_nested(30)); return 0; }
")
execute_process(COMMAND "${XCC}" -O2 -I "${INC}" --bitcode "${disp_fn_c}"
    OUTPUT_VARIABLE dfbc ERROR_VARIABLE dferr RESULT_VARIABLE dfrc TIMEOUT 120)
if(NOT dfrc EQUAL 0)
    message(FATAL_ERROR "xcc -O2 --bitcode disp_fn_target.c failed (rc=${dfrc}):\n${dferr}")
endif()
string(REGEX MATCH "\ntarget:\n([0-9a-f]+) " dfm "\n${dfbc}")
set(at_fn_target "${CMAKE_MATCH_1}")
string(REGEX MATCH "\ntarget2:\n([0-9a-f]+) " dfm2 "\n${dfbc}")
set(at_fn_target2 "${CMAKE_MATCH_1}")
string(REGEX MATCH "\nmain:\n[^:]*" fn_main_body "\n${dfbc}")
if(NOT at_fn_target OR NOT fn_main_body MATCHES "(call|tail) ${at_fn_target}")
    message(FATAL_ERROR "Function-scope CBCDISP1 target (${at_fn_target}) was inlined into main:\n${fn_main_body}")
endif()
if(NOT at_fn_target2 OR NOT fn_main_body MATCHES "(call|tail) ${at_fn_target2}")
    message(FATAL_ERROR "Nested-block CBCDISP1 target2 (${at_fn_target2}) was inlined into main:\n${fn_main_body}")
endif()
if(CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux")
    set(disp_fn_o0 "${OUT}/disp_fn_o0")
    set(disp_fn_o2 "${OUT}/disp_fn_o2")
    execute_process(COMMAND "${XCC}" -O0 -I "${INC}" -o "${disp_fn_o0}" "${disp_fn_c}"
        OUTPUT_VARIABLE dfo0 ERROR_VARIABLE dfe0 RESULT_VARIABLE dfr0 TIMEOUT 120)
    execute_process(COMMAND "${XCC}" -O2 -I "${INC}" -o "${disp_fn_o2}" "${disp_fn_c}"
        OUTPUT_VARIABLE dfo2 ERROR_VARIABLE dfe2 RESULT_VARIABLE dfr2 TIMEOUT 120)
    if(NOT dfr0 EQUAL 0 OR NOT dfr2 EQUAL 0)
        message(FATAL_ERROR "xcc disp_fn_target build failed (r0=${dfr0} r2=${dfr2}):\n${dfo0}${dfe0}${dfo2}${dfe2}")
    endif()
    execute_process(COMMAND "${disp_fn_o0}" OUTPUT_VARIABLE dfout0 ERROR_VARIABLE dferr0 RESULT_VARIABLE dfr0 TIMEOUT 30)
    execute_process(COMMAND "${disp_fn_o2}" OUTPUT_VARIABLE dfout2 ERROR_VARIABLE dferr2 RESULT_VARIABLE dfr2 TIMEOUT 30)
    string(STRIP "${dfout0}" dfout0)
    string(STRIP "${dfout2}" dfout2)
    if(NOT dfr0 EQUAL 0 OR NOT dfr2 EQUAL 0 OR NOT dfout0 STREQUAL "110 120 230" OR NOT dfout2 STREQUAL "110 120 230")
        message(FATAL_ERROR "Function-scope CBCDISP1 returned O0='${dfout0}' (rc=${dfr0}) O2='${dfout2}' (rc=${dfr2}), expected '110 120 230'")
    endif()
endif()
message(STATUS "xcc_ir_inline_xunit PASS: ${out2} (clone at ${clone_addr}, dispatch=110, fn-dispatch=110 120 230)")
