# SPDX-License-Identifier: GPL-3.0-or-later
# ctil --emit of the same files with no collection forced and with one every N allocations (CTIL_GC_STRESS, each
# N of STRESS): the same C, byte for byte. The evaluator expands a form again once a collection has cleared its
# expansions, so the collections set how many gensyms it draws before the lowering; no C name may follow them.
# cmake -DCTIL=... -DOUT=<dir> -DINPUT="a.lisp;b.lisp" -DSTRESS="n;m" -P gcnames.cmake
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --emit ${OUT}/gcnames.c ${INPUT} ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed: ${err}")
endif()
foreach(n ${STRESS})
    execute_process(COMMAND ${CMAKE_COMMAND} -E env CTIL_GC_STRESS=${n} ${CTIL} --emit ${OUT}/gcnames-${n}.c ${INPUT}
        ERROR_VARIABLE err RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "ctil --emit with CTIL_GC_STRESS=${n} failed: ${err}")
    endif()
    execute_process(COMMAND ${CMAKE_COMMAND} -E compare_files ${OUT}/gcnames.c ${OUT}/gcnames-${n}.c RESULT_VARIABLE same)
    if(NOT same EQUAL 0)
        message(FATAL_ERROR "the C differs with a collection every ${n} allocations: diff ${OUT}/gcnames.c ${OUT}/gcnames-${n}.c")
    endif()
    file(SIZE ${OUT}/gcnames.c size)
    message("a collection every ${n} allocations: the same C, ${size} bytes")
endforeach()
