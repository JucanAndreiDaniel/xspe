# SPDX-License-Identifier: GPL-3.0-or-later
# Issue #4467: verify tools/cbcaot/runtime.c load(), ways_in(), fork_prepare(), and fork_child() align size,
# room, and code protection pages to the host page size (16 KiB on macOS arm64) instead of hardcoded 4096.
# Links libcbcaot_lib.a with -Wl,--wrap=sysconf returning 16384 for _SC_PAGESIZE and checks the resulting
# ways_in slot placement, /proc/self/maps protection ranges, cbc_aot_call, cbc_aot_home sharing, and fork().
# cmake -DXCC=... -DLIB=libcbcaot_lib.a -DCC=... -DOUT=<dir> -P page16k.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE "${OUT}")
file(MAKE_DIRECTORY "${OUT}")

if(CMAKE_HOST_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64|ARM64)$")
    set(host_tgt aarch64-aapcs)
elseif(CMAKE_HOST_SYSTEM_PROCESSOR STREQUAL "riscv64")
    set(host_tgt riscv64-lp64d)
else()
    set(host_tgt x86_64-sysv)
endif()

# Guest image whose code is < 4 KiB, g_bias sits at >= 16 KiB (past the first 16 KiB RX page), and img ends
# around 20 KiB (not a multiple of 16 KiB, so 4096 rounding gives 0x6000 while 16384 rounding gives 0x8000).
set(guest_c "${OUT}/guest16k.c")
file(WRITE "${guest_c}" [=[
struct {
    unsigned char lo[12288];
    int bias;
    unsigned char hi[4096];
} g_state = {{1}, 5, {1}};
int add_mul(int a, int b) { return a * 3 + b + g_state.bias + (int)g_state.lo[0] + (int)g_state.hi[0] - 2; }
]=])

set(guest_img "${OUT}/guest16k.img")
execute_process(
    COMMAND ${CMAKE_COMMAND} -E env PATH=/nonexistent
        "${XCC}" -t "${host_tgt}" --base 0x20000000 --native --exe "${guest_img}" "${guest_c}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc --base 0x20000000 --native --exe failed (${rc}):\n${o}${e}")
endif()

file(READ "${guest_img}" hex_all HEX)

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
read_le64("${hex_all}" 16 g_entry)
read_le64("${hex_all}" 24 g_words)
read_le64("${hex_all}" 40 g_tls_sz)
read_le64("${hex_all}" 48 g_tls_init)
read_le64("${hex_all}" 56 g_tls_init_sz)
read_le64("${hex_all}" 64 g_bss)
read_le64("${hex_all}" 88 g_ncode)
read_le64("${hex_all}" 104 g_nsyms)

math(EXPR img_bytes "${g_words} * 8")
math(EXPR code_bytes "${g_ncode} * 8")
math(EXPR img_hex_len "${img_bytes} * 2")
string(SUBSTRING "${hex_all}" 224 ${img_hex_len} img_hex)
string(REGEX REPLACE "([0-9a-f][0-9a-f])" "0x\\1," img_c_bytes "${img_hex}")

math(EXPR sym_off "112 + ${img_bytes}")
set(add_mul_pc 0)
set(g_state_addr 0)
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
    if(s_name STREQUAL "add_mul")
        set(add_mul_pc ${s_val})
    elseif(s_name STREQUAL "g_state")
        set(g_state_addr ${s_val})
    endif()
endforeach()

if(add_mul_pc EQUAL 0 OR g_state_addr EQUAL 0)
    message(FATAL_ERROR "missing symbols in guest16k.img: add_mul=${add_mul_pc} g_state=${g_state_addr}")
endif()

math(EXPR bias_off "${g_state_addr} - ${g_base} + 12288")
math(EXPR raw_total "${img_bytes} + ${g_bss}")
math(EXPR size_4k "((${raw_total} + 4095) / 4096) * 4096")
math(EXPR size_16k "((${raw_total} + 16383) / 16384) * 16384")
math(EXPR code_16k "((${code_bytes} + 16383) / 16384) * 16384")
if(size_4k EQUAL size_16k)
    message(FATAL_ERROR "test image size ${raw_total} must not already be 16 KiB aligned")
endif()
if(NOT bias_off GREATER_EQUAL code_16k)
    message(FATAL_ERROR "g_bias offset ${bias_off} overlaps 16 KiB code range ${code_16k}")
endif()

