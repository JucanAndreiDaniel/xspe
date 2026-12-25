# SPDX-License-Identifier: GPL-3.0-or-later
# The build's Vulkan limits (src/isa/vk/limits.lisp, src/isa/vk/README.md "Limits").
# A build is made for one system: its limits are resolved here, at configure
# time, and are constants of the generated code.
#
#   XSPE_VK_LIMITS  auto (the default): try device via `vulkaninfo --json` for GPU
#                   XSPE_VK_GPU; if vulkaninfo is absent or fails to query a conforming
#                   device, fall back cleanly to spec without ending the build; but a
#                   build with a driver (XSPE_VK_ICD) that gives no device now is an error
#                   device: the values of `vulkaninfo --json` for GPU XSPE_VK_GPU,
#                   checked against the spec (strict: fails if vulkaninfo is absent)
#                   spec: the spec's requirements at XSPE_VK_API (any conforming GPU)
#                   profile: the Vulkan profile XSPE_VK_PROFILE (src/isa/vk/profiles), a
#                   baseline with no probe; dynamic: the spec's requirements for the plans,
#                   the run's device in vklimits.h (docs/build-models.md, "GPU").
#                   XSPE_GPU_MODEL (cmake/buildmodel.cmake) gives the default.
#   XSPE_VK_API     the core version the build targets (1.3)
#   XSPE_VK_GPU     vulkaninfo's GPU index (0), among XSPE_VK_ICD's GPUs when that is set
#   XSPE_VK_ICD     the ICD manifest of the build's GPU: vulkaninfo, the build and the
#                   tests see that driver alone (cmake/vkgpuid.cmake, which pins it)
#   XSPE_VK_DRIVER  the driver the Vulkan driver bans (tools/ctil/resolute/vulkan/bans.h)
#                   are matched against: empty (the default), the build's device's
#                   driver as vulkaninfo reports it; or "NAME VERSION" (nvidia 621.01)
#
# Writes <build>/gen/vklimits.lisp (XSPE_VK_LIMITS_LISP, loaded after
# src/isa/vk/gen/limits.lisp), <build>/gen/vklimits.h (the same values as
# C #defines, in XSPE_GEN_DIR) and, for a device, <build>/gen/vkformats.lisp
# (XSPE_VK_FORMATS_LISP, its format features). The target vk_limits redoes it
# at every build, so a new driver is seen; files change only when the
# values do.
include_guard(GLOBAL)
set(XSPE_VK_API "1.3" CACHE STRING "the Vulkan core version the build targets (its spec requirements apply)")
set(xspe_vk_gpu_doc "the GPU (vulkaninfo's index) a device build takes its limits from: among XSPE_VK_ICD's devices when that is set")
set(XSPE_VK_GPU 0 CACHE STRING "${xspe_vk_gpu_doc}")
set(XSPE_VK_DRIVER "" CACHE STRING
    "the driver the Vulkan bans are matched against, \"NAME VERSION\" (nvidia 621.01); empty: the build's device's")
# the driver of the build's GPU (cmake/vkgpuid.cmake): every probe, build step and test sees it alone
set(xspe_vk_icd_doc "the Vulkan ICD manifest (JSON) of the build's GPU: probes and tests see this driver alone, XSPE_VK_GPU counts its devices")
set(XSPE_VK_ICD "" CACHE FILEPATH "${xspe_vk_icd_doc}")
include(${CMAKE_CURRENT_LIST_DIR}/vkgpuid.cmake)
if(NOT XSPE_VK_ICD)
    # the loader told to read one manifest at the first configure: that is the build's driver
    set(xspe_vk_env_icd "$ENV{VK_DRIVER_FILES}")
    if(xspe_vk_env_icd STREQUAL "")
        set(xspe_vk_env_icd "$ENV{VK_ICD_FILENAMES}")
    endif()
    if(NOT xspe_vk_env_icd STREQUAL "" AND NOT xspe_vk_env_icd MATCHES "[:;]" AND NOT IS_DIRECTORY "${xspe_vk_env_icd}"
            AND EXISTS "${xspe_vk_env_icd}")
        set(XSPE_VK_ICD "${xspe_vk_env_icd}" CACHE FILEPATH "${xspe_vk_icd_doc}" FORCE)
        message(STATUS "Vulkan GPU: XSPE_VK_ICD=${XSPE_VK_ICD}, the one driver VK_DRIVER_FILES names")
    endif()
