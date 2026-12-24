# SPDX-License-Identifier: GPL-3.0-or-later
# decode.lisp lowered and compiled once, as lowcmp.cmake does it, then run on streams: MODE random (gen.py's seeds
# FIRST to LAST) and encoded (ffmpeg's libvorbis) judge the samples with vbcmp against libvorbis; fuzz decodes
# changed copies of gen.py's streams, and EDGES streams with headers at an edge; fate decodes the FATE files
# (STREAMS, PCM: lists joined by "+"), whose lines of counts are the golden file.
#
# The tolerances. The samples are floats of full scale 1. libvorbis computes the same sums in another order (its own
# MDCT, and where it is built so, -ffast-math), so the results differ by the rounding of single floats. A type 1
# floor gives differences near 1e-7 (-140 dB) and a type 0 floor, whose curve is the exponential of a quotient, up to
# 2.5e-5 on the FATE streams of real encoders. The bounds are 5e-5 and, for the root mean square, 5e-6 there; 1e-4
# for the random streams, whose floors are ill-conditioned and whose residues reach far past full scale (where a
# difference is relative to the loudest sample around it). One step of 16-bit output is 3.1e-5.
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> -DOUT=<dir> -DNAME=... -DINPUT="a;b" -DVBCMP=<vbcmp> -DMODE=... -P run.cmake
cmake_minimum_required(VERSION 3.28)
if(CTIL_OPTS)
    list(APPEND CTIL ${CTIL_OPTS})
endif()
include(${CMAKE_CURRENT_LIST_DIR}/../../caches.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../prefix.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../goldcmp.cmake)
set(dir ${OUT}/${NAME}.d)
file(MAKE_DIRECTORY ${dir})
execute_process(COMMAND ${CTIL} --emit ${dir}/${NAME}.c ${ctil_cache_args} ${ctil_prefix} ${INPUT}
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed: ${err}")
endif()
xspe_cc_build(${dir}/${NAME}${host_exe}
    FLAGS -std=c99 -ffp-contract=off -O2 -Wall -Wextra -Werror -Wno-unused-variable -Wno-unused-label
        -Wno-unused-parameter -Wno-unused-function -Wno-unused-but-set-variable ${cc_prefix} ${host_inc}
    SOURCES ${dir}/${NAME}.c ${host_src}
    LINK ${host_libs})

# run the decoder -> its standard output in OUTVAR (FILE: written there)
function(decode outvar file)
    if(file)
        execute_process(COMMAND ${dir}/${NAME}${host_exe} ${ARGN} OUTPUT_FILE ${file} ERROR_VARIABLE err
            RESULT_VARIABLE rc)
        set(out "")
    else()
        execute_process(COMMAND ${dir}/${NAME}${host_exe} ${ARGN} OUTPUT_VARIABLE out ERROR_VARIABLE err
            RESULT_VARIABLE rc)
    endif()
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "the decoder failed (${rc}) on: ${ARGN}\n${out}${err}")
    endif()
    set(${outvar} "${out}" PARENT_SCOPE)
endfunction()