set(harness_c "${OUT}/harness16k.c")
file(WRITE "${harness_c}" "#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define PACK8(a,b,c,d,e,f,g,h) ( \\
    ((uint64_t)(uint8_t)(a))       | ((uint64_t)(uint8_t)(b) << 8)  | \\
    ((uint64_t)(uint8_t)(c) << 16) | ((uint64_t)(uint8_t)(d) << 24) | \\
    ((uint64_t)(uint8_t)(e) << 32) | ((uint64_t)(uint8_t)(f) << 40) | \\
    ((uint64_t)(uint8_t)(g) << 48) | ((uint64_t)(uint8_t)(h) << 56))

static int g_pagesize_calls = 0;

long __real_sysconf(int name);
long __wrap_sysconf(int name)
{
    if (name == _SC_PAGESIZE) {
        g_pagesize_calls++;
        return 16384;
    }
    return __real_sysconf(name);
}

const uint8_t cbc_aot_image[] = { ${img_c_bytes} };
const uint64_t cbc_aot_desc[8] = {
    ${g_base}ull, ${g_entry}ull, ${g_words}ull, ${g_ncode}ull,
    ${g_bss}ull, ${g_tls_sz}ull, ${g_tls_init}ull, ${g_tls_init_sz}ull
};
uint32_t cbc_aot_table[${g_ncode}] = {0};
const uint8_t cbc_aot_text[16] = {0};
_Alignas(16384) uint8_t cbc_aot_home[${size_16k}] = {1};

const uint64_t cbc_aot_fns[4] = {
    1ull,
    ${add_mul_pc}ull,
    PACK8('w',':','i','i',0,'a','d','d'),
    PACK8('_','m','u','l',0,0,0,0)
};

extern int32_t aot_host_aot_load(void);
extern uint64_t cbc_aot_call(const uint8_t *desc, const uint64_t *regs);

