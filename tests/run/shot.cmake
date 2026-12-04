# SPDX-License-Identifier: GPL-3.0-or-later
# A shot that writes nothing says so (src/run/machine.lisp): --shot at the
# end and the control mode's shot, with --no-gpu, name the file and why. The
# binary is the watchdog test's machine (watchdog.lisp).
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> -DVKINC=... -DVKLIB=... -DINPUT="files" -DOUT=dir -P shot.cmake
include(${CMAKE_CURRENT_LIST_DIR}/../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --emit ${OUT}/shot.c -R unix,vulkan ${ctil_prefix} ${INPUT}
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed: ${err}")
endif()
set(flags -std=c99 -ffp-contract=off -O2 -Wall -Wextra -Werror -Wno-unused-variable -Wno-unused-label -Wno-unused-parameter
    -Wno-unused-function -Wno-unused-but-set-variable ${cc_prefix})
execute_process(COMMAND ${CC} ${flags} -I${RT}/common -I${RT}/unix -I${RT}/vulkan -I${VKINC}
        ${OUT}/shot.c ${RT}/unix/unix.c ${RT}/unix/media.c ${RT}/vulkan/vulkan.c ${RT}/vulkan/present.c ${VKLIB} -lm -pthread
        -o ${OUT}/shot
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling the binary failed: ${err}")
endif()
set(failed "")
# --shot at the end
file(REMOVE ${OUT}/kit-shot.ppm)
execute_process(COMMAND ${OUT}/shot --no-gpu --insns 1000 --shot image WORKING_DIRECTORY ${OUT}
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
if(NOT "${out}${err}" MATCHES "run: shot kit-shot.ppm not written: --no-gpu, so no presenter holds a frame"
   OR "${out}${err}" MATCHES "run: shot kit-shot.ppm\n" OR EXISTS ${OUT}/kit-shot.ppm)
    string(APPEND failed "\n  --shot with --no-gpu (exit ${rc}):\n${out}${err}")
endif()
# the control mode's shot
file(WRITE ${OUT}/commands.txt "shot\nquit\n")
execute_process(COMMAND ${OUT}/shot --no-gpu --control image WORKING_DIRECTORY ${OUT} INPUT_FILE ${OUT}/commands.txt
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
if(NOT "${out}${err}" MATCHES "error: shot kit-shot.ppm not written: --no-gpu, so no presenter holds a frame"
   OR "${out}${err}" MATCHES "ok shot" OR EXISTS ${OUT}/kit-shot.ppm)
    string(APPEND failed "\n  the control mode's shot with --no-gpu (exit ${rc}):\n${out}${err}")
endif()
if(failed)
    message(FATAL_ERROR "the shots:${failed}")
endif()
message("the shots: said")
