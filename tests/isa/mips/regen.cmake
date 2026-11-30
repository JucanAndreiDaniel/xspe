# SPDX-License-Identifier: GPL-3.0-or-later
# Regenerate src/isa/mips/gen/opcodes.lisp into the build tree and require an identical file.
# cmake -DMIPSGEN=... -DARGS=... -DOPC=... -DOUT=... -DREF=... -P regen.cmake
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${MIPSGEN} ${ARGS} -o ${OUT}/opcodes.lisp ${OPC} RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mipsgen failed (${rc})")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} -E compare_files ${OUT}/opcodes.lisp ${REF} RESULT_VARIABLE d)
if(NOT d EQUAL 0)
    message(FATAL_ERROR "src/isa/mips/gen/opcodes.lisp is stale: diff ${OUT}/opcodes.lisp ${REF}")
endif()
