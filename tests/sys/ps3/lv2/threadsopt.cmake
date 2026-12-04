# SPDX-License-Identifier: GPL-3.0-or-later
# The kit's scheduler, said at boot (before the image is read: none is
# needed). A build with host threads (-DHOST=ON, XSPE_THREADS_HOST) runs the
# guest threads on them, and on the deterministic scheduler with
# --deterministic; a build without them says so either way. On host threads
# --watch and --load-state, which need the deterministic scheduler, are
# refused naming the option; with --deterministic, or in a build without
# host threads, they are not.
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

set(refuse_watch "run: --watch 0x1000: the watch needs the deterministic scheduler, and this run's guest threads are host threads: run it with --deterministic")
set(refuse_state "run: --load-state needs the deterministic scheduler, and this run's guest threads are host threads: run it with --deterministic")
foreach(case "--watch;0x1000|${refuse_watch}" "--load-state;no-such-state.st|${refuse_state}")
    string(REPLACE "|" ";" parts "${case}")
    list(GET parts 0 opt)
    list(GET parts 1 val)
    list(GET parts 2 refusal)
    string(REGEX REPLACE "([][()])" "[\\1]" refusal_rx "${refusal}")
    foreach(det "" "--deterministic")
        execute_process(COMMAND ${KIT} --no-gpu ${det} ${opt} ${val} no-such-image.elf
            OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
        set(refused 0)
        if("${out}${err}" MATCHES "${refusal_rx}")
            set(refused 1)
        endif()
        if(HOST AND det STREQUAL "")
            set(want 1)
        else()
            set(want 0)
        endif()
        if(NOT refused EQUAL want OR rc EQUAL 0)
            message(FATAL_ERROR "${opt} ${val} ${det} (host threads ${HOST}): refused ${refused}, wanted ${want}; exit ${rc}:\n${out}${err}")
        endif()
        message("${opt} ${val} ${det}: refused ${refused}")
    endforeach()
endforeach()
