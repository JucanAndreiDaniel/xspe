# SPDX-License-Identifier: GPL-3.0-or-later
# The build's Vulkan GPU by its identity, and the driver (ICD manifest) it is on
# (docs/run.md, "The GPU a run opens").
#
# A device build (XSPE_VK_LIMITS=device) takes its facts from one GPU. The run
# must open that GPU, and only it: an index (XSPE_VK_GPU) names a place in the
# loader's enumeration, which another driver installed or an environment
# variable changes. So the configure records the GPU's identity (vendorID,
# deviceID, driverID, deviceUUID from `vulkaninfo --summary`) in
# <build>/gen/vkgpu.h, which the presenter (tools/ctil/resolute/vulkan/gpupick.h)
# matches at run time, and the driver's ICD manifest in XSPE_VK_ICD:
#
#   XSPE_VK_ICD   the ICD manifest (a JSON file) of the build's GPU. When set,
#                 every vulkaninfo the configure and the build run, and every
#                 test ctest runs (ENVIRONMENT VK_DRIVER_FILES and
#                 VK_ICD_FILENAMES), sees this driver alone, and XSPE_VK_GPU
#                 counts this driver's devices. Empty at the first configure:
#                 taken from VK_DRIVER_FILES (or VK_ICD_FILENAMES) when that
#                 names one file; else, in a device build, found by asking each
#                 manifest the loader reads for the GPU XSPE_VK_GPU names among
#                 all drivers, and then pinned (with XSPE_VK_GPU renumbered), so
#                 that only the first configure enumerates every driver.
#
# tests/present/vkgpuid.cmake runs these functions against a stand-in vulkaninfo.
include_guard(GLOBAL)
include(${CMAKE_CURRENT_LIST_DIR}/vkbans.cmake)

# xspe_vk_summary(P VULKANINFO ICD): `vulkaninfo --summary`, with the loader shown only
# the manifest ICD when it is not empty (and DISPLAY/WAYLAND_DISPLAY unset so a stale
# display session cannot crash vulkaninfo inside libX11, #5220). Sets P_ok (it ran),
# P_rc (exit code or signal), P_count and for each GPU i P_<i>_name, P_<i>_vendor,
# P_<i>_device (decimal), P_<i>_driver (VkDriverId, 0 when unknown), P_<i>_uuid (32 hex
# digits, "" when not said) and P_<i>_id (the four joined).
function(xspe_vk_summary p vulkaninfo icd)
    set(cmd ${CMAKE_COMMAND} -E env --unset=DISPLAY --unset=WAYLAND_DISPLAY)
    if(icd)
        list(APPEND cmd VK_DRIVER_FILES=${icd} VK_ICD_FILENAMES=${icd})
    endif()
    list(APPEND cmd ${vulkaninfo} --summary)
    execute_process(COMMAND ${cmd} RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_QUIET)
    set(${p}_count 0 PARENT_SCOPE)
    set(${p}_rc "${rc}" PARENT_SCOPE)
    if(NOT rc EQUAL 0)
        set(${p}_ok FALSE PARENT_SCOPE)
        return()
    endif()
    set(${p}_ok TRUE PARENT_SCOPE)
    string(REPLACE ";" "," out "${out}")
    string(REPLACE "\n" ";" lines "${out}")
    set(cur -1)
    set(count 0)
    foreach(l ${lines})
        if(l MATCHES "^GPU([0-9]+):")
            set(cur ${CMAKE_MATCH_1})
            math(EXPR count "${cur} + 1")
            foreach(k name vendor device driver uuid)
                set(g_${cur}_${k} "")
            endforeach()
        elseif(cur GREATER -1 AND l MATCHES "^[ \t]+(deviceName|vendorID|deviceID|driverID|deviceUUID)[ \t]*= *(.*)$")
            set(k ${CMAKE_MATCH_1})
            string(STRIP "${CMAKE_MATCH_2}" v)
            if(k STREQUAL "deviceName")
                set(g_${cur}_name "${v}")
            elseif(k STREQUAL "vendorID" OR k STREQUAL "deviceID")
                if(v MATCHES "^0x[0-9a-fA-F]+$" OR v MATCHES "^[0-9]+$")
                    math(EXPR v "${v}")
                endif()
                if(k STREQUAL "vendorID")
                    set(g_${cur}_vendor ${v})
                else()
                    set(g_${cur}_device ${v})
                endif()
            elseif(k STREQUAL "driverID")
                # VkDriverId: the place in vkbans.cmake's list, which follows the enum from 1
                string(REGEX REPLACE "^(VK_)?DRIVER_ID_" "" e "${v}")
                list(FIND xspe_vk_ban_driver_ids "${e}" i)
                if(i LESS 0)
                    set(g_${cur}_driver 0)
                else()
                    math(EXPR g_${cur}_driver "${i} + 1")
                endif()
            else()
                string(REPLACE "-" "" u "${v}")
                string(TOLOWER "${u}" u)
                if(u MATCHES "^[0-9a-f]+$")
                    string(LENGTH "${u}" ul)
                    if(ul EQUAL 32)
                        set(g_${cur}_uuid ${u})
                    endif()
                endif()
            endif()
        endif()
    endforeach()
    set(${p}_count ${count} PARENT_SCOPE)
    if(count GREATER 0)
        math(EXPR last "${count} - 1")
        foreach(i RANGE 0 ${last})
            foreach(k name vendor device driver uuid)
                set(${p}_${i}_${k} "${g_${i}_${k}}" PARENT_SCOPE)
            endforeach()
            if(g_${i}_driver STREQUAL "")
                set(g_${i}_driver 0)
            endif()
            set(${p}_${i}_id "${g_${i}_vendor}:${g_${i}_device}:${g_${i}_driver}:${g_${i}_uuid}" PARENT_SCOPE)
        endforeach()
    endif()
