# SPDX-License-Identifier: GPL-3.0-or-later
# The presenter lowered with the unix and vulkan resolutes, run offscreen on
# the real device: what it prints (counts and pixels of the shown frame)
# must be EXPECTED. The frame is left in OUT/present.ppm (and .png when
# a converter is installed). Prints "SKIP: ..." when there is no device.
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> -DVKINC=... -DVKLIB=... -DINPUT="files"
#       -DEXPECTED=gpu.out -DOUT=dir -P gpu.cmake
include(${CMAKE_CURRENT_LIST_DIR}/../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --emit ${OUT}/present.c -R unix,vulkan ${ctil_prefix} ${INPUT}
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed: ${err}")
endif()
set(flags -std=c99 -ffp-contract=off -O2 -Wall -Wextra -Werror -Wno-unused-variable -Wno-unused-label -Wno-unused-parameter
    -Wno-unused-function -Wno-unused-but-set-variable ${cc_prefix})
execute_process(COMMAND ${CC} ${flags} -I${RT}/common -I${RT}/unix -I${RT}/vulkan -I${VKINC}
        ${OUT}/present.c ${RT}/unix/unix.c ${RT}/vulkan/vulkan.c ${RT}/vulkan/present.c ${VKLIB} -lm
        -o ${OUT}/present
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling the presenter failed: ${err}")
endif()
execute_process(COMMAND ${OUT}/present WORKING_DIRECTORY ${OUT}
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
message("${out}${err}")
if(out MATCHES "SKIP: ")
    return()
endif()
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "the presenter failed (${rc})")
endif()
file(READ ${EXPECTED} want)
if(NOT out STREQUAL want)
    file(WRITE ${OUT}/present.got "${out}")
    message(FATAL_ERROR "the shown frame differs from ${EXPECTED}; see ${OUT}/present.got and present.ppm")
endif()
