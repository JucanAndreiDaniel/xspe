# SPDX-License-Identifier: GPL-3.0-or-later
# Regression test for chunked streaming lexing in tools/xcc/src/pp.lisp (#3008):
# generate a >100 KiB C source exceeding +lex-chunk-cap+ tokens (65536) with
# #define, #include, __LINE__ checks, and function-like macro lookahead across
# chunk boundaries, compile with xcc -E and xcc -o, and run the result.
cmake_minimum_required(VERSION 3.28)
if(NOT XCC OR NOT OUT)
    message(FATAL_ERROR "stream_lex.cmake: -DXCC and -DOUT are required")
endif()

file(MAKE_DIRECTORY "${OUT}")
set(hdr "${OUT}/mid.h")
set(src "${OUT}/big.c")
set(pp_out "${OUT}/big.i")
set(bin "${OUT}/big.bin")

file(WRITE "${hdr}"
"#define MID_VAL 19\n"
"static int mid_fn(int x) { return x + MID_VAL; }\n")

# Build >15000 lines (~120000+ tokens, crossing multiple 64K-token chunks).
# Every 500th line tests function-like macro lookahead split across a newline,
# ensuring a chunk refill between the macro identifier and '(' never clobbers
# the identifier token.
set(body
"#include <stdio.h>\n"
"#define ADD2(a, b) ((a) + (b))\n"
"#define INC(x) ((x) + 1)\n"
"static int big_sum(void) {\n"
"    int s = 0;\n")

set(chunk_block "")
foreach(i RANGE 1 200)
    string(APPEND chunk_block "    s += ADD2(1, 2) - 3;\n")
endforeach()

set(nblocks 75)
foreach(b RANGE 1 ${nblocks})
    string(APPEND body "${chunk_block}")
    if(b EQUAL 35)
        string(APPEND body "    s += ADD2\n    (10, 13);\n")
    elseif(b EQUAL 55)
        string(APPEND body "    s += INC\n    (mid_fn(0));\n")
    endif()
endforeach()

# Put #include near the middle by writing a top-level include before big_sum
set(full_src
"#include <stdio.h>\n"
"#define ADD2(a, b) ((a) + (b))\n"
"#define INC(x) ((x) + 1)\n")
# Add 7000 lines of static consts before #include to force #include inside a streamed chunk
set(decl_block "")
foreach(i RANGE 1 100)
    string(APPEND decl_block "static const int _pad_val_a = 1; static const int _pad_val_b = 2;\n")
endforeach()
# Use unique names via a macro + __LINE__ so __LINE__ across chunk boundaries is also verified!
string(CONCAT full_src
    "#include <stdio.h>\n"
    "#define CAT2(a, b) a##b\n"
    "#define CAT(a, b) CAT2(a, b)\n"
    "#define ADD2(a, b) ((a) + (b))\n"
    "#define INC(x) ((x) + 1)\n"
    "#define PAD_LINE static const int CAT(_p_, __LINE__) = 1 + 2 + 3 + 4 + 5;\n")

set(pad100 "")
foreach(i RANGE 1 100)
    string(APPEND pad100 "PAD_LINE\n")
endforeach()
foreach(b RANGE 1 40)
    string(APPEND full_src "${pad100}")
endforeach()
string(APPEND full_src "#include \"mid.h\"\n")
string(APPEND full_src
"static int big_sum(void) {\n"
"    int s = 0;\n")
foreach(b RANGE 1 60)
    string(APPEND full_src "${chunk_block}")
    if(b EQUAL 25)
        string(APPEND full_src "    s += ADD2\n    (10, 13);\n")
    elseif(b EQUAL 45)
        string(APPEND full_src "    s += INC\n    (mid_fn(0));\n")
    endif()
endforeach()
string(APPEND full_src
"    return s;\n"
"}\n"
"int main(void) {\n"
"    int v = big_sum();\n"
"    int ln = __LINE__;\n"
"    printf(\"v=%d ln=%d\\n\", v, ln);\n"
"    return (v == 43 && ln > 15000) ? 0 : 1;\n"
"}\n")