endfunction()

# xspe_vk_icd_manifests(OUT): the ICD manifests the loader reads on this system, in its order
# (VK_DRIVER_FILES, else VK_ICD_FILENAMES, else the search folders; Linux and the BSDs)
function(xspe_vk_icd_manifests out)
    set(found)
    set(given "$ENV{VK_DRIVER_FILES}")
    if(given STREQUAL "")
        set(given "$ENV{VK_ICD_FILENAMES}")
    endif()
    if(NOT given STREQUAL "")
        string(REPLACE ":" ";" given "${given}")
        foreach(f ${given})
            if(IS_DIRECTORY "${f}")
                file(GLOB js "${f}/*.json")
                list(SORT js)
                list(APPEND found ${js})
            elseif(EXISTS "${f}")
                list(APPEND found "${f}")
            endif()
        endforeach()
        set(${out} "${found}" PARENT_SCOPE)
        return()
    endif()
    set(dirs)
    set(cfg "$ENV{XDG_CONFIG_HOME}")
    if(cfg STREQUAL "" AND NOT "$ENV{HOME}" STREQUAL "")
        set(cfg "$ENV{HOME}/.config")
    endif()
    set(cfgdirs "$ENV{XDG_CONFIG_DIRS}")
    if(cfgdirs STREQUAL "")
        set(cfgdirs /etc/xdg)
    endif()
    set(data "$ENV{XDG_DATA_HOME}")
    if(data STREQUAL "" AND NOT "$ENV{HOME}" STREQUAL "")
        set(data "$ENV{HOME}/.local/share")
    endif()
    set(datadirs "$ENV{XDG_DATA_DIRS}")
    if(datadirs STREQUAL "")
        set(datadirs /usr/local/share:/usr/share)
    endif()
    string(REPLACE ":" ";" cfgdirs "${cfgdirs}")
    string(REPLACE ":" ";" datadirs "${datadirs}")
    foreach(d ${cfg} ${cfgdirs} /usr/local/etc /etc ${data} ${datadirs})
        if(NOT d STREQUAL "" AND IS_DIRECTORY "${d}/vulkan/icd.d")
            file(GLOB js "${d}/vulkan/icd.d/*.json")
            list(SORT js)
            list(APPEND found ${js})
        endif()
    endforeach()
    list(REMOVE_DUPLICATES found)
    set(${out} "${found}" PARENT_SCOPE)
endfunction()

