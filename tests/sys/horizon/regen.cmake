# SPDX-License-Identifier: GPL-3.0-or-later
# Regenerate src/sys/horizon/ipc/gen/ifaces.lisp into the build tree and require an identical file.
# cmake -DSWIPCGEN=... -DARGS=... -DOUT=... -DREF=... -P regen.cmake
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${SWIPCGEN} -o ${OUT}/ifaces.lisp ${ARGS} RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "swipcgen failed (${rc})")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} -E compare_files ${OUT}/ifaces.lisp ${REF} RESULT_VARIABLE d)
if(NOT d EQUAL 0)
    message(FATAL_ERROR "src/sys/horizon/ipc/gen/ifaces.lisp is stale: diff ${OUT}/ifaces.lisp ${REF}")
endif()
