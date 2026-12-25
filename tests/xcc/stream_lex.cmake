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
