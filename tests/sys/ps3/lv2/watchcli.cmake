# SPDX-License-Identifier: GPL-3.0-or-later
# The kit's --watch ADDR[,LEN] refuses a malformed value and names it.
# cmake -DKIT=<binary> -P watchcli.cmake
foreach(case "zz|ADDR is not a number" "0x1000,zz|LEN is not a number" "0x1000,0|LEN 0 is not from 1 to 64"
             "0x1000,65|LEN 65 is not from 1 to 64" "0x1000,8,9|LEN is not a number"
             "0xFFFFFFF0,32|the range ends past the 4 GiB of guest addresses")
    string(REPLACE "|" ";" parts "${case}")
    list(GET parts 0 arg)
    list(GET parts 1 want)
    execute_process(COMMAND ${KIT} --no-gpu --watch ${arg} no-such-image.elf
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    string(FIND "${out}${err}" "run: --watch ${arg}: ${want}" at)
    if(at EQUAL -1 OR rc EQUAL 0)
        message(FATAL_ERROR "--watch ${arg}: wanted \"${want}\" and a failure, got (${rc}):\n${out}${err}")
    endif()
    message("ok --watch ${arg}: ${want}")
endforeach()
