# SPDX-License-Identifier: GPL-3.0-or-later
# Windows/MinGW-w64 header readiness and #4543 regression checks for xcc:
# 1. Host C compiler (GCC/Clang) reference check on winhdr.c (layout + runtime parity, as packed.cmake).
# 2. Compile winhdr.c for x86_64-win64 --os=windows, x86_64-sysv, aarch64-aapcs, and arm-aapcs.
# 3. Verify #pragma pack survives -c -> re-parse round-trip.
# 4. Verify #include_next, __has_include, __has_include_next, #pragma once, and <string.h> + local "string.h".
# 5. Verify -imacros pack isolation, full table limits, register __asm__ refusal, __vectorcall refusal,
#    live unsupported inline asm refusal, stdcall refusal off Windows, >4096 _Pragma, and _mm_sfence full fence.
# 6. Lower winhdr.c to CBC bitcode and execute check_winhdr() in the CBC interpreter.
cmake_minimum_required(VERSION 3.28)
include(${CMAKE_CURRENT_LIST_DIR}/../caches.cmake)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
set(t ${SRC}/tests/xcc)
set(bad)

# 1. Host C compiler reference check: _Static_assert layouts + runtime execution
execute_process(COMMAND ${CC} -std=c23 -DWINHDR_MAIN -O1 -w ${t}/winhdr.c -o ${OUT}/winhdr_cc
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "host cc winhdr.c failed (${rc}):\n${o}${e}\n")
else()
    execute_process(COMMAND ${OUT}/winhdr_cc OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 30)
    if(NOT rc EQUAL 0)
        string(APPEND bad "host winhdr_cc returned ${rc}:\n${o}${e}\n")
    endif()
endif()

# 2. Compile winhdr.c across x86_64-win64, x86_64-sysv, aarch64-aapcs, and arm-aapcs
execute_process(COMMAND ${XCC} -t x86_64-win64 --os=windows -c ${t}/winhdr.c -o ${OUT}/winhdr_win64.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "xcc x86_64-win64 -c winhdr.c failed (${rc}):\n${o}${e}\n")
endif()