endif()
if(XSPE_VK_ICD AND NOT EXISTS "${XSPE_VK_ICD}")
    message(FATAL_ERROR "XSPE_VK_ICD=${XSPE_VK_ICD} does not exist (an ICD manifest, such as "
        "/usr/local/share/vulkan/icd.d/lvp_icd.x86_64.json)")
endif()
find_program(XSPE_VULKANINFO vulkaninfo)
set(XSPE_VK_LIMITS auto CACHE STRING
    "where the Vulkan limits come from: auto (device when vulkaninfo succeeds, else spec), device, spec, profile or dynamic")
set_property(CACHE XSPE_VK_LIMITS PROPERTY STRINGS auto device spec profile dynamic)
if(NOT XSPE_VK_LIMITS MATCHES "^(auto|device|spec|profile|dynamic)$")
    message(FATAL_ERROR "XSPE_VK_LIMITS=${XSPE_VK_LIMITS}: auto, device, spec, profile or dynamic")
endif()
set(xspe_vk_profile_args)
if(XSPE_VK_LIMITS STREQUAL "profile")
    if(NOT XSPE_VK_PROFILE OR NOT EXISTS ${PROJECT_SOURCE_DIR}/src/isa/vk/profiles/${XSPE_VK_PROFILE}.json)
        file(GLOB xspe_vk_profiles RELATIVE ${PROJECT_SOURCE_DIR}/src/isa/vk/profiles
            ${PROJECT_SOURCE_DIR}/src/isa/vk/profiles/*.json)
        list(TRANSFORM xspe_vk_profiles REPLACE "\\.json$" "")
        message(FATAL_ERROR "XSPE_VK_LIMITS=profile: XSPE_VK_PROFILE=${XSPE_VK_PROFILE} is not one of "
            "src/isa/vk/profiles (${xspe_vk_profiles})")
    endif()
    set(xspe_vk_profile_args -DPROFILE=${XSPE_VK_PROFILE} -DPROFILES=${PROJECT_SOURCE_DIR}/src/isa/vk/profiles)
endif()
if(XSPE_VK_LIMITS STREQUAL "device" AND NOT XSPE_VULKANINFO)
    message(FATAL_ERROR "XSPE_VK_LIMITS=device needs vulkaninfo (or -DXSPE_VK_LIMITS=spec or auto)")
endif()

set(XSPE_GEN_DIR ${PROJECT_BINARY_DIR}/gen)
set(XSPE_VK_LIMITS_LISP ${XSPE_GEN_DIR}/vklimits.lisp)
set(xspe_vk_bans_args -DBANS=${PROJECT_SOURCE_DIR}/tools/ctil/resolute/vulkan/bans.h
    -DSRC=${PROJECT_SOURCE_DIR} -DSYSTEM=${CMAKE_SYSTEM_NAME})
set_property(DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    ${PROJECT_SOURCE_DIR}/tools/ctil/resolute/vulkan/bans.h)

# Resolve XSPE_VK_LIMITS -> XSPE_VK_LIMITS_IS (device, spec, profile, or dynamic).
# Under auto, try device; any failure (missing vulkaninfo, no GPU, driver error, below spec) falls back cleanly to spec.
set(XSPE_VK_LIMITS_IS ${XSPE_VK_LIMITS})
if(XSPE_VK_LIMITS STREQUAL "auto")
    set(xspe_vk_auto_why "")
    set(xspe_vk_try_icd "${XSPE_VK_ICD}")
    set(xspe_vk_try_gpu "${XSPE_VK_GPU}")
    set(xspe_vk_try_pin "")
    set(xspe_vk_try_pin_index "")
    set(xspe_vk_try_pin_name "")
    if(NOT XSPE_VULKANINFO)
        set(xspe_vk_auto_why "vulkaninfo not found")
    else()
        xspe_vk_summary(xspe_vk_probe ${XSPE_VULKANINFO} "${xspe_vk_try_icd}")
        if(NOT xspe_vk_probe_ok)
            set(xspe_vk_auto_why "vulkaninfo --summary failed (${xspe_vk_probe_rc})")
        elseif(xspe_vk_probe_count EQUAL 0 OR NOT xspe_vk_try_gpu LESS xspe_vk_probe_count)
            set(xspe_vk_auto_why "vulkaninfo found ${xspe_vk_probe_count} GPU(s), XSPE_VK_GPU=${xspe_vk_try_gpu}")
        else()
            if(NOT xspe_vk_try_icd AND NOT WIN32 AND NOT APPLE)
                xspe_vk_icd_manifests(xspe_vk_manifests)
                xspe_vk_pin_find(${XSPE_VULKANINFO} ${xspe_vk_try_gpu} "${xspe_vk_manifests}"
                    xspe_vk_try_pin xspe_vk_try_pin_index xspe_vk_try_pin_name)
                if(xspe_vk_try_pin)
                    set(xspe_vk_try_icd "${xspe_vk_try_pin}")
                    set(xspe_vk_try_gpu "${xspe_vk_try_pin_index}")
                endif()
            endif()
            set(xspe_vk_try_args -DMODE=device -DSPEC=${PROJECT_SOURCE_DIR}/src/isa/vk/gen/limits.lisp
                -DAPI=${XSPE_VK_API} -DPREFIX=${XSPE_PREFIX} -DOUT=${XSPE_GEN_DIR}
                -DVULKANINFO=${XSPE_VULKANINFO} -DGPU=${xspe_vk_try_gpu} "-DICD=${xspe_vk_try_icd}"
                ${xspe_vk_bans_args} "-DDRIVER=${XSPE_VK_DRIVER}"
                -P ${CMAKE_CURRENT_LIST_DIR}/vkdevice.cmake)
            execute_process(COMMAND ${CMAKE_COMMAND} -DSAY=ON ${xspe_vk_try_args}
                RESULT_VARIABLE xspe_vk_try_rc ERROR_VARIABLE xspe_vk_try_err)
            if(xspe_vk_try_rc EQUAL 0)
                set(XSPE_VK_LIMITS_IS device)
                if(xspe_vk_try_pin)
                    message(STATUS "Vulkan GPU: GPU ${XSPE_VK_GPU} of all drivers, ${xspe_vk_try_pin_name}, is GPU "
                        "${xspe_vk_try_pin_index} of ${xspe_vk_try_pin}: XSPE_VK_ICD and XSPE_VK_GPU pinned to it")
                    set(XSPE_VK_ICD "${xspe_vk_try_pin}" CACHE FILEPATH "${xspe_vk_icd_doc}" FORCE)
                    set(XSPE_VK_GPU ${xspe_vk_try_pin_index} CACHE STRING "${xspe_vk_gpu_doc}" FORCE)
                elseif(NOT XSPE_VK_ICD AND NOT WIN32 AND NOT APPLE)
                    message(WARNING "Vulkan GPU: GPU ${XSPE_VK_GPU} (${xspe_vk_try_pin_name}) is in none of the ICD manifests "
                        "${xspe_vk_manifests}; the probes and the tests see every driver (-DXSPE_VK_ICD=<manifest> pins one)")
                endif()
            else()
                string(STRIP "${xspe_vk_try_err}" xspe_vk_try_err)
                string(REPLACE "\n" " " xspe_vk_try_err "${xspe_vk_try_err}")
                set(xspe_vk_auto_why "device probe failed (${xspe_vk_try_err})")
            endif()
        endif()
    endif()
    if(NOT XSPE_VK_LIMITS_IS STREQUAL "device")
        if(XSPE_VK_ICD)
            # the tree is one GPU's: the spec's limits, no bans and a generic cost model in the place of that GPU's would
            # be another kit under the same name. Without vulkaninfo nobody can tell, so that is said and no more
            set(xspe_vk_gone FATAL_ERROR)
            if(NOT XSPE_VULKANINFO)
                set(xspe_vk_gone WARNING)
            endif()
            message(${xspe_vk_gone} "XSPE_VK_LIMITS=auto: this build's GPU is GPU ${XSPE_VK_GPU} of XSPE_VK_ICD=${XSPE_VK_ICD}, and "
                "there is none now (${xspe_vk_auto_why}). Is its device hidden (/dev/dri), or its driver gone? For another "
                "GPU: -UXSPE_VK_ICD -UXSPE_VK_GPU; for the spec's limits: -DXSPE_VK_LIMITS=spec")
        endif()
        set(XSPE_VK_LIMITS_IS spec)
        message(STATUS "Vulkan limits: XSPE_VK_LIMITS=auto falls back to spec (${xspe_vk_auto_why})")
    endif()
elseif(XSPE_VK_LIMITS_IS STREQUAL "device" AND NOT XSPE_VK_ICD AND NOT WIN32 AND NOT APPLE)
    # no driver pinned: GPU XSPE_VK_GPU of all the drivers, found in one manifest and pinned to it, so that this
    # configure is the last to enumerate every driver's GPUs (the build's vk_limits and the tests see that one)
    xspe_vk_icd_manifests(xspe_vk_manifests)
    xspe_vk_pin_find(${XSPE_VULKANINFO} ${XSPE_VK_GPU} "${xspe_vk_manifests}" xspe_vk_pin xspe_vk_pin_index xspe_vk_pin_name)
    if(xspe_vk_pin)
        message(STATUS "Vulkan GPU: GPU ${XSPE_VK_GPU} of all drivers, ${xspe_vk_pin_name}, is GPU ${xspe_vk_pin_index} of "
            "${xspe_vk_pin}: XSPE_VK_ICD and XSPE_VK_GPU pinned to it")
        set(XSPE_VK_ICD "${xspe_vk_pin}" CACHE FILEPATH "${xspe_vk_icd_doc}" FORCE)
        set(XSPE_VK_GPU ${xspe_vk_pin_index} CACHE STRING "${xspe_vk_gpu_doc}" FORCE)
    else()
        message(WARNING "Vulkan GPU: GPU ${XSPE_VK_GPU} (${xspe_vk_pin_name}) is in none of the ICD manifests "
            "${xspe_vk_manifests}; the probes and the tests see every driver (-DXSPE_VK_ICD=<manifest> pins one)")
    endif()
endif()

set(XSPE_VK_FORMATS_LISP "")
if(XSPE_VK_LIMITS_IS STREQUAL "device")
    set(XSPE_VK_FORMATS_LISP ${XSPE_GEN_DIR}/vkformats.lisp)
endif()
set(xspe_vkdevice_args -DMODE=${XSPE_VK_LIMITS_IS} -DSPEC=${PROJECT_SOURCE_DIR}/src/isa/vk/gen/limits.lisp
    -DAPI=${XSPE_VK_API} -DPREFIX=${XSPE_PREFIX} -DOUT=${XSPE_GEN_DIR}
    -DVULKANINFO=${XSPE_VULKANINFO} -DGPU=${XSPE_VK_GPU} "-DICD=${XSPE_VK_ICD}" ${xspe_vk_bans_args} "-DDRIVER=${XSPE_VK_DRIVER}"
    ${xspe_vk_profile_args}
    -P ${CMAKE_CURRENT_LIST_DIR}/vkdevice.cmake)
set(xspe_vk_gpu_note "")
if(XSPE_VK_LIMITS_IS STREQUAL "device")
    set(xspe_vk_gpu_note ", GPU ${XSPE_VK_GPU}")
elseif(XSPE_VK_LIMITS_IS STREQUAL "profile")
    set(xspe_vk_gpu_note ", profile ${XSPE_VK_PROFILE}")
endif()
if(NOT (XSPE_VK_LIMITS STREQUAL "auto" AND XSPE_VK_LIMITS_IS STREQUAL "device"))
    execute_process(COMMAND ${CMAKE_COMMAND} -DSAY=ON ${xspe_vkdevice_args} COMMAND_ERROR_IS_FATAL ANY)
endif()
if(XSPE_VK_LIMITS STREQUAL "auto")
    message(STATUS "Vulkan limits: auto -> ${XSPE_VK_LIMITS_IS} (Vulkan ${XSPE_VK_API}${xspe_vk_gpu_note}), ${XSPE_VK_LIMITS_LISP}")
else()
    message(STATUS "Vulkan limits: ${XSPE_VK_LIMITS_IS} (Vulkan ${XSPE_VK_API}${xspe_vk_gpu_note}), ${XSPE_VK_LIMITS_LISP}")
endif()
add_custom_target(vk_limits ALL COMMAND ${CMAKE_COMMAND} ${xspe_vkdevice_args}
    COMMENT "Vulkan limits (${XSPE_VK_LIMITS_IS})" VERBATIM)

# xspe_vk_pinned(VAR SOURCE): VAR is XSPE_VK with the build's limits replaced
# by SOURCE's, `spec`, `dynamic` or a device's `vulkaninfo --json` file. A test whose
# output depends on the limits (the format plans, the SPIR-V of the RSX's
# programs) takes these, so it prints the same in every build; a test that
# runs on the device keeps the build's. Made at configure time in
# <build>/gen/pinned-<name of SOURCE>/.
function(xspe_vk_pinned var source)
    if(source STREQUAL "spec" OR source STREQUAL "dynamic")
        # dynamic: the spec's values for the Lisp, the run's device in vklimits.h (cmake/vkdynamic.cmake)
        set(dir ${XSPE_GEN_DIR}/pinned-${source})
        set(mode ${source})
        set(json)
    else()
        if(NOT EXISTS ${source})
            message(FATAL_ERROR "xspe_vk_pinned: ${source} is not spec or dynamic and does not exist")
        endif()
        get_filename_component(stem ${source} NAME_WE)
        set(dir ${XSPE_GEN_DIR}/pinned-${stem})
        set(mode device)
        set(json -DJSON=${source})
    endif()
    execute_process(COMMAND ${CMAKE_COMMAND} -DMODE=${mode} -DSPEC=${PROJECT_SOURCE_DIR}/src/isa/vk/gen/limits.lisp
        -DAPI=${XSPE_VK_API} -DPREFIX=${XSPE_PREFIX} -DOUT=${dir} ${json} ${xspe_vk_bans_args}
        -P ${PROJECT_SOURCE_DIR}/cmake/vkdevice.cmake
        COMMAND_ERROR_IS_FATAL ANY)
    set(out)
    foreach(f ${XSPE_VK})
        if(f STREQUAL XSPE_VK_LIMITS_LISP)
            list(APPEND out ${dir}/vklimits.lisp)
        elseif(XSPE_VK_FORMATS_LISP AND f STREQUAL XSPE_VK_FORMATS_LISP)
        elseif(XSPE_GPU_MODEL_LISP AND f STREQUAL XSPE_GPU_MODEL_LISP)
            # the build GPU's cost model, which a pinned device is not
        else()
            list(APPEND out ${f})
            if(mode STREQUAL "device" AND f MATCHES "/src/isa/vk/gen/formats\\.lisp$")
                list(APPEND out ${dir}/vkformats.lisp)
            endif()
        endif()
    endforeach()
    set(${var} ${out} PARENT_SCOPE)
    # the C side: the compiler with the pinned vklimits.h ahead of the build's (XSPE_CC)
    set(cc ${CMAKE_C_COMPILER} ${XSPE_NATIVE_CFLAGS} -I${dir} -I${XSPE_GEN_DIR})
    string(REPLACE ";" "\\;" cc "${cc}")
    set(${var}_CC_ARG "-DCC=${cc}" PARENT_SCOPE)
endfunction()