file(WRITE "${src}" "${full_src}")

execute_process(
    COMMAND "${XCC}" -E -I "${OUT}" -o "${pp_out}" "${src}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE out_pp
    ERROR_VARIABLE err_pp)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -E failed (${rc}):\n${out_pp}\n${err_pp}")
endif()

execute_process(
    COMMAND "${XCC}" -I "${OUT}" -o "${bin}" "${src}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE out_cc
    ERROR_VARIABLE err_cc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -o failed (${rc}):\n${out_cc}\n${err_cc}")
endif()

execute_process(
    COMMAND "${bin}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE out_run
    ERROR_VARIABLE err_run)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "stream_lex binary exited ${rc}:\n${out_run}\n${err_run}")
endif()
if(NOT out_run MATCHES "^v=43 ln=[0-9]+\n$")
    message(FATAL_ERROR "unexpected stream_lex output: '${out_run}'")
endif()

# Also test disk-level sbuf streaming: >2.5 MiB source exceeding xcc-sbuf (2 MiB)
# with #include <stdint.h>, #include "mid.h", comments across refills, and __LINE__ inside a macro.
set(sbuf_src "${OUT}/sbuf_big.c")
set(sbuf_bin "${OUT}/sbuf_big.bin")
string(REPEAT "/* 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef */\n" 2000 sbuf_pad)
file(WRITE "${sbuf_src}"
    "#include <stdio.h>\n"
    "#include <stdint.h>\n"
    "#define ADD_LN(x) ((x) + __LINE__)\n")
foreach(b RANGE 1 10)
    file(APPEND "${sbuf_src}" "${sbuf_pad}")
endforeach()
file(APPEND "${sbuf_src}"
    "#include \"mid.h\"\n"
    "static int64_t mid_line(int64_t x) { return ADD_LN(x) + mid_fn(0); }\n")
foreach(b RANGE 1 10)
    file(APPEND "${sbuf_src}" "${sbuf_pad}")
endforeach()
file(APPEND "${sbuf_src}"
    "int main(void) {\n"
    "    int64_t v = mid_line(1);\n"
    "    int ln = __LINE__;\n"
    "    printf(\"sbuf v=%lld ln=%d\\n\", (long long)v, ln);\n"
    "    return (v == 1 + 20005 + 19 && ln == 40008) ? 0 : 1;\n"
    "}\n")

execute_process(
    COMMAND "${XCC}" -I "${OUT}" -o "${sbuf_bin}" "${sbuf_src}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE out_sc
    ERROR_VARIABLE err_sc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -o on >2.5 MiB streamed source failed (${rc}):\n${out_sc}\n${err_sc}")
endif()

execute_process(
    COMMAND "${sbuf_bin}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE out_sr
    ERROR_VARIABLE err_sr)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "sbuf_big binary exited ${rc}:\n${out_sr}\n${err_sr}")
endif()
if(NOT out_sr MATCHES "^sbuf v=20025 ln=40008\n$")
    message(FATAL_ERROR "unexpected sbuf_big output: '${out_sr}'")
endif()

# Regression test for per-declaration xcc-tok-t and AST reclaim (#4913):
# 13,000 top-level _Static_assert declarations expanding via macros to >27M tokens
# (> xcc-tok-t = 25,165,824) and >26M AST nodes (> xcc-nodes = 11,534,336), plus
# #pragma pack transitions and string literal concatenation after reclamation.
set(rec_src "${OUT}/reclaim_big.c")
set(rec_bin "${OUT}/reclaim_big.bin")
string(REPEAT "_Static_assert(E3 == 1000, \"ok\");\n" 13000 rec_asserts)
file(WRITE "${rec_src}"
    "#include <stdio.h>\n"
    "#include <string.h>\n"
    "#define E1 (1+1+1+1+1+1+1+1+1+1)\n"
    "#define E2 (E1+E1+E1+E1+E1+E1+E1+E1+E1+E1)\n"
    "#define E3 (E2+E2+E2+E2+E2+E2+E2+E2+E2+E2)\n"
    "#pragma pack(push, 1)\n"
    "${rec_asserts}"
    "struct packed_after { char a; int b; };\n"
    "#pragma pack(pop)\n"
    "struct normal_after { char a; int b; };\n"
    "static const char *greeting(void) { return \"reclaim\" \" ok\"; }\n"
    "int main(void) {\n"
    "    int p = (int)sizeof(struct packed_after);\n"
    "    int n = (int)sizeof(struct normal_after);\n"
    "    const char *s = greeting();\n"
    "    printf(\"p=%d n=%d s=%s\\n\", p, n, s);\n"
    "    return (p == 5 && n == 8 && strcmp(s, \"reclaim ok\") == 0) ? 0 : 1;\n"
    "}\n")

