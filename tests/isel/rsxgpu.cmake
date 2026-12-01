# SPDX-License-Identifier: GPL-3.0-or-later
# Differential GPU test of the RSX/SPIR-V translation: tests/isel/rsxgpu.lisp
# (ctil --eval) writes the cases, gpurun.c runs them on the device and
# compares with the reference interpreters. Prints "SKIP: ..." without a device.
# cmake -DCTIL=... -DCC=... -DVKINC=... -DVKLIB=... -DINPUT="files" -DOUT=dir -DRUNNER=gpurun.c -P rsxgpu.cmake
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
file(WRITE ${OUT}/dir.lisp "(defvar isel::*rsxgpu-dir* \"${OUT}\")\n")
list(POP_BACK INPUT test)
execute_process(COMMAND ${CTIL} --eval ${INPUT} ${OUT}/dir.lisp ${test}
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil failed (${rc}): ${out}${err}")
endif()
execute_process(COMMAND ${CC} -std=c99 -ffp-contract=off -O2 -Wall -Wextra -Werror -I${VKINC} ${RUNNER} ${VKLIB} -lm
        -o ${OUT}/gpurun
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling gpurun failed: ${err}")
endif()
execute_process(COMMAND ${OUT}/gpurun ${OUT} OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
message("${out}${err}")
if(out MATCHES "SKIP: ")
    return()
endif()
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "the GPU and the interpreters differ")
endif()
