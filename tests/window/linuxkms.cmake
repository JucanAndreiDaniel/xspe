# SPDX-License-Identifier: GPL-3.0-or-later
# Self-hosted atomic KMS test for XSPE_WINDOW_HOST=linux_kms (linuxkms.c + winkms.c + kmsat.c): no compositor, no
# real DRM device.
# cmake -DCC=... -DRT=<resolute dir> -DT=<tests/window> -DOUT=dir -DVKINC=... -P linuxkms.cmake
cmake_minimum_required(VERSION 3.28)
set(dir ${OUT}/linux_kms)
file(MAKE_DIRECTORY ${dir})
set(vkflags -DCTIL_WINDOW_NO_VULKAN)
if(VKINC AND EXISTS "${VKINC}/vulkan/vulkan.h")
    set(vkflags -I${VKINC})
endif()
execute_process(COMMAND ${CC} -std=c99 -O1 -Wall -Wextra -Werror -DCTIL_PREFIX=t_ -DCTIL_WINDOW_HOST="linux_kms"
        -DCTIL_WINDOW_KMS -DCTIL_WINDOW_LINUX_KMS ${vkflags} -I${RT}/common -I${RT}/window
        ${T}/linuxkms.c ${RT}/window/window.c -o ${dir}/linuxkms
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "linuxkms.c: ${err}")
endif()
execute_process(COMMAND ${dir}/linuxkms
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 30)
message("${out}${err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "window_linux_kms: exit ${rc}")
endif()