# the stream's samples against libvorbis's, or a failure that names it
function(judge ogg max rms)
    decode(ignored ${dir}/ours.f32 f32 ${ogg})
    execute_process(COMMAND ${VBCMP} ${ogg} ${dir}/ours.f32 ${max} ${rms} OUTPUT_VARIABLE out ERROR_VARIABLE out
        RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        decode(info "" info ${ogg})
        message(FATAL_ERROR "${ogg} differs from libvorbis (${rc}): ${out}${info}")
    endif()
endfunction()

function(generate seed)
    execute_process(COMMAND ${PYTHON} -I ${GEN} ${seed} ${dir}/s.ogg ERROR_VARIABLE err RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "gen.py ${seed} failed: ${err}")
    endif()
endfunction()

if(MODE STREQUAL "random")
    foreach(seed RANGE ${FIRST} ${LAST})
        generate(${seed})
        judge(${dir}/s.ogg 1e-4 1e-4)
    endforeach()
    message(STATUS "${NAME}: seeds ${FIRST} to ${LAST} match libvorbis")
elseif(MODE STREQUAL "encoded")
    set(count 0)
    set(chain "")
    foreach(rate 8000 16000 22050 44100 48000 96000)
        foreach(channels 1 2 3 6 8)
            foreach(quality -1 4 10)
                set(ogg ${dir}/${rate}-${channels}-${quality}.ogg)
                execute_process(COMMAND ${FFMPEG} -v error -y -f lavfi
                    -i "aevalsrc=exprs='0.5*sin(2*PI*440*t)*lt(mod(t,0.3),0.2)+0.4*(random(0)-0.5)*gt(mod(t,0.25),0.2)':s=${rate}:d=0.7"
                    -ac ${channels} -c:a libvorbis -q:a ${quality} ${ogg}
                    ERROR_VARIABLE err RESULT_VARIABLE rc)
                # libvorbis has no mode for some rates, channels and qualities
                if(rc EQUAL 0)
                    judge(${ogg} 5e-5 5e-6)
                    math(EXPR count "${count} + 1")
                    if(channels EQUAL 2 AND quality EQUAL 4)
                        list(APPEND chain ${ogg})
                    endif()
                endif()
            endforeach()
        endforeach()
    endforeach()
    if(count LESS 40)
        message(FATAL_ERROR "ffmpeg made only ${count} streams")
    endif()
    # logical streams one after another, of other rates and block sizes (chaining)
    execute_process(COMMAND ${CMAKE_COMMAND} -E cat ${chain} OUTPUT_FILE ${dir}/chain.ogg RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "the streams could not be joined")
    endif()
    judge(${dir}/chain.ogg 5e-5 5e-6)
    message(STATUS "${NAME}: ${count} streams of libvorbis's encoder and their chain match libvorbis")
elseif(MODE STREQUAL "fuzz")
    # a stream cut inside its last page says so once and ends
    generate(${FIRST})
    decode(out "" cut 1 ${dir}/s.ogg)
    if(NOT out MATCHES " 1 faults")
        message(FATAL_ERROR "a cut stream: ${out}")
    endif()
    foreach(seed RANGE ${FIRST} ${LAST})
        generate(${seed})
        decode(out "" fuzz ${seed} ${dir}/s.ogg 500)
        if(NOT out MATCHES "^500 changed streams decoded to their end")
            message(FATAL_ERROR "seed ${seed}: ${out}")
        endif()
    endforeach()
    # headers at an edge: the refusals that a changed bit seldom reaches
    execute_process(COMMAND ${PYTHON} -I ${GEN} ${FIRST} ${dir}/edge ${EDGES} ERROR_VARIABLE err RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "gen.py ${FIRST} ${EDGES} failed: ${err}")
    endif()
    math(EXPR last "${EDGES} - 1")
    set(seen "")
    foreach(i RANGE ${last})
        decode(out "" info ${dir}/edge${i}.ogg)
        if(out MATCHES "^refused: ([0-9]+)")
            list(APPEND seen ${CMAKE_MATCH_1})
        elseif(out MATCHES " samples, ")
            list(APPEND seen decoded)
        else()
            message(FATAL_ERROR "edge${i}.ogg: ${out}")
        endif()
        file(REMOVE ${dir}/edge${i}.ogg)
    endforeach()
    # the codes of src/lib/vorbis/bits.lisp for a header, a version, a codebook, a floor, a residue, a mapping
    foreach(want decoded 3 4 6 8 9 10)
        if(NOT want IN_LIST seen)
            message(FATAL_ERROR "none of the ${EDGES} streams with an edge gave ${want}")
        endif()
    endforeach()
    message(STATUS "${NAME}: every changed stream decoded to its end")
elseif(MODE STREQUAL "fate")
    string(REPLACE "+" ";" STREAMS "${STREAMS}")
    string(REPLACE "+" ";" PCM "${PCM}")
    set(text "")
    foreach(ogg ${STREAMS})
        get_filename_component(name ${ogg} NAME)
        decode(info "" info ${ogg})
        string(APPEND text "${name}: ${info}")
        if(REFERENCE)
            judge(${ogg} 5e-5 5e-6)
        endif()
    endforeach()
    foreach(pair ${PCM})
        string(REPLACE "|" ";" pair "${pair}")
        list(GET pair 0 ogg)
        list(GET pair 1 pcm)
        get_filename_component(name ${ogg} NAME)
        decode(ignored ${dir}/ours.s16 s16 ${ogg})
        # 6.ogg's reference is in WAV's channel order and keeps the last packet's samples past the end (FATE's
        # SIZE_TOLERANCE for it): 4974 more
        set(layout)
        if(name STREQUAL "6.ogg")
            set(layout 6 4974)
        endif()
        execute_process(COMMAND ${VBCMP} -s16 ${pcm} ${dir}/ours.s16 ${layout} OUTPUT_VARIABLE out
            ERROR_VARIABLE out RESULT_VARIABLE rc)
        if(NOT rc EQUAL 0)
            message(FATAL_ERROR "${name} differs from FATE's PCM: ${out}")
        endif()
        string(APPEND text "${name} against FATE's PCM: within 1 of each sample\n")
    endforeach()
    golden_check("${text}" "${EXPECTED}")
endif()
file(REMOVE ${dir}/ours.f32 ${dir}/ours.s16)
