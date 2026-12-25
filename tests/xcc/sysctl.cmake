# SPDX-License-Identifier: GPL-3.0-or-later
# Issue #4467: verify <sys/sysctl.h> declares sysctlbyname and sysctl, tools/xcc/libc/proc.c defines them,
# cmake/hostcpu.c compiles and links for macOS arm64 (aarch64-darwin) with zero system headers, and
# aarch64-darwin native/linked images separate code and data on a 16 KiB page boundary.
# cmake -DXCC=... -DSRC=<repo> -DOUT=<dir> [-DRUN_HOST=ON] -P sysctl.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE "${OUT}")
file(MAKE_DIRECTORY "${OUT}")

set(hostcpu_c "${SRC}/cmake/hostcpu.c")
set(libc_dir "${SRC}/tools/xcc/libc")

# 1. Compile cmake/hostcpu.c for macOS arm64 (aarch64-darwin) with zero system headers
set(hostcpu_o "${OUT}/hostcpu_a64_darwin.o")
execute_process(
    COMMAND ${CMAKE_COMMAND} -E env PATH=/nonexistent
        "${XCC}" -t aarch64-darwin -c "${hostcpu_c}" -o "${hostcpu_o}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -t aarch64-darwin -c cmake/hostcpu.c failed (${rc}):\n${o}${e}")
endif()

