# SPDX-License-Identifier: GPL-3.0-or-later
# The Vorbis decoder (src/lib/vorbis) and the Ogg demultiplexer (src/lib/ogg.lisp), lowered (and in ECL under the
# oracle): each part and each refusal (units.lisp); with Python, streams made at test time decoded and, where the
# host has libvorbis, judged against it (run.cmake), and changed streams that must not trap nor reach outside the
# file, the packet or the samples (guard.lisp). With
# XSPE_VORBIS_VECTORS (cmake/vorbis.cmake), FFmpeg's FATE samples.
set(vorbis_lisp ${XSPE_CORE} ${XSPE_LIB} ${XSPE_OGG} ${XSPE_VORBIS})
xspe_lower_run(vorbis_units vorbis_units ${vorbis_lisp} ${CMAKE_CURRENT_LIST_DIR}/units.lisp)
find_package(PkgConfig QUIET)
if(PkgConfig_FOUND)
    pkg_check_modules(XSPE_VORBIS_REF QUIET IMPORTED_TARGET vorbis ogg)
endif()
# vbcmp: the judge. Without libvorbis it only compares 16-bit samples with a reference file
add_executable(vbcmp ${CMAKE_CURRENT_LIST_DIR}/vbcmp.c)
if(TARGET PkgConfig::XSPE_VORBIS_REF)
    target_link_libraries(vbcmp PRIVATE PkgConfig::XSPE_VORBIS_REF m)
else()
    target_compile_definitions(vbcmp PRIVATE VBCMP_NO_REFERENCE)
    target_link_libraries(vbcmp PRIVATE m)
endif()
set(vorbis_args -DCTIL=$<TARGET_FILE:ctil> "${xspe_test_caches}" -DPREFIX=${XSPE_PREFIX} "${XSPE_CC_ARG}"
    -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/lower -DVBCMP=$<TARGET_FILE:vbcmp>)
set(vorbis_input ${vorbis_lisp} ${CMAKE_CURRENT_LIST_DIR}/decode.lisp)
# the same with each access of the demultiplexer and the decoder checked
set(vorbis_guarded ${XSPE_CORE} ${XSPE_LIB} ${CMAKE_CURRENT_LIST_DIR}/guard.lisp ${XSPE_OGG} ${XSPE_VORBIS}
    ${CMAKE_CURRENT_LIST_DIR}/decode.lisp)
function(xspe_vorbis_test name)
    set(input ${vorbis_input})
    if(name STREQUAL "vorbis_fuzz")
        set(input ${vorbis_guarded})
    endif()
    add_test(NAME ${name}
        COMMAND ${CMAKE_COMMAND} ${vorbis_args} -DNAME=${name} -DCTIL_OPTS=@${xspe_ctil_optdir}/${name}.rsp "-DINPUT=${input}" ${ARGN}
            -P ${CMAKE_CURRENT_FUNCTION_LIST_DIR}/run.cmake)
    set_tests_properties(${name} PROPERTIES LABELS "golden;vorbis")
endfunction()
find_package(Python3 COMPONENTS Interpreter QUIET)
if(Python3_Interpreter_FOUND)
    set(vorbis_gen -DPYTHON=${Python3_EXECUTABLE} -DGEN=${CMAKE_CURRENT_LIST_DIR}/gen.py)
    # 400 random streams against libvorbis: every block size, both floor types, the three residue types
    if(TARGET PkgConfig::XSPE_VORBIS_REF)
        xspe_vorbis_test(vorbis_random -DMODE=random -DFIRST=1 -DLAST=400 ${vorbis_gen})
    endif()
    xspe_vorbis_test(vorbis_fuzz -DMODE=fuzz -DFIRST=1 -DLAST=12 -DEDGES=400 ${vorbis_gen})
endif()
# streams that libvorbis's encoder makes through ffmpeg, at rates and channel counts that choose its block sizes
find_program(XSPE_FFMPEG ffmpeg)
if(XSPE_FFMPEG AND TARGET PkgConfig::XSPE_VORBIS_REF)
    execute_process(COMMAND ${XSPE_FFMPEG} -hide_banner -encoders OUTPUT_VARIABLE vorbis_encoders ERROR_QUIET)
    if(vorbis_encoders MATCHES "libvorbis")
        xspe_vorbis_test(vorbis_encoded -DMODE=encoded -DFFMPEG=${XSPE_FFMPEG})
    endif()
endif()
if(XSPE_VORBIS_STREAMS)
    list(JOIN XSPE_VORBIS_STREAMS "+" vorbis_streams)
    list(JOIN XSPE_VORBIS_PCM "+" vorbis_pcm)
    set(vorbis_reference 0)
    if(TARGET PkgConfig::XSPE_VORBIS_REF)
        set(vorbis_reference 1)
    endif()
    xspe_vorbis_test(vorbis_fate -DMODE=fate "-DSTREAMS=${vorbis_streams}" "-DPCM=${vorbis_pcm}"
        -DREFERENCE=${vorbis_reference} -DEXPECTED=${XSPE_GOLDEN_DIR}/vorbis_fate.out ${xspe_golden_args})
endif()
