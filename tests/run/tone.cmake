# SPDX-License-Identifier: GPL-3.0-or-later
# A kit's sound as the host gets it: IMAGE plays one tone and turns it off after some thirty frames. FRAMES frames of the
# kit go to a file (--audio-out), and tone.py counts the pitch, HZ, and wants silence after it.
# cmake -DKIT=<kit> -DIMAGE=<image> -DHZ=<pitch> -DFRAMES=<n> -DPYTHON=... -DOUT=dir -P tone.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${KIT} --headless --no-gpu --deterministic --frames ${FRAMES} --audio-out ${OUT}/tone.raw ${IMAGE}
    WORKING_DIRECTORY ${OUT} OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 120)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "the kit ended with ${rc}:\n${out}${err}")
endif()
execute_process(COMMAND ${PYTHON} ${CMAKE_CURRENT_LIST_DIR}/tone.py ${OUT}/tone.raw ${HZ}
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "${out}${err}")
endif()
message("${out}")
