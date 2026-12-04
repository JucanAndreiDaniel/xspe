# SPDX-License-Identifier: GPL-3.0-or-later
# The kit's scheduler, said at boot (before the image is read: none is
# needed). A build with host threads (-DHOST=ON, XSPE_THREADS_HOST) runs the
# guest threads on them, and on the deterministic scheduler with
# --deterministic; a build without them says so either way.
# cmake -DKIT=<kit> -DHOST=ON|OFF -P threadsopt.cmake
set(said_host "run: the guest threads on host threads [(]--deterministic: on the deterministic scheduler[)]")
set(said_det "run: the guest threads on the deterministic scheduler [(]--deterministic[)]")
set(said_none "run: the guest threads on the deterministic scheduler [(]a build without host threads, XSPE_THREADS_HOST=OFF[)]")
foreach(case "none" "--deterministic")
    if(case STREQUAL "none")
        set(args "")
    else()
        set(args ${case})
    endif()
    execute_process(COMMAND ${KIT} --no-gpu ${args} no-such-image.elf
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    if(NOT HOST)
        set(want "${said_none}")
    elseif(case STREQUAL "none")
        set(want "${said_host}")
    else()
        set(want "${said_det}")
    endif()
    if(NOT "${out}${err}" MATCHES "${want}")
        message(FATAL_ERROR "options ${case} (host threads ${HOST}): wanted \"${want}\" at boot, got:\n${out}${err}")
    endif()
    message("options ${case}: said \"${want}\"")
endforeach()
