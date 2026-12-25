# SPDX-License-Identifier: GPL-3.0-or-later
# cmake/vkgpuid.cmake against a stand-in vulkaninfo that has two drivers, an iGPU's (GPU 0) and lavapipe
# (GPU 1), as fbsd-srv has them: GPU 1 is found in lavapipe's manifest and pinned there, the identity
# header names lavapipe, and once pinned no call of vulkaninfo sees the other driver. No real driver is
# loaded. cmake -DSRC=<source tree> -DOUT=<dir> -P vkgpuid.cmake
cmake_minimum_required(VERSION 3.28)
include(${SRC}/cmake/vkgpuid.cmake)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT}/icd)
set(igpu ${OUT}/icd/igpu_icd.json)
set(lvp ${OUT}/icd/lvp_icd.json)
file(WRITE ${igpu} "{}\n")
file(WRITE ${lvp} "{}\n")
set(log ${OUT}/calls.log)
set(vi ${OUT}/vulkaninfo)
# the loader's enumeration: the manifests VK_DRIVER_FILES names, else both (the iGPU's first)
file(WRITE ${vi} "#!/bin/sh
if [ -n \"\$DISPLAY\" ] || [ -n \"\$WAYLAND_DISPLAY\" ]; then
    echo \"DISPLAY=\$DISPLAY WAYLAND_DISPLAY=\$WAYLAND_DISPLAY\" >&2
    exit 99
fi
echo \"VK_DRIVER_FILES=\$VK_DRIVER_FILES VK_ICD_FILENAMES=\$VK_ICD_FILENAMES\" >> ${log}
igpu() {
cat <<EOT
GPU\$1:
	apiVersion         = 1.4.354
	vendorID           = 0x8086
	deviceID           = 0x3e98
	deviceType         = PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU
	deviceName         = Intel(R) UHD Graphics 630 (CFL GT2)
	driverID           = DRIVER_ID_INTEL_OPEN_SOURCE_MESA
	deviceUUID         = 8680983e-0200-0000-0002-000000000000
EOT
}
lvp() {
cat <<EOT
GPU\$1:
	apiVersion         = 1.4.354
	vendorID           = 0x10005
	deviceID           = 0x0000
	deviceType         = PHYSICAL_DEVICE_TYPE_CPU
	deviceName         = llvmpipe (LLVM 19.1.7, 256 bits)
	driverID           = DRIVER_ID_MESA_LLVMPIPE
	deviceUUID         = 6d657361-3236-2e32-2e32-000000000000
EOT
}
echo 'Devices:'
echo '========'
case \"\$VK_DRIVER_FILES\" in
'') igpu 0; lvp 1 ;;
${igpu}) igpu 0 ;;
${lvp}) lvp 0 ;;
*) exit 1 ;;
esac
")
file(CHMOD ${vi} PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE)
set(failed "")
unset(ENV{VK_DRIVER_FILES})
unset(ENV{VK_ICD_FILENAMES})
# stale display variables must be unset before invoking vulkaninfo (#5220)
set(ENV{DISPLAY} ":99")
set(ENV{WAYLAND_DISPLAY} "wayland-99")

# the summary read: both GPUs, their identities
xspe_vk_summary(s ${vi} "")
if(NOT s_ok OR NOT s_rc EQUAL 0 OR NOT s_count EQUAL 2 OR NOT s_0_id STREQUAL "32902:16024:6:8680983e020000000002000000000000"
        OR NOT s_1_id STREQUAL "65541:0:13:6d65736132362e322e32000000000000")
    string(APPEND failed "\n  the summary: ${s_ok} (${s_rc}) ${s_count} [${s_0_id}] [${s_1_id}] [${s_1_name}]")
endif()

