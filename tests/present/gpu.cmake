# SPDX-License-Identifier: GPL-3.0-or-later
# The presenter lowered with the unix and vulkan resolutes, run offscreen on
# the real device: what it prints (counts and pixels of the shown frame)
# must be EXPECTED. The frame is left in OUT/present.ppm (and .png when
# a converter is installed). Prints "SKIP: ..." when there is no device.
# With -DVALIDATE=ON it runs under the Khronos validation layer where that
# is installed, and any message of the layer fails it.
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> -DVKINC=... -DVKLIB=... -DINPUT="files"
#       -DEXPECTED=gpu.out -DOUT=dir [-DVALIDATE=ON] -P gpu.cmake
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
        ${OUT}/present.c ${RT}/unix/unix.c ${RT}/unix/media.c ${RT}/vulkan/vulkan.c ${RT}/vulkan/present.c ${VKLIB} -lm -pthread
        -o ${OUT}/present
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling the presenter failed: ${err}")
endif()
set(run ${OUT}/present)
if(VALIDATE)
    # where the loader looks for explicit layers
    set(dirs $ENV{VK_LAYER_PATH} $ENV{VK_ADD_LAYER_PATH})
    if(DEFINED ENV{XDG_DATA_HOME})
        list(APPEND dirs $ENV{XDG_DATA_HOME}/vulkan/explicit_layer.d)
    else()
        list(APPEND dirs $ENV{HOME}/.local/share/vulkan/explicit_layer.d)
    endif()
    set(data $ENV{XDG_DATA_DIRS})
    if(NOT data)
        set(data /usr/local/share:/usr/share)
    endif()
    string(REPLACE ":" ";" data "${data}")
    foreach(d ${data})
        list(APPEND dirs ${d}/vulkan/explicit_layer.d)
    endforeach()
    list(APPEND dirs /etc/xdg/vulkan/explicit_layer.d /etc/vulkan/explicit_layer.d)
    string(REPLACE ":" ";" dirs "${dirs}")
    set(layer "")
    foreach(d ${dirs})
        if(EXISTS ${d}/VkLayer_khronos_validation.json)
            set(layer ${d}/VkLayer_khronos_validation.json)
            break()
        endif()
    endforeach()
    if(layer)
        set(run ${CMAKE_COMMAND} -E env VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation ${OUT}/present)
    else()
        message("NOTE: no Khronos validation layer (VkLayer_khronos_validation.json) in ${dirs}: run without it")
    endif()
endif()
execute_process(COMMAND ${run} WORKING_DIRECTORY ${OUT}
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
message("${out}${err}")
if(out MATCHES "SKIP: ")
    return()
endif()
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "the presenter failed (${rc})")
endif()
if(VALIDATE)
    string(REGEX MATCHALL "Validation (Error|Warning)" said "${out}${err}")
    list(LENGTH said n)
    if(n GREATER 0)
        file(WRITE ${OUT}/present.got "${out}${err}")
        message(FATAL_ERROR "the validation layer (${layer}) said ${n} errors or warnings; see ${OUT}/present.got")
    endif()
endif()
file(READ ${EXPECTED} want)
if(NOT out STREQUAL want)
    file(WRITE ${OUT}/present.got "${out}")
    message(FATAL_ERROR "the shown frame differs from ${EXPECTED}; see ${OUT}/present.got and present.ppm")
endif()
