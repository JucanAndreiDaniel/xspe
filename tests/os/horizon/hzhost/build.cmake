# SPDX-License-Identifier: GPL-3.0-or-later
# build.cmake: fstest.nro, the horizon resolute with fstest.c's main, and the SD card's folder it runs in, below
# OUT/root (a kit's --fs-root). OUT/strict is such a folder too, with the program as a console starts it: its bss holds
# what the program before left there, where an emulator's loader gives zeros. -DCTIL, -DCC, -DLD, -DOBJCOPY, -DTOP (the source folder), -DOUT.
cmake_minimum_required(VERSION 3.28)
include(${TOP}/tools/horizon/hzgen.cmake)
function(run)
    execute_process(COMMAND ${ARGV} RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "${ARGV}: ${rc}")
    endif()
endfunction()

set(rt ${TOP}/tools/ctil/resolute)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT}/gen ${OUT}/root/nx/sdmc/switch)
xspe_hzgen_inputs(inputs ${TOP})
xspe_hzgen_decls(decls ${TOP})
list(JOIN decls "," decls)
list(JOIN inputs "|" inputs)
run(${CMAKE_COMMAND} -DCTIL=${CTIL} "-DINPUT=${inputs}"
    "-DSETS=callers=${rt}/horizon/horizon.c,${rt}/horizon/hzsend.h,${rt}/horizon/codehz.c|decls=${decls}" -DOUT=${OUT}/gen/hzsys.h
    -P ${TOP}/tools/isagen/buildgen.cmake)

xspe_horizon_flags(cflags ldflags ${TOP} ${LD})
set(defs -DCTIL_PREFIX=kit "-DCTIL_ENV_PREFIX=\"KIT_\"" -DCTIL_ONE_THREAD -DCTIL_WINDOW_NO_VULKAN
    -DCTIL_MEM_WINDOW=16777216u "-DCTIL_AUDIO_HOST=\"none\"" -DCTIL_AUDIO_NONE -DCTIL_INPUT_NONE -DCTIL_FILE_HORIZON_FS -DCTIL_HZ_CODE_MIB=1)
set(incs -I${rt}/horizon -I${rt}/console -I${rt}/common -I${rt}/unix -I${rt}/screen -I${rt}/window -I${OUT}/gen -isystem ${rt}/common/inc)
set(objs)
foreach(src ${rt}/horizon/start.c ${rt}/horizon/horizon.c ${rt}/horizon/hzrt.c ${rt}/horizon/hzmath.c ${rt}/horizon/codehz.c
        ${CMAKE_CURRENT_LIST_DIR}/fstest.c)
    get_filename_component(n ${src} NAME_WE)
    set(f)
    if(n MATCHES "^(start|hzrt|hzmath)$")
        set(f -fno-builtin)
    endif()
    run(${CC} ${cflags} ${f} ${defs} ${incs} -Werror -c ${src} -o ${OUT}/${n}.o)
    list(APPEND objs ${OUT}/${n}.o)
endforeach()
run(${CC} ${ldflags} ${objs} -o ${OUT}/fstest.elf)
run(${OBJCOPY} -O binary ${OUT}/fstest.elf ${OUT}/root/nx/sdmc/switch/fstest.nro)
file(WRITE ${OUT}/root/nx/sdmc/switch/fstest.txt "# the test's options\n--first one two\nsecond\n")

file(COPY ${OUT}/root/ DESTINATION ${OUT}/strict)
run(${CC} -std=c99 -O1 -o ${OUT}/nxpack ${CMAKE_CURRENT_LIST_DIR}/../nxpack.c)
run(${OUT}/nxpack dirty ${OUT}/root/nx/sdmc/switch/fstest.nro ${OUT}/strict/nx/sdmc/switch/fstest.nro)
