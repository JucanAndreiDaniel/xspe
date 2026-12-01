# SPDX-License-Identifier: GPL-3.0-or-later
# The build's Vulkan limits (src/isa/vk/limits.lisp, src/isa/vk/README.md "Limits").
# A build is made for one system: its limits are resolved here, at configure
# time, and are constants of the generated code.
#
#   XSPE_VK_LIMITS  device: the values of `vulkaninfo --json` for GPU XSPE_VK_GPU,
#                   checked against the spec (the default when vulkaninfo runs)
#                   spec: the spec's requirements at XSPE_VK_API (any conforming GPU)
#   XSPE_VK_API     the core version the build targets (1.3)
#   XSPE_VK_GPU     vulkaninfo's GPU index (0)
#
# Writes <build>/gen/vklimits.lisp (XSPE_VK_LIMITS_LISP, loaded after
# src/isa/vk/gen/limits.lisp), <build>/gen/vklimits.h (the same values as
# C #defines, in XSPE_GEN_DIR) and, for a device, <build>/gen/vkformats.lisp
# (XSPE_VK_FORMATS_LISP, its format features). The target vk_limits redoes it
# at every build, so a new driver is seen; files change only when the
# values do.
include_guard(GLOBAL)
set(XSPE_VK_API "1.3" CACHE STRING "the Vulkan core version the build targets (its spec requirements apply)")
set(XSPE_VK_GPU 0 CACHE STRING "the GPU (vulkaninfo's index) a device build takes its limits from")
find_program(XSPE_VULKANINFO vulkaninfo)
if(NOT DEFINED CACHE{XSPE_VK_LIMITS})
    set(xspe_vk_default spec)
    if(XSPE_VULKANINFO)
        execute_process(COMMAND ${XSPE_VULKANINFO} --summary RESULT_VARIABLE rc OUTPUT_QUIET ERROR_QUIET)
        if(rc EQUAL 0)
            set(xspe_vk_default device)
        endif()
    endif()
    set(XSPE_VK_LIMITS ${xspe_vk_default} CACHE STRING
        "where the Vulkan limits come from: device (vulkaninfo of XSPE_VK_GPU) or spec (the spec's minimums)")
endif()
set_property(CACHE XSPE_VK_LIMITS PROPERTY STRINGS device spec)
if(NOT XSPE_VK_LIMITS MATCHES "^(device|spec)$")
    message(FATAL_ERROR "XSPE_VK_LIMITS=${XSPE_VK_LIMITS}: device or spec")
endif()
if(XSPE_VK_LIMITS STREQUAL "device" AND NOT XSPE_VULKANINFO)
    message(FATAL_ERROR "XSPE_VK_LIMITS=device needs vulkaninfo (or -DXSPE_VK_LIMITS=spec)")
endif()

set(XSPE_GEN_DIR ${PROJECT_BINARY_DIR}/gen)
set(XSPE_VK_LIMITS_LISP ${XSPE_GEN_DIR}/vklimits.lisp)
set(XSPE_VK_FORMATS_LISP "")
if(XSPE_VK_LIMITS STREQUAL "device")
    set(XSPE_VK_FORMATS_LISP ${XSPE_GEN_DIR}/vkformats.lisp)
endif()
set(xspe_vkdevice_args -DMODE=${XSPE_VK_LIMITS} -DSPEC=${PROJECT_SOURCE_DIR}/src/isa/vk/gen/limits.lisp
    -DAPI=${XSPE_VK_API} -DPREFIX=${XSPE_PREFIX} -DOUT=${XSPE_GEN_DIR}
    -DVULKANINFO=${XSPE_VULKANINFO} -DGPU=${XSPE_VK_GPU} -P ${CMAKE_CURRENT_LIST_DIR}/vkdevice.cmake)
set(xspe_vk_gpu_note "")
if(XSPE_VK_LIMITS STREQUAL "device")
    set(xspe_vk_gpu_note ", GPU ${XSPE_VK_GPU}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} ${xspe_vkdevice_args} COMMAND_ERROR_IS_FATAL ANY)
message(STATUS "Vulkan limits: ${XSPE_VK_LIMITS} (Vulkan ${XSPE_VK_API}${xspe_vk_gpu_note}), ${XSPE_VK_LIMITS_LISP}")
add_custom_target(vk_limits ALL COMMAND ${CMAKE_COMMAND} ${xspe_vkdevice_args}
    COMMENT "Vulkan limits (${XSPE_VK_LIMITS})" VERBATIM)
