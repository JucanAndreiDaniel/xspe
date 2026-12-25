# SPDX-License-Identifier: GPL-3.0-or-later
# Compiles and links the real Vulkan device layer (present.c + vulkan.c) with wayland_raw, wayland_raw_iouring or
# linux_kms (zero WSI, zero libwayland-client, zero SDL 3), verifies dynamic library dependencies, and runs
# against a self-hosted Wayland socketpair server (or missing DRM card refusal for linux_kms).
# cmake -DCC=... -DPREFIX=kit -DRT=<resolute dir> -DGEN=<gen dir> -DT=<tests/window> -DOUT=dir
#       -DHOST=wayland_raw|wayland_raw_iouring|linux_kms -DVKINC=... -DVKLIB=... -DLVP=icd.json -P vkpresent.cmake
cmake_minimum_required(VERSION 3.28)
include(${CMAKE_CURRENT_LIST_DIR}/../prefix.cmake)
set(dir ${OUT}/vkpresent_${HOST})
file(MAKE_DIRECTORY ${dir})
set(wdefs -DCTIL_WINDOW_HOST="${HOST}")
if(HOST STREQUAL "wayland_raw")
    list(APPEND wdefs -DCTIL_WINDOW_WAYLAND -DCTIL_WINDOW_WAYLAND_RAW)
    set(wsrc ${RT}/window/winwlraw.c)
elseif(HOST STREQUAL "wayland_raw_iouring")
    list(APPEND wdefs -DCTIL_WINDOW_WAYLAND -DCTIL_WINDOW_WAYLAND_RAW_IOURING)
    set(wsrc ${RT}/window/winwlraw.c)
elseif(HOST STREQUAL "linux_kms")
    list(APPEND wdefs -DCTIL_WINDOW_KMS -DCTIL_WINDOW_LINUX_KMS)
    set(wsrc ${RT}/window/winkms.c)
else()
    message(FATAL_ERROR "vkpresent.cmake: unknown HOST=${HOST}")
endif()
set(common_flags -std=c99 -O1 -ffp-contract=off -Wall -Wextra -Werror ${cc_prefix} ${wdefs}
    -DCTIL_AUDIO_HOST="none" -DCTIL_AUDIO_NONE -DCTIL_INPUT_HOST="none" -DCTIL_INPUT_NONE
    -DCTIL_FILE_PREAD -I${GEN} -I${RT}/common -I${RT}/unix -I${RT}/vulkan -I${RT}/window -I${VKINC})
execute_process(COMMAND ${CC} ${common_flags}
        ${T}/vkpresent.c ${RT}/vulkan/present.c ${RT}/vulkan/vulkan.c ${RT}/unix/unix.c ${wsrc}
        ${VKLIB} -lm -pthread -o ${dir}/vkpresent
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "vkpresent (${HOST}) compile/link: ${err}")
endif()
find_program(LDD ldd)
if(LDD)
    execute_process(COMMAND ${LDD} ${dir}/vkpresent OUTPUT_VARIABLE ldd_out ERROR_VARIABLE ldd_err RESULT_VARIABLE ldd_rc)
    if(ldd_rc EQUAL 0)
        if(ldd_out MATCHES "libwayland-client" OR ldd_out MATCHES "libSDL3")
            message(FATAL_ERROR "vkpresent (${HOST}) must have zero libwayland-client / SDL 3 deps:\n${ldd_out}")
        endif()
    endif()
endif()
set(env_args --unset=WAYLAND_DISPLAY --unset=WAYLAND_SOCKET --unset=DISPLAY)
if(EXISTS "${LVP}")
    list(APPEND env_args VK_DRIVER_FILES=${LVP} VK_ICD_FILENAMES=${LVP})
endif()
execute_process(COMMAND ${CMAKE_COMMAND} -E env ${env_args} ${dir}/vkpresent
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
message("${out}${err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "vkpresent (${HOST}): exit ${rc}")
endif()