execute_process(
    COMMAND "${XCC}" -o "${rec_bin}" "${rec_src}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE out_rc
    ERROR_VARIABLE err_rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -o on per-declaration reclaim test failed (${rc}):\n${out_rc}\n${err_rc}")
endif()

execute_process(
    COMMAND "${rec_bin}"
    RESULT_VARIABLE rc
    OUTPUT_VARIABLE out_rr
    ERROR_VARIABLE err_rr)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "reclaim_big binary exited ${rc}:\n${out_rr}\n${err_rr}")
endif()
if(NOT out_rr MATCHES "^p=5 n=8 s=reclaim ok\n$")
    message(FATAL_ERROR "unexpected reclaim_big output: '${out_rr}'")
endif()

# Follow-up regression 1 (#4965): computed goto *expr; referencing static helper/global must stay live under GC.
set(cgoto_src "${OUT}/reclaim_cgoto.c")
set(cgoto_bin "${OUT}/reclaim_cgoto.bin")
file(WRITE "${cgoto_src}" [=[
#include <stdio.h>
static int idx_helper(void) { return 1; }
static int offset_val = 0;
int main(void) {
    static void * const dummy_keep = 0;
    void *tbl[2] = { &&lbl0, &&lbl1 };
    (void)dummy_keep;
    goto *tbl[idx_helper() + offset_val];
lbl0:
    printf("cgoto=0\n");
    return 1;
lbl1:
    printf("cgoto=1\n");
    return 0;
}
]=])
execute_process(
    COMMAND "${XCC}" -o "${cgoto_bin}" "${cgoto_src}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_cg ERROR_VARIABLE err_cg)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -o on computed-goto reachability test failed (${rc}):\n${out_cg}\n${err_cg}")