static int check_vma(uint64_t want_lo, uint64_t want_hi, const char *want_perm)
{
    FILE *f = fopen(\"/proc/self/maps\", \"r\");
    char line[512];
    int found = 0;

    if (!f) {
        fprintf(stderr, \"cannot open /proc/self/maps\\n\");
        return 0;
    }
    while (fgets(line, sizeof line, f)) {
        unsigned long long lo = 0, hi = 0;
        char perm[8] = {0};

        if (sscanf(line, \"%llx-%llx %7s\", &lo, &hi, perm) == 3) {
            if ((uint64_t)lo == want_lo) {
                if ((uint64_t)hi != want_hi || strncmp(perm, want_perm, 3) != 0) {
                    fprintf(stderr, \"VMA at 0x%\" PRIx64 \": got 0x%llx-0x%llx %s, want 0x%\" PRIx64 \"-0x%\" PRIx64 \" %s\\n\",
                        want_lo, lo, hi, perm, want_lo, want_hi, want_perm);
                    fclose(f);
                    return 0;
                }
                found = 1;
                break;
            }
        }
    }
    fclose(f);
    if (!found) {
        fprintf(stderr, \"VMA starting at 0x%\" PRIx64 \" not found in /proc/self/maps\\n\", want_lo);
        return 0;
    }
    return 1;
}

int main(void)
{
    uint64_t base = ${g_base}ull;
    uint64_t size_16k = ${size_16k}ull;
    uint64_t code_16k = ${code_16k}ull;
    uint64_t want_after = base + size_16k;
    uint64_t got_after = 0;
    uint64_t regs[14];
    uint64_t r1, r2, r3;
    pid_t pid;
    int st = 0;

    if (aot_host_aot_load() != 0) {
        fprintf(stderr, \"aot_host_aot_load failed\\n\");
        return 1;
    }
    if (g_pagesize_calls < 2) {
        fprintf(stderr, \"expected load() and ways_in() to query _SC_PAGESIZE, got %d calls\\n\", g_pagesize_calls);
        return 2;
    }

#if defined(__x86_64__)
    {
        const uint8_t *patched = (const uint8_t *)(uintptr_t)${add_mul_pc}ull;
        int32_t disp = 0;

        if (patched[0] != 0xFF || patched[1] != 0x15) {
            fprintf(stderr, \"ways_in x86 call patch missing\\n\");
            return 3;
        }
        memcpy(&disp, patched + 2, 4);
        got_after = ${add_mul_pc}ull + 6 + (int64_t)disp;
    }
#elif defined(__aarch64__)
    {
        uint32_t insn[2] = {0, 0};
        int64_t imm21;

        memcpy(insn, (const void *)(uintptr_t)${add_mul_pc}ull, 8);
        if ((insn[0] & 0x9F00001Fu) != 0x90000011u || insn[1] != 0xD61F0220u) {
            fprintf(stderr, \"ways_in a64 adrp/br patch missing\\n\");
            return 3;
        }
        imm21 = (int64_t)(((insn[0] >> 29) & 3u) | (((insn[0] >> 5) & 0x7FFFFu) << 2));
        if (imm21 & (1LL << 20))
            imm21 -= (1LL << 21);
        got_after = (${add_mul_pc}ull & ~(uint64_t)4095u) + (uint64_t)(imm21 << 12);
    }
#elif defined(__riscv) && __riscv_xlen == 64
    {
        uint32_t insn[2] = {0, 0};
        int32_t hi20, lo12;

        memcpy(insn, (const void *)(uintptr_t)${add_mul_pc}ull, 8);
        hi20 = (int32_t)(insn[0] & 0xFFFFF000u);
        lo12 = (int32_t)insn[1] >> 20;
        got_after = ${add_mul_pc}ull + (int64_t)hi20 + (int64_t)lo12;
    }
#endif
    if (got_after != want_after || (got_after & 16383u) != 0) {
        fprintf(stderr, \"ways_in slot at 0x%\" PRIx64 \", want 16 KiB aligned 0x%\" PRIx64 \"\\n\", got_after, want_after);
        return 4;
    }

    /* Verify 16 KiB code RX region, writable data region, and 16 KiB ways_in region */
    if (!check_vma(base, base + code_16k, \"r-x\"))
        return 5;
    if (!check_vma(base + code_16k, base + size_16k, \"rw-\"))
        return 6;
#if defined(__x86_64__)
    if (!check_vma(want_after, want_after + 16384u, \"r--\"))
        return 7;
#else
    if (!check_vma(want_after, want_after + 16384u, \"r-x\"))
        return 7;
#endif

    /* Verify cbc_aot_call, shared cbc_aot_home write, and fork() isolation under 16 KiB page size */
    memset(regs, 0, sizeof regs);
    regs[0] = 14;
    regs[1] = 5;
    r1 = cbc_aot_call((const uint8_t *)&cbc_aot_fns[1], regs);
    if ((int)r1 != 52) {
        fprintf(stderr, \"add_mul(14,5)=%\" PRIu64 \" want 52\\n\", r1);
        return 8;
    }

    *(int *)(cbc_aot_home + ${bias_off}) = 100;
    memset(regs, 0, sizeof regs);
    regs[0] = 10;
    regs[1] = 2;
    r2 = cbc_aot_call((const uint8_t *)&cbc_aot_fns[1], regs);
    if ((int)r2 != 132) {
        fprintf(stderr, \"after home write add_mul(10,2)=%\" PRIu64 \" want 132\\n\", r2);
        return 9;
    }

    pid = fork();
    if (pid < 0) {
        fprintf(stderr, \"fork failed\\n\");
        return 10;
    }
    if (pid == 0) {
        uint64_t cr;
        *(int *)(cbc_aot_home + ${bias_off}) = 7;
        cr = cbc_aot_call((const uint8_t *)&cbc_aot_fns[1], regs);
        _exit((int)cr == 39 ? 0 : 42);
    }
    if (waitpid(pid, &st, 0) != pid || !WIFEXITED(st) || WEXITSTATUS(st) != 0) {
        fprintf(stderr, \"fork child failed st=0x%x\\n\", st);
        return 11;
    }
    r3 = cbc_aot_call((const uint8_t *)&cbc_aot_fns[1], regs);
    if ((int)r3 != 132) {
        fprintf(stderr, \"after fork add_mul(10,2)=%\" PRIu64 \" want 132\\n\", r3);
        return 12;
    }

    printf(\"PAGE16K_OK after=0x%\" PRIx64 \"\\n\", got_after);
    return 0;
}
")

set(runner "${OUT}/page16k_runner")
execute_process(
    COMMAND "${CC}" -std=c11 -O1 -Wl,--wrap=sysconf "${harness_c}" "${LIB}" -lm -lpthread -o "${runner}"
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling page16k harness failed (${rc}):\n${o}${e}")
endif()

execute_process(COMMAND "${runner}" OUTPUT_VARIABLE ro ERROR_VARIABLE re RESULT_VARIABLE rc TIMEOUT 30)
if(NOT rc EQUAL 0 OR NOT ro MATCHES "PAGE16K_OK")
    message(FATAL_ERROR "page16k_runner failed (${rc}):\n${ro}${re}")
endif()
