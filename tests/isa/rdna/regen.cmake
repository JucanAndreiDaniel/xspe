# SPDX-License-Identifier: GPL-3.0-or-later
# Regenerate src/isa/rdna/gen into the build tree and require identical files: each table's families and opcodes
# from AMD's machine-readable specification (gcngen --family gfx10 --xml), each table's semantics from its guide
# (--text --sem: the RDNA 1 and RDNA 2 guides); RDNA 3's families and opcodes alone (XML3).
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
set(files)
foreach(n 1 2)
    execute_process(COMMAND ${GCNGEN} --xml ${XML${n}} --sha256 ${XSHA${n}} --family gfx10 --model rdna${n} -o ${OUT}
        RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "gcngen --family gfx10 --xml ${XML${n}} --model rdna${n} failed (${rc})")
    endif()
    list(APPEND files fmt-rdna${n}.lisp rdna${n}.lisp)
endforeach()
foreach(n 3 4)
    execute_process(COMMAND ${GCNGEN} --xml ${XML${n}} --sha256 ${XSHA${n}} --family gfx10 --model rdna${n} -o ${OUT}
        RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "gcngen --family gfx10 --xml ${XML${n}} --model rdna${n} failed (${rc})")
    endif()
    list(APPEND files fmt-rdna${n}.lisp rdna${n}.lisp)
endforeach()
foreach(n 1 2)
    execute_process(COMMAND ${GCNGEN} --text ${TEXT${n}} --sha256 ${SHA${n}} --family gfx10 --model rdna${n} --sem -o ${OUT}
        RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "gcngen --family gfx10 --text ${TEXT${n}} --model rdna${n} --sem failed (${rc})")
    endif()
    list(APPEND files sem-rdna${n}.lisp unread-rdna${n}.lisp)
endforeach()
execute_process(COMMAND ${GCNGEN} --text ${TEXT9} --sha256 ${SHA9} --family gfx9 --model gfx9 -o ${OUT}
    RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "gcngen --family gfx9 --text ${TEXT9} --model gfx9 failed (${rc})")
endif()
execute_process(COMMAND ${GCNGEN} --text ${TEXT9} --sha256 ${SHA9} --family gfx9 --model gfx9 --sem -o ${OUT}
    RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "gcngen --family gfx9 --text ${TEXT9} --model gfx9 --sem failed (${rc})")
endif()
list(APPEND files fmt-gfx9.lisp gfx9.lisp sem-gfx9.lisp unread-gfx9.lisp)
foreach(f ${files})
    execute_process(COMMAND ${CMAKE_COMMAND} -E compare_files ${OUT}/${f} ${REF}/${f} RESULT_VARIABLE d)
    if(NOT d EQUAL 0)
        message(FATAL_ERROR "src/isa/rdna/gen/${f} is stale: diff ${OUT}/${f} ${REF}/${f}")
    endif()
endforeach()
