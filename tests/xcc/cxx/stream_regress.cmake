# SPDX-License-Identifier: GPL-3.0-or-later
# stream_regress.cmake: regression tests for C++26 stream lexing, parse-time folding/pruning,
# lazy body AST reclamation, extended float mangling, and lowering refusals.
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE "${OUT}")
file(MAKE_DIRECTORY "${OUT}")

function(check_cxx name expect_rc match_re src)
    set(f "${OUT}/${name}.cpp")
    file(WRITE "${f}" "${src}\n")
    execute_process(COMMAND "${CXXCHECK}" -t x86_64-sysv "${f}"
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    set(all "${out}${err}")
    if(expect_rc STREQUAL "0")
        if(NOT rc EQUAL 0)
            message(FATAL_ERROR "xcc_cxx_stream_regress(${name}): expected rc=0, got ${rc}:\n${all}")
        endif()
    else()
        if(rc EQUAL 0)
            message(FATAL_ERROR "xcc_cxx_stream_regress(${name}): expected nonzero rc, got 0:\n${all}")
        endif()
    endif()
    if(NOT match_re STREQUAL "" AND NOT all MATCHES "${match_re}")
        message(FATAL_ERROR "xcc_cxx_stream_regress(${name}): output did not match '${match_re}':\n${all}")
    endif()
endfunction()

function(check_xcc_run name expect_status src)
    set(f "${OUT}/${name}.cpp")
    set(bin "${OUT}/${name}")
    file(WRITE "${f}" "${src}\n")
    execute_process(COMMAND "${XCC}" --cbcaot "${CBCAOT}" -o "${bin}" "${f}"
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "xcc_cxx_stream_regress(${name}): xcc failed (${rc}):\n${out}${err}")
    endif()
    execute_process(COMMAND "${bin}" RESULT_VARIABLE st OUTPUT_VARIABLE ro ERROR_VARIABLE re TIMEOUT 60)
    if(NOT st EQUAL expect_status)
        message(FATAL_ERROR "xcc_cxx_stream_regress(${name}): expected exit ${expect_status}, got ${st}:\n${ro}${re}")
    endif()
endfunction()

function(check_xcc_refuse name match_re src)
    set(f "${OUT}/${name}.cpp")
    set(bin "${OUT}/${name}")
    file(WRITE "${f}" "${src}\n")
    execute_process(COMMAND "${XCC}" --cbcaot "${CBCAOT}" -o "${bin}" "${f}"
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    set(all "${out}${err}")
    if(rc EQUAL 0)
        message(FATAL_ERROR "xcc_cxx_stream_regress(${name}): expected xcc refusal, got rc=0:\n${all}")
    endif()
    if(NOT all MATCHES "${match_re}")
        message(FATAL_ERROR "xcc_cxx_stream_regress(${name}): refusal did not match '${match_re}':\n${all}")
    endif()
endfunction()

# 1. Local class with member function inside lazy-parsed body (cxxcheck + xcc run)
set(src_local_cls "
int f(int v) {
    struct Local {
        int x;
        int get() const { return x + 2; }
    };
    Local a{v};
    return a.get();
}
int main() { return f(40); }
")
check_cxx(local_cls 0 "" "${src_local_cls}")

# 2. const class prvalue lowering + deleted copy ctor rejection on lvalue
set(src_const_prval "
struct S { int a; int b; };
const S make(int x) { S s{x, x + 1}; return s; }
int main() { S r = make(16); return r.b; }
")
check_cxx(const_prval 0 "" "${src_const_prval}")
check_cxx(deleted_copy 1 "deleted" "
struct NoCopy {
    int x;
    NoCopy() : x(1) {}
    NoCopy(const NoCopy&) = delete;
};
NoCopy g(NoCopy& a) { return a; }
")

# 3. constexpr NTTP (+x-var+ in eval-const)
check_cxx(constexpr_nttp 0 "" "
constexpr int K = 7;
template<int N> struct Box { static constexpr int v = N; };
static_assert(Box<K>::v == 7);
")

# 4. -1LL < 1UL usual arithmetic conversion in parse-time constant folding
check_cxx(ll_ul_fold 0 "" "
static_assert(!(-1LL < 1UL));
static_assert((-1LL + 1UL) == 0ULL);
")

# 5. Folded expression 1 - 1 must not be accepted as a null pointer constant
check_cxx(null_ptr_ok 0 "" "int *p = 0;")
check_cxx(null_ptr_fold_bad 1 "no conversion" "int *p = 1 - 1;")
check_cxx(null_ptr_unary_bad 1 "no conversion" "int *p = +0;")

# 6. Compacted raw-braced list (>64 tokens = 36 numbers) target & element type checks
set(nums "1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36")
check_cxx(raw_braced_ok 0 "" "int a[40] = {${nums}};")
check_cxx(raw_braced_scalar_bad 1 "error:" "int x = {${nums}};")
check_cxx(raw_braced_ptr_bad 1 "error:" "int *p[40] = {${nums}};")
check_cxx(raw_braced_struct_bad 1 "error:" "struct Small { int a; }; Small s = {${nums}};")

# 7. Extended floating type Itanium mangling (no fallback to 'i')
set(f_mng "${OUT}/ext_float_mangle.cpp")
file(WRITE "${f_mng}" "void ef(_Float16, __bf16, _Float32, _Float64, _Float32x, _Float64x, __float128);\n")
execute_process(COMMAND "${CXXCHECK}" -t x86_64-sysv --mangle=itanium "${f_mng}"
    OUTPUT_VARIABLE mout ERROR_VARIABLE merr RESULT_VARIABLE mrc TIMEOUT 60)
if(NOT mrc EQUAL 0 OR NOT "${mout}${merr}" MATCHES "_Z2efDF16_DF16bDF32_DF64_DF32xDF64xg")
    message(FATAL_ERROR "xcc_cxx_stream_regress(ext_float_mangle): rc=${mrc}, got:\n${mout}${merr}")
endif()

# 8. Unparenthesised folded binary expr inside fold-expression refused
check_cxx(fold_expr_bad 1 "fold" "int f(int a) { return (a + ... + 1 + 2); }")

# 9. xcc execution & lowering refusals (when XCC and CBCAOT are provided)
if(XCC AND CBCAOT)
    check_xcc_run(run_local_cls 42 "${src_local_cls}")
    check_xcc_run(run_const_prval 17 "${src_const_prval}")
    check_xcc_refuse(refuse_dyncast "dynamic_cast" "
struct B { virtual ~B() {} };
struct D : B {};
int main() { B b; D *d = dynamic_cast<D*>(&b); return d != 0; }
")
    check_xcc_refuse(refuse_extfloat "128-bit integer or long double" "
int main() { _Float16 x = 0; return (int)x; }
")
    check_xcc_refuse(refuse_complex "128-bit integer or long double" "
int main() { _Complex double z = 0; return 0; }
")
    check_xcc_refuse(refuse_asm "inline asm" "
int main() { asm(\"nop\"); return 0; }
")
endif()