# failing vulkaninfo reports its exit code / signal in P_rc (#5220)
set(vi_fail ${OUT}/vulkaninfo_fail)
file(WRITE ${vi_fail} "#!/bin/sh\nexit 42\n")
file(CHMOD ${vi_fail} PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE)
xspe_vk_summary(f ${vi_fail} "")
if(f_ok OR NOT f_rc STREQUAL "42")
    string(APPEND failed "\n  failing vulkaninfo: ok=${f_ok} rc=[${f_rc}], wanted FALSE and 42")
endif()

# GPU 1 of all drivers: lavapipe's manifest, its GPU 0
xspe_vk_pin_find(${vi} 1 "${igpu};${lvp}" icd idx name)
if(NOT icd STREQUAL lvp OR NOT idx STREQUAL "0" OR NOT name STREQUAL "llvmpipe (LLVM 19.1.7, 256 bits)")
    string(APPEND failed "\n  GPU 1: pinned to [${icd}] GPU [${idx}] (${name}), wanted ${lvp} GPU 0")
endif()
# GPU 0: the iGPU's
xspe_vk_pin_find(${vi} 0 "${igpu};${lvp}" icd0 idx0 name0)
if(NOT icd0 STREQUAL igpu OR NOT idx0 STREQUAL "0")
    string(APPEND failed "\n  GPU 0: pinned to [${icd0}] GPU [${idx0}], wanted ${igpu} GPU 0")
endif()
# no GPU 5: nothing pinned
xspe_vk_pin_find(${vi} 5 "${igpu};${lvp}" icd5 idx5 name5)
if(NOT icd5 STREQUAL "")
    string(APPEND failed "\n  GPU 5 (none): pinned to [${icd5}]")
endif()

# pinned: the header of lavapipe's GPU 0, and vulkaninfo shown lavapipe's manifest alone
file(REMOVE ${log})
xspe_vk_gpu_header(${vi} ${lvp} 0 ${OUT}/vkgpu.h hname)
file(READ ${OUT}/vkgpu.h h)
foreach(want "#define CTIL_VK_GPU_VENDOR 0x10005u" "#define CTIL_VK_GPU_DEVICE 0x0u" "#define CTIL_VK_GPU_DRIVER 13u"
        "#define CTIL_VK_GPU_NAME \"llvmpipe (LLVM 19.1.7, 256 bits)\"" "#define CTIL_VK_GPU_UUID \"6d657361"
        "#define CTIL_VK_GPU_INDEX 0")
    string(FIND "${h}" "${want}" at)
    if(at LESS 0)
        string(APPEND failed "\n  vkgpu.h has no [${want}]:\n${h}")
    endif()
endforeach()
file(READ ${log} calls)
if(NOT calls STREQUAL "VK_DRIVER_FILES=${lvp} VK_ICD_FILENAMES=${lvp}\n")
    string(APPEND failed "\n  pinned, vulkaninfo ran as [${calls}]: wanted lavapipe's manifest alone")
endif()
# a build with no device: a header that defines none
xspe_vk_gpu_header(${vi} "" "" ${OUT}/vkgpu0.h hname0)
file(READ ${OUT}/vkgpu0.h h0)
if(h0 MATCHES "#define")
    string(APPEND failed "\n  no device, and vkgpu.h defines: ${h0}")
endif()

# the manifests the loader reads: VK_DRIVER_FILES's, a folder's files in order
set(ENV{VK_DRIVER_FILES} "${OUT}/icd")
xspe_vk_icd_manifests(m)
if(NOT m STREQUAL "${igpu};${lvp}")
    string(APPEND failed "\n  VK_DRIVER_FILES=<folder>: manifests [${m}]")
endif()
set(ENV{VK_DRIVER_FILES} "${lvp}")
xspe_vk_icd_manifests(m)
if(NOT m STREQUAL "${lvp}")
    string(APPEND failed "\n  VK_DRIVER_FILES=<file>: manifests [${m}]")
endif()

if(failed)
    message(FATAL_ERROR "cmake/vkgpuid.cmake:${failed}")
endif()
message("vkgpuid: GPU 1 of 2 pinned to lavapipe's manifest, its identity in vkgpu.h, the pin's probes see it alone")