# xspe_vk_pin_find(VULKANINFO GPU MANIFESTS ICD_OUT INDEX_OUT NAME_OUT): GPU N of all the drivers,
# and which manifest has it, at which place; ICD_OUT "" when none does (or no GPU N)
function(xspe_vk_pin_find vulkaninfo gpu manifests icd_out index_out name_out)
    set(${icd_out} "" PARENT_SCOPE)
    set(${index_out} "" PARENT_SCOPE)
    set(${name_out} "" PARENT_SCOPE)
    xspe_vk_summary(all ${vulkaninfo} "")
    if(NOT all_ok OR NOT gpu LESS all_count)
        return()
    endif()
    set(want "${all_${gpu}_id}")
    set(${name_out} "${all_${gpu}_name}" PARENT_SCOPE)
    foreach(m ${manifests})
        xspe_vk_summary(one ${vulkaninfo} "${m}")
        if(NOT one_ok OR one_count EQUAL 0)
            continue()
        endif()
        math(EXPR last "${one_count} - 1")
        foreach(i RANGE 0 ${last})
            if(one_${i}_id STREQUAL want)
                set(${icd_out} "${m}" PARENT_SCOPE)
                set(${index_out} ${i} PARENT_SCOPE)
                return()
            endif()
        endforeach()
    endforeach()
endfunction()

# xspe_vk_gpu_header(VULKANINFO ICD GPU OUT_FILE NAME_OUT): <build>/gen/vkgpu.h, the identity of the
# device GPU of the driver ICD (of all drivers when ICD is ""); a header with no device when GPU is "".
# NAME_OUT: the device's name ("" when vulkaninfo has no GPU N)
function(xspe_vk_gpu_header vulkaninfo icd gpu file name_out)
    set(h "/* the Vulkan GPU this build is for, by identity (cmake/vkgpuid.cmake; not committed):
   tools/ctil/resolute/vulkan/gpupick.h opens it, whatever its place in the enumeration */\n")
    set(${name_out} "" PARENT_SCOPE)
    if(NOT gpu STREQUAL "")
        xspe_vk_summary(s ${vulkaninfo} "${icd}")
        if(s_ok AND gpu LESS s_count)
            set(${name_out} "${s_${gpu}_name}" PARENT_SCOPE)
            string(REPLACE "\\" "\\\\" n "${s_${gpu}_name}")
            string(REPLACE "\"" "\\\"" n "${n}")
            math(EXPR v "${s_${gpu}_vendor}" OUTPUT_FORMAT HEXADECIMAL)
            math(EXPR d "${s_${gpu}_device}" OUTPUT_FORMAT HEXADECIMAL)
            string(APPEND h "#define CTIL_VK_GPU_INDEX ${gpu} /* XSPE_VK_GPU: the place it had at configure */
#define CTIL_VK_GPU_ICD \"${icd}\" /* XSPE_VK_ICD: its driver's manifest (\"\": all drivers) */
#define CTIL_VK_GPU_NAME \"${n}\"
#define CTIL_VK_GPU_VENDOR ${v}u
#define CTIL_VK_GPU_DEVICE ${d}u
#define CTIL_VK_GPU_DRIVER ${s_${gpu}_driver}u /* VkDriverId; 0: not compared */
#define CTIL_VK_GPU_UUID \"${s_${gpu}_uuid}\" /* deviceUUID; between equal GPUs only */
")
        endif()
    endif()
    file(WRITE ${file}.new "${h}")
    configure_file(${file}.new ${file} COPYONLY)
    file(REMOVE ${file}.new)
endfunction()

# xspe_vk_icd_test_env(DIR): every test of DIR and its subfolders sees XSPE_VK_ICD's driver alone
# (a test that names VK_DRIVER_FILES itself keeps its own)
function(xspe_vk_icd_test_env dir)
    get_property(tests DIRECTORY ${dir} PROPERTY TESTS)
    foreach(t ${tests})
        get_property(env TEST ${t} DIRECTORY ${dir} PROPERTY ENVIRONMENT)
        if(NOT env MATCHES "VK_DRIVER_FILES=|VK_ICD_FILENAMES=")
            set_property(TEST ${t} DIRECTORY ${dir} APPEND PROPERTY ENVIRONMENT
                "VK_DRIVER_FILES=${XSPE_VK_ICD}" "VK_ICD_FILENAMES=${XSPE_VK_ICD}")
        endif()
    endforeach()
    get_property(subs DIRECTORY ${dir} PROPERTY SUBDIRECTORIES)
    foreach(s ${subs})
        xspe_vk_icd_test_env(${s})
    endforeach()
endfunction()

