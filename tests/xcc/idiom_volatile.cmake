# SPDX-License-Identifier: GPL-3.0-or-later
# Regression test for #5116: volatile loops must never be lowered to wide vector/block idioms
# in cbcaot (both top-tested and bottom-tested), while non-volatile loops still vectorize.
# cmake -DXCC=... [-DCBCAOT=...] [-DOBJDUMP=...] -DLIBC=... -DSRC=... -DOUT=... -P idiom_volatile.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE "${OUT}")
file(MAKE_DIRECTORY "${OUT}")

set(ENV{PATH} "/nonexistent")

# 1. Standalone execution at -O0, -O2, and -O2 -g (exercises CBCVOL01 alone and with CBCLINE1)
foreach(cfg O0 O2 O2g)
    set(flags -O2)
    if(cfg STREQUAL "O0")
        set(flags -O0)
    elseif(cfg STREQUAL "O2g")
        set(flags -O2 -g)
    endif()
    execute_process(COMMAND "${XCC}" ${flags} --standalone "${SRC}" -o "${OUT}/idiom_vol_${cfg}"
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "xcc ${flags} --standalone idiom_volatile.c failed (${rc}):\n${o}${e}")
    endif()
    execute_process(COMMAND "${OUT}/idiom_vol_${cfg}"
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc TIMEOUT 30)
    if(NOT rc EQUAL 0 OR NOT o STREQUAL "idiom_volatile ok\n")
        message(FATAL_ERROR "idiom_vol_${cfg} failed (${rc}):\n${o}${e}")
    endif()
endforeach()

if(NOT CBCAOT OR NOT LIBC)
    return()
endif()

set(lib)
foreach(f start.c sys.c malloc.c)
    list(APPEND lib "${LIBC}/${f}")
endforeach()

# 2. Non-native --exe image keeps flags == 0 (CBCVOL01 is native-only so cbc interpreter stays compatible)
execute_process(COMMAND "${XCC}" -O2 --exe "${OUT}/idiom_nonnative.cbc" "${SRC}" ${lib}
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -O2 --exe idiom_volatile.c failed (${rc}):\n${o}${e}")
endif()
file(READ "${OUT}/idiom_nonnative.cbc" nonnative_flags OFFSET 32 LIMIT 8 HEX)
if(NOT nonnative_flags STREQUAL "0000000000000000")
    message(FATAL_ERROR "non-native CBCEXE04 flags must stay 0, got 0x${nonnative_flags}")
endif()

# 3. Native --exe image (with and without -g) lowers cleanly with cbcaot
execute_process(COMMAND "${XCC}" -O2 --native --exe "${OUT}/idiom_vol.cbc" "${SRC}" ${lib}
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -O2 --native --exe idiom_volatile.c failed (${rc}):\n${o}${e}")
endif()
execute_process(COMMAND "${XCC}" -O2 -g --native --exe "${OUT}/idiom_vol_g.cbc" "${SRC}" ${lib}
    OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xcc -O2 -g --native --exe idiom_volatile.c failed (${rc}):\n${o}${e}")
endif()
execute_process(COMMAND "${CBCAOT}" "${OUT}/idiom_vol_g.cbc"
    OUTPUT_FILE "${OUT}/idiom_vol_g.o" ERROR_VARIABLE e RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cbcaot failed on -g CBCVOL01+CBCLINE1 image (${rc}):\n${e}")
endif()

# 4. Disassembly check under both SSE2 and AVX2: volatile loops stay scalar, plain loops vectorize
if(OBJDUMP)
    set(vec_re "(movdqu|vmovdqu|movups|vmovups|movdqa|vmovdqa|psadbw|vpsadbw|pcmpeqb|vpcmpeqb|pmovmskb|vpmovmskb|pbroadcastb|vpbroadcastb|punpck|vpunpck|paddd|vpaddd|rep movs|rep stos)")
    foreach(mode sse2 avx2)
        set(extra)
        if(mode STREQUAL "avx2")
            set(extra "--features=avx,avx2")
        endif()
        execute_process(COMMAND "${CBCAOT}" ${extra} "${OUT}/idiom_vol.cbc"
            OUTPUT_FILE "${OUT}/idiom_vol_${mode}.o" ERROR_VARIABLE e RESULT_VARIABLE rc)
        if(NOT rc EQUAL 0)
            message(FATAL_ERROR "cbcaot ${extra} failed (${rc}):\n${e}")
        endif()
        execute_process(COMMAND "${OBJDUMP}" -d --no-show-raw-insn "${OUT}/idiom_vol_${mode}.o"
            OUTPUT_VARIABLE dis ERROR_VARIABLE de RESULT_VARIABLE drc)
        if(NOT drc EQUAL 0)
            message(FATAL_ERROR "${OBJDUMP} failed on idiom_vol_${mode}.o (${drc}):\n${de}")
        endif()

        foreach(fn cf_vol vf_vol cf_vol_dw vf_vol_dw fill_vol scan_vol)
            string(FIND "${dis}" "<${fn}.cbc>:\n" at)
            if(at LESS 0)
                message(FATAL_ERROR "${mode}: object missing function <${fn}.cbc>")
            endif()
            string(SUBSTRING "${dis}" ${at} -1 body)
            string(FIND "${body}" "\n\n" end)
            if(end GREATER 0)
                string(SUBSTRING "${body}" 0 ${end} body)
            endif()
            if(body MATCHES "${vec_re}")
                message(FATAL_ERROR "${mode}: volatile function ${fn} was vectorized by idiom synthesis:\n${body}")
            endif()
        endforeach()

        foreach(fn cf_plain vf_plain cf_plain_dw vf_plain_dw fill_plain scan_plain)
            string(FIND "${dis}" "<${fn}.cbc>:\n" at)
            if(at LESS 0)
                message(FATAL_ERROR "${mode}: object missing control function <${fn}.cbc>")
            endif()
            string(SUBSTRING "${dis}" ${at} -1 body)
            string(FIND "${body}" "\n\n" end)
            if(end GREATER 0)
                string(SUBSTRING "${body}" 0 ${end} body)
            endif()
            if(NOT body MATCHES "${vec_re}")
                message(FATAL_ERROR "${mode}: non-volatile control function ${fn} did not vectorize:\n${body}")
            endif()
        endforeach()
    endforeach()
endif()