endif()
execute_process(
    COMMAND "${cgoto_bin}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_cgr ERROR_VARIABLE err_cgr)
if(NOT rc EQUAL 0 OR NOT out_cgr MATCHES "^cgoto=1\n$")
    message(FATAL_ERROR "reclaim_cgoto failed (${rc}): '${out_cgr}' '${err_cgr}'")
endif()

# Follow-up regression 2 (#4965): -Wall unused-function warning after a reclaimed redeclaration keeps its line.
set(redecl_src "${OUT}/reclaim_redecl_warn.c")
set(redecl_bin "${OUT}/reclaim_redecl_warn.bin")
set(redecl_obj "${OUT}/reclaim_redecl_warn.o")
file(WRITE "${redecl_src}" [=[
#include <stdio.h>
static int unused_after_redecl(void) { return 7; }
typedef int pad_t;
static int unused_after_redecl(void);
int main(void) { printf("ok\n"); return 0; }
]=])
execute_process(
    COMMAND "${XCC}" -Wall -c "${redecl_src}" -o "${redecl_obj}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_wc ERROR_VARIABLE err_wc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -Wall -c on redecl warning test failed (${rc}):\n${out_wc}\n${err_wc}")
endif()
execute_process(
    COMMAND "${XCC}" -Wall -o "${redecl_bin}" "${redecl_src}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_ws ERROR_VARIABLE err_ws)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -Wall -o on redecl warning test failed (${rc}):\n${out_ws}\n${err_ws}")
endif()
if(NOT err_ws MATCHES "reclaim_redecl_warn\\.c:4:.*unused_after_redecl")
    message(FATAL_ERROR "streamed -Wall lost redecl warning location:\ngot: '${err_ws}'\n-c:  '${err_wc}'")
endif()
if(NOT err_ws STREQUAL err_wc)
    message(FATAL_ERROR "streamed -Wall warning differs from -c:\nstreamed: '${err_ws}'\n-c:       '${err_wc}'")
endif()

# Follow-up regression 3 (#4965): tags, enumerators, and strings first seen inside sizeof, typeof,
# bit-field width, case, and _Static_assert remain usable afterward and match -c output.
set(guard_src "${OUT}/reclaim_guards.c")
set(guard_bin_s "${OUT}/reclaim_guards_stream.bin")
set(guard_obj_c "${OUT}/reclaim_guards_c.o")
set(guard_bin_c "${OUT}/reclaim_guards_c.bin")
file(WRITE "${guard_src}" [=[
#include <stdio.h>
#include <string.h>
_Static_assert(sizeof(enum sa_e { SA_A = 3, SA_B = 5 }) == sizeof(int), "sa enum");
struct bf_s {
    unsigned bits : (sizeof(enum bf_e { BF_W = 4 }) == sizeof(int) ? BF_W : 1);
};
int main(void) {
    int n1 = (int)sizeof(struct sz_tag { int x; int y; });
    struct sz_tag st = { SA_A, SA_B };
    __typeof__(struct ty_tag { int a; int b; int c; }) tv = { 1, 2, 3 };
    struct ty_tag tv2 = tv;
    int sw = 0;
    switch (2) {
    case (sizeof(enum cs_e { CS_K = 2 }) == sizeof(int) ? CS_K : 9):
        sw = CS_K + BF_W;
        break;
    default:
        sw = -1;
        break;
    }
    const char *s1 = __builtin_constant_p("guard_str") ? "guard_str" : "no";
    int n2 = (int)sizeof("sz_str");
    printf("n1=%d st=%d,%d tv=%d sw=%d s=%s n2=%d\n",
           n1, st.x, st.y, tv2.a + tv2.b + tv2.c, sw, s1, n2);
    return (n1 == 8 && st.x == 3 && st.y == 5 && sw == 6 && strcmp(s1, "guard_str") == 0 && n2 == 7) ? 0 : 1;
}
]=])
execute_process(
    COMMAND "${XCC}" -o "${guard_bin_s}" "${guard_src}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_gs ERROR_VARIABLE err_gs)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -o on reclaim_guards failed (${rc}):\n${out_gs}\n${err_gs}")
endif()
execute_process(
    COMMAND "${guard_bin_s}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_gsr ERROR_VARIABLE err_gsr)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "reclaim_guards streamed binary exited ${rc}:\n${out_gsr}\n${err_gsr}")
endif()
execute_process(
    COMMAND "${XCC}" -c "${guard_src}" -o "${guard_obj_c}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_gc ERROR_VARIABLE err_gc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -c on reclaim_guards failed (${rc}):\n${out_gc}\n${err_gc}")
endif()
execute_process(
    COMMAND "${XCC}" -o "${guard_bin_c}" "${guard_obj_c}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_gl ERROR_VARIABLE err_gl)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc link -c object on reclaim_guards failed (${rc}):\n${out_gl}\n${err_gl}")
endif()
execute_process(
    COMMAND "${guard_bin_c}"
    RESULT_VARIABLE rc OUTPUT_VARIABLE out_gcr ERROR_VARIABLE err_gcr)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "reclaim_guards -c binary exited ${rc}:\n${out_gcr}\n${err_gcr}")
endif()
if(NOT out_gsr STREQUAL out_gcr)
    message(FATAL_ERROR "reclaim_guards streamed vs -c mismatch:\nstreamed: '${out_gsr}'\n-c:       '${out_gcr}'")
endif()