# 2. Lower cmake/hostcpu.c with xcc's libc for aarch64-darwin (verifies sysctlbyname resolves in libc)
set(hostcpu_img "${OUT}/hostcpu_a64_darwin.img")
execute_process(
    COMMAND ${CMAKE_COMMAND} -E env PATH=/nonexistent
        "${XCC}" -t aarch64-darwin --exe "${hostcpu_img}" "${hostcpu_c}"
        "${libc_dir}/start.c" "${libc_dir}/sys.c" "${libc_dir}/malloc.c"
        "${libc_dir}/strtod.c" "${libc_dir}/proc.c" "${libc_dir}/pthread.c"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -t aarch64-darwin --exe cmake/hostcpu.c failed (${rc}):\n${o}${e}")
endif()

# 3. Verify aarch64-darwin --native --exe aligns data start to a 16 KiB page boundary after code
set(dp_c "${OUT}/dp16k.c")
file(WRITE "${dp_c}" [=[
int first_word = 40;
int twice(int x) { return 2 * x + first_word; }
]=])
set(dp_img "${OUT}/dp16k.img")
execute_process(
    COMMAND ${CMAKE_COMMAND} -E env PATH=/nonexistent
        "${XCC}" -t aarch64-darwin --native --exe "${dp_img}" "${dp_c}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -t aarch64-darwin --native --exe failed (${rc}):\n${o}${e}")
endif()

file(READ "${dp_img}" hex_all HEX)

function(read_le64 hex_str byte_off out_var)
    math(EXPR c0 "${byte_off} * 2")
    set(be "")
    foreach(k 7 6 5 4 3 2 1 0)
        math(EXPR pos "${c0} + ${k} * 2")
        string(SUBSTRING "${hex_str}" ${pos} 2 b)
        string(APPEND be "${b}")
    endforeach()
    math(EXPR val "0x${be}")
    set(${out_var} "${val}" PARENT_SCOPE)
endfunction()

function(hex_to_ascii hex_str byte_off byte_len out_var)
    set(res "")
    math(EXPR end "${byte_len} - 1")
    foreach(k RANGE 0 ${end})
        math(EXPR pos "(${byte_off} + ${k}) * 2")
        string(SUBSTRING "${hex_str}" ${pos} 2 b)
        math(EXPR ch "0x${b}")
        string(ASCII ${ch} c)
        string(APPEND res "${c}")
    endforeach()
    set(${out_var} "${res}" PARENT_SCOPE)
endfunction()

read_le64("${hex_all}" 8 g_base)
read_le64("${hex_all}" 24 g_words)
read_le64("${hex_all}" 88 g_ncode)
read_le64("${hex_all}" 104 g_nsyms)
math(EXPR sym_off "112 + ${g_words} * 8")
set(first_addr 0)
math(EXPR last_sym "${g_nsyms} - 1")
foreach(i RANGE 0 ${last_sym})
    read_le64("${hex_all}" ${sym_off} s_val)
    math(EXPR o_nl "${sym_off} + 16")
    read_le64("${hex_all}" ${o_nl} s_nlen)
    math(EXPR o_sl "${sym_off} + 24")
    read_le64("${hex_all}" ${o_sl} s_slen)
    math(EXPR o_name "${sym_off} + 32")
    hex_to_ascii("${hex_all}" ${o_name} ${s_nlen} s_name)
    math(EXPR npad "((${s_nlen} + 7) / 8) * 8")
    math(EXPR o_sig "${o_name} + ${npad}")
    math(EXPR spad "((${s_slen} + 7) / 8) * 8")
    math(EXPR sym_off "${o_sig} + ${spad}")
    if(s_name STREQUAL "first_word")
        set(first_addr ${s_val})
    endif()
endforeach()
if(first_addr EQUAL 0)
    message(FATAL_ERROR "dp16k.img missing symbol first_word")
endif()
math(EXPR data_off "${first_addr} - ${g_base}")
math(EXPR rem16k "${data_off} % 16384")
if(data_off LESS 16384 OR NOT rem16k EQUAL 0)
    message(FATAL_ERROR "aarch64-darwin data offset ${data_off} is not 16 KiB aligned (ncode=${g_ncode})")
endif()

# 4. On a host that can link and run xcc executables, exercise both sysctlbyname/sysctl and cmake/hostcpu.c's
# Apple arm64 branch end-to-end
if(RUN_HOST)
    set(probe_c "${OUT}/sysctl_probe.c")
    file(WRITE "${probe_c}" [=[
#include <errno.h>
#include <stddef.h>
#include <stdio.h>
#include <sys/sysctl.h>

int main(void)
{
    int val = 123, mib[2] = {1, 1};
    size_t sz = sizeof val;
    int r1, e1, r2, e2;

    errno = 0;
    r1 = sysctlbyname("hw.optional.arm.FEAT_FP16", &val, &sz, NULL, 0);
    e1 = errno;
    errno = 0;
    r2 = sysctl(mib, 2, &val, &sz, NULL, 0);
    e2 = errno;
    if (r1 != -1 || e1 != ENOSYS) {
        fprintf(stderr, "sysctlbyname returned %d errno=%d (want -1 ENOSYS=%d)\n", r1, e1, ENOSYS);
        return 1;
    }
    if (r2 != -1 || e2 != ENOSYS) {
        fprintf(stderr, "sysctl returned %d errno=%d (want -1 ENOSYS=%d)\n", r2, e2, ENOSYS);
        return 2;
    }
    printf("SYSCTL_OK\n");
    return 0;
}
]=])
    set(probe_bin "${OUT}/sysctl_probe")
    execute_process(
        COMMAND ${CMAKE_COMMAND} -E env PATH=/nonexistent
            "${XCC}" -o "${probe_bin}" "${probe_c}"
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "xcc -o sysctl_probe failed (${rc}):\n${o}${e}")
    endif()
    execute_process(COMMAND "${probe_bin}" OUTPUT_VARIABLE ro ERROR_VARIABLE re RESULT_VARIABLE rc TIMEOUT 30)
    if(NOT rc EQUAL 0 OR NOT ro STREQUAL "SYSCTL_OK\n")
        message(FATAL_ERROR "sysctl_probe failed (${rc}):\n${ro}${re}")
    endif()

    set(hostcpu_bin "${OUT}/hostcpu_apple")
    execute_process(
        COMMAND ${CMAKE_COMMAND} -E env PATH=/nonexistent
            "${XCC}" -U__x86_64__ -U__i386__ -U__linux__ -U__FreeBSD__ -U_WIN32
            -D__aarch64__=1 -D__APPLE__=1 -O1 -o "${hostcpu_bin}" "${hostcpu_c}"
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "xcc -o hostcpu_apple cmake/hostcpu.c failed (${rc}):\n${o}${e}")
    endif()
    execute_process(COMMAND "${hostcpu_bin}" OUTPUT_VARIABLE ro ERROR_VARIABLE re RESULT_VARIABLE rc TIMEOUT 30)
    set(want "isa a64\nvendor Apple\nfamily 0\nmodel 0\n")
    if(NOT rc EQUAL 0 OR NOT ro STREQUAL "${want}" OR NOT re STREQUAL "")
        message(FATAL_ERROR "hostcpu_apple failed (${rc}):\ngot:\n${ro}${re}want:\n${want}")
    endif()
endif()