foreach(tgt x86_64-sysv aarch64-aapcs arm-aapcs aarch64-darwin)
    execute_process(COMMAND ${XCC} -t ${tgt} -c ${t}/winhdr.c -o ${OUT}/winhdr_${tgt}.o
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
    if(NOT rc EQUAL 0)
        string(APPEND bad "xcc -t ${tgt} -c winhdr.c failed (${rc}):\n${o}${e}\n")
    endif()
endforeach()

# 3. #pragma pack -c round-trip (re-parsing the .o from -c must keep Pack1 size == 7)
execute_process(COMMAND ${XCC} -t x86_64-win64 --os=windows --bitcode -o ${OUT}/winhdr_rt.bc ${OUT}/winhdr_win64.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "xcc -c round-trip of winhdr_win64.o failed (${rc}):\n${o}${e}\n")
endif()

# 4a. #include_next, __has_include, __has_include_next, and #pragma once across two -isystem dirs
file(MAKE_DIRECTORY ${OUT}/inc1 ${OUT}/inc2)
file(WRITE ${OUT}/inc1/chain.h
"#pragma once
#if !__has_include_next(<chain.h>)
#error missing next chain.h
#endif
#include_next <chain.h>
#define CHAIN_FIRST 10
typedef struct ChainOnce { int a; } ChainOnce;
")
file(WRITE ${OUT}/inc2/chain.h
"#define CHAIN_SECOND 32
")
file(WRITE ${OUT}/inc_test.c
"#if !__has_include(<chain.h>) || __has_include(<no_such_hdr_xyz.h>)
#error __has_include failed
#endif
#include <chain.h>
#include <chain.h>
_Static_assert(CHAIN_FIRST + CHAIN_SECOND == 42, \"include_next\");
ChainOnce co = { 1 };
")
execute_process(COMMAND ${XCC} -t x86_64-win64 --os=windows -isystem ${OUT}/inc1 -isystem ${OUT}/inc2
    -c ${OUT}/inc_test.c -o ${OUT}/inc_test.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "xcc include_next/has_include/pragma once failed (${rc}):\n${o}${e}\n")
endif()

# 4b. #include <string.h> then local #include "string.h" beside bare-name input file
file(MAKE_DIRECTORY ${OUT}/local_hdr)
file(WRITE ${OUT}/local_hdr/string.h "#define LOCAL_STRING_H 42\n")
file(WRITE ${OUT}/local_hdr/a.c
"#include <string.h>
#include \"string.h\"
_Static_assert(LOCAL_STRING_H == 42, \"local string.h\");
")
execute_process(COMMAND ${XCC} -t x86_64-sysv -c a.c -o a.o
    WORKING_DIRECTORY ${OUT}/local_hdr
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "<string.h> then local \"string.h\" failed (${rc}):\n${o}${e}\n")
endif()

# 5a. -imacros #pragma pack must not leak into the unit
file(WRITE ${OUT}/imac.h "#pragma pack(1)\n#define IMAC_OK 1\n")
file(WRITE ${OUT}/imac.c
"struct ImS { char a; int b; };
_Static_assert(sizeof(struct ImS) == 8 && IMAC_OK == 1, \"imacros pack isolation\");
")
execute_process(COMMAND ${XCC} -t x86_64-sysv -imacros ${OUT}/imac.h -c ${OUT}/imac.c -o ${OUT}/imac.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "-imacros pack isolation failed (${rc}):\n${o}${e}\n")
endif()

# 5b. Full #pragma pack(push) stack (>64) must stop with an error naming the limit
set(pack_pushes "")
foreach(i RANGE 1 70)
    string(APPEND pack_pushes "#pragma pack(push, 1)\n")
endforeach()
file(WRITE ${OUT}/pack_over.c "${pack_pushes}struct S { char a; int b; };\n")
execute_process(COMMAND ${XCC} -t x86_64-sysv -c ${OUT}/pack_over.c -o ${OUT}/pack_over.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(rc EQUAL 0 OR NOT "${o}${e}" MATCHES "pack")
    string(APPEND bad "pack(push) overflow did not stop with pack limit error (${rc}):\n${o}${e}\n")
endif()

# 5c. register with asm label must be refused
file(WRITE ${OUT}/reg_asm.c "register unsigned long sp __asm__(\"rsp\");\nint main(void) { return 0; }\n")
execute_process(COMMAND ${XCC} -t x86_64-sysv -c ${OUT}/reg_asm.c -o ${OUT}/reg_asm.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(rc EQUAL 0)
    string(APPEND bad "register variable with asm label unexpectedly accepted\n")
endif()

# 5d. __vectorcall (keyword and attribute) must be refused on Windows x64
file(WRITE ${OUT}/vc_kw.c "int __vectorcall f(int x) { return x; }\n")
execute_process(COMMAND ${XCC} -t x86_64-win64 --os=windows -c ${OUT}/vc_kw.c -o ${OUT}/vc_kw.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(rc EQUAL 0)
    string(APPEND bad "__vectorcall keyword unexpectedly accepted on win64\n")
endif()
file(WRITE ${OUT}/vc_attr.c "int __attribute__((vectorcall)) f(int x) { return x; }\n")
execute_process(COMMAND ${XCC} -t x86_64-win64 --os=windows -c ${OUT}/vc_attr.c -o ${OUT}/vc_attr.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(rc EQUAL 0)
    string(APPEND bad "vectorcall attribute unexpectedly accepted on win64\n")
endif()

# 5e. Live unsupported inline asm must refuse at lower time
file(WRITE ${OUT}/asm_live.c
"void f(void) { __asm__ __volatile__(\"int $3\"); }
int main(void) { f(); return 0; }
")
execute_process(COMMAND ${XCC} -t x86_64-sysv --bitcode ${OUT}/asm_live.c
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(rc EQUAL 0)
    string(APPEND bad "live unsupported inline asm unexpectedly succeeded\n")
endif()

# 5f. Windows-only __attribute__((stdcall)) must refuse on x86_64-sysv
file(WRITE ${OUT}/stdcall_sysv.c "int __attribute__((stdcall)) f(int x) { return x; }\n")
execute_process(COMMAND ${XCC} -t x86_64-sysv -c ${OUT}/stdcall_sysv.c -o ${OUT}/stdcall_sysv.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(rc EQUAL 0)
    string(APPEND bad "__attribute__((stdcall)) unexpectedly accepted on x86_64-sysv\n")
endif()

# 5g. Two TUs with identical extern inline __attribute__((gnu_inline)) must not collide
file(WRITE ${OUT}/gi_a.c
"extern __inline__ __attribute__((__gnu_inline__)) int gi_f(void) { __asm__(\"int $3\"); return 1; }
int a_fn(void) { return 7; }
")
file(WRITE ${OUT}/gi_b.c
"extern __inline__ __attribute__((__gnu_inline__)) int gi_f(void) { __asm__(\"int $3\"); return 1; }
int a_fn(void);
int main(void) { return a_fn(); }
")
execute_process(COMMAND ${XCC} -t x86_64-sysv --bitcode -o ${OUT}/gi.bc ${OUT}/gi_a.c ${OUT}/gi_b.c
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "two TUs with dead gnu_inline failed (${rc}):\n${o}${e}\n")
endif()

# 5h. >4096 _Pragma calls must not exhaust the file table
set(many_prags "")
foreach(i RANGE 1 2200)
    string(APPEND many_prags "_Pragma(\"pack(push)\") _Pragma(\"pack(pop)\")\n")
endforeach()
file(WRITE ${OUT}/many_prags.c "${many_prags}int ok = 1;\n")
execute_process(COMMAND ${XCC} -t x86_64-sysv -c ${OUT}/many_prags.c -o ${OUT}/many_prags.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "4400 _Pragma calls failed (${rc}):\n${o}${e}\n")
endif()

# 5i. _mm_sfence / __builtin_ia32_sfence must emit full fence (0x2A00000000000000, not fencear)
file(WRITE ${OUT}/sfence.c
"#include <immintrin.h>
void f(void) { _mm_sfence(); __builtin_ia32_sfence(); }
int main(void) { f(); return 0; }
")
execute_process(COMMAND ${XCC} -t x86_64-sysv --lisp -o ${OUT}/sfence.lisp ${OUT}/sfence.c
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "_mm_sfence compile failed (${rc}):\n${o}${e}\n")
else()
    file(READ ${OUT}/sfence.lisp sf_txt)
    if(NOT sf_txt MATCHES "#x2A00000000000000 #x2A00000000000000")
        string(APPEND bad "_mm_sfence did not emit full fence:\n${sf_txt}\n")
    endif()
endif()

# 5j. #4560: aligned / _Alignas / __declspec(align) on any bit-field must be refused
function(check_bf_align_refused cname tgt extra_args csrc)
    file(WRITE ${OUT}/${cname}.c "${csrc}\n")
    execute_process(COMMAND ${XCC} -t ${tgt} ${extra_args} -c ${OUT}/${cname}.c -o ${OUT}/${cname}.o
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
    if(rc EQUAL 0 OR NOT "${o}${e}" MATCHES "bit-field")
        set(bad "${bad}${cname} was not refused with bit-field alignment error (${rc}):\n${o}${e}\n" PARENT_SCOPE)
    endif()
endfunction()
check_bf_align_refused(bf_al_post x86_64-sysv ""
    "struct S { char a; unsigned b : 3 __attribute__((aligned(8))); char c; };")
check_bf_align_refused(bf_al_p4 x86_64-sysv ""
    "#pragma pack(4)\nstruct S { unsigned short a : 9; unsigned short b : 12; unsigned char c : 3 __attribute__((aligned(1))); char d; };")
check_bf_align_refused(bf_al_alignas x86_64-sysv ""
    "struct S { _Alignas(8) unsigned b : 3; };")
check_bf_align_refused(bf_al_pre x86_64-sysv ""
    "struct S { __attribute__((aligned(8))) unsigned b : 3; };")
check_bf_align_refused(bf_al_anon x86_64-sysv ""
    "struct S { unsigned : 3 __attribute__((aligned(8))); };")
check_bf_align_refused(bf_al_zero x86_64-sysv ""
    "struct S { unsigned : 0 __attribute__((aligned(8))); };")
check_bf_align_refused(bf_al_union x86_64-sysv ""
    "union U { unsigned b : 3 __attribute__((aligned(8))); char c; };")
check_bf_align_refused(bf_al_declspec x86_64-win64 "--os=windows"
    "struct S { __declspec(align(8)) unsigned b : 3; };")

# 5k. #4560: exceeding the 4096 file table across multiple units must report xcc-files capacity (no unsigned trap)
file(WRITE ${OUT}/empty_inc.h "/* empty */\n")
set(inc_lines "")
foreach(i RANGE 1 4090)
    string(APPEND inc_lines "#include \"empty_inc.h\"\n")
endforeach()
file(WRITE ${OUT}/many_inc_a.c "${inc_lines}int main(void) { return 0; }\n")
file(WRITE ${OUT}/many_inc_b.c "int extra_fn(void) { return 1; }\n")
execute_process(COMMAND ${XCC} -t x86_64-sysv --bitcode ${OUT}/many_inc_a.c ${OUT}/many_inc_b.c
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(rc EQUAL 0 OR "${o}${e}" MATCHES "trap:" OR NOT "${o}${e}" MATCHES "xcc-files")
    string(APPEND bad "full-files multi-unit did not report xcc-files cleanly (${rc}):\n${o}${e}\n")
endif()
set(inc_more "${inc_lines}")
foreach(i RANGE 1 20)
    string(APPEND inc_more "#include \"empty_inc.h\"\n")
endforeach()
file(WRITE ${OUT}/many_inc_c.c "${inc_more}int ok = 1;\n")
execute_process(COMMAND ${XCC} -t x86_64-sysv -c ${OUT}/many_inc_c.c -o ${OUT}/many_inc_c.o
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(rc EQUAL 0 OR "${o}${e}" MATCHES "trap:" OR NOT "${o}${e}" MATCHES "xcc-files")
    string(APPEND bad "full-files -c did not report xcc-files cleanly (${rc}):\n${o}${e}\n")
endif()

# 6. Lower winhdr.c to CBC bitcode and execute check_winhdr() in the CBC interpreter
execute_process(COMMAND ${XCC} --lisp -o ${OUT}/winhdr.lisp ${t}/winhdr.c
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    string(APPEND bad "xcc --lisp winhdr.c failed (${rc}):\n${o}${e}\n")
else()
    execute_process(COMMAND ${CTIL} --eval ${ctil_cache_args} ${CORE} ${CBC} ${OUT}/winhdr.lisp ${t}/winhdr_run.lisp
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 120)
    if(NOT rc EQUAL 0 OR NOT o STREQUAL "winhdr-ok\n")
        string(APPEND bad "cbc eval of winhdr.c (${rc}) gave:\n${o}${e}\n")
    endif()
endif()

if(bad)
    message(FATAL_ERROR "${bad}")
endif()
