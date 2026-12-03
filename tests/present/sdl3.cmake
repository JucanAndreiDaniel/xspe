# SPDX-License-Identifier: GPL-3.0-or-later
# The device layer built with the window (CTIL_HAVE_SDL3), the unix resolute
# with SDL3 audio and the sdl3 resolute compile; the audio out runs on SDL's
# dummy driver (sdlaudio.c).
include(${CMAKE_CURRENT_LIST_DIR}/../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
foreach(src vulkan/present.c sdl3/sdl3.c unix/unix.c unix/media.c)
    get_filename_component(name ${src} NAME_WE)
    execute_process(COMMAND ${CC} -std=c99 -ffp-contract=off -Wall -Wextra -Werror -DCTIL_HAVE_SDL3 ${cc_prefix} -c ${RT}/${src}
            -I${RT}/common -I${RT}/unix -I${RT}/vulkan -I${RT}/sdl3 -I${VKINC} -I${SDLINC} -o ${OUT}/${name}_sdl3.o
        ERROR_VARIABLE err RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "${src} with SDL3: ${err}")
    endif()
endforeach()
execute_process(COMMAND ${CC} -std=c99 -ffp-contract=off -Wall -Wextra -Werror ${T}/sdlaudio.c ${OUT}/sdl3_sdl3.o ${cc_prefix}
        -I${RT}/common -I${RT}/sdl3 -I${VKINC} -I${SDLINC} -L${SDLLIB} -lSDL3 -lm -Wl,-rpath,${SDLLIB} -o ${OUT}/sdlaudio
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "sdlaudio: ${err}")
endif()
execute_process(COMMAND ${OUT}/sdlaudio OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0 OR NOT out STREQUAL "audio ok\n")
    message(FATAL_ERROR "sdlaudio (${rc}): ${out} ${err}")
endif()
