# SPDX-License-Identifier: GPL-3.0-or-later
# run.cmake: each program of tests/xcc/rust/run built by `xcc -o` and run; its status and output are the
# golden's, which rustc's `-C overflow-checks=on -C panic=abort` programs give too (134 where a shell shows
# 134 for theirs, SIGABRT). A refused program's line is xcc's.
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
set(said "")
foreach(name loop basics addover subunder mulover divzero remmin negmin shiftamt index forloop generic genmain tryfrom borrowed)
    execute_process(COMMAND ${XCC} --cbcaot ${CBCAOT} -o ${OUT}/${name} ${SRC}/${name}.rs RESULT_VARIABLE built
        OUTPUT_VARIABLE msg ERROR_VARIABLE msg)
    if(built STREQUAL "0")
        execute_process(COMMAND ${OUT}/${name} RESULT_VARIABLE status OUTPUT_VARIABLE out TIMEOUT 60)
        string(APPEND said "${name}: status ${status}\n${out}")
    else()
        string(APPEND said "${name}: xcc ${built}\n${msg}")
    endif()
endforeach()
# a >64 KiB .rs file exercises the streamed input path (+stream-start+)
string(REPEAT "// padding for streamed .rs source test\n" 1800 streamed_pad)
file(WRITE ${OUT}/streamed.rs
    "${streamed_pad}unsafe extern \"C\" { fn putchar(c: i32) -> i32; }\nfn main() { unsafe { putchar(83); putchar(10); } }\n")
execute_process(COMMAND ${XCC} --cbcaot ${CBCAOT} -o ${OUT}/streamed ${OUT}/streamed.rs RESULT_VARIABLE built
    OUTPUT_VARIABLE msg ERROR_VARIABLE msg)
if(built STREQUAL "0")
    execute_process(COMMAND ${OUT}/streamed RESULT_VARIABLE status OUTPUT_VARIABLE out TIMEOUT 60)
    string(APPEND said "streamed: status ${status}\n${out}")
else()
    string(APPEND said "streamed: xcc ${built}\n${msg}")
endif()
# a 32-bit target is refused
execute_process(COMMAND ${XCC} -t i386-sysv --bitcode ${SRC}/loop.rs RESULT_VARIABLE built
    OUTPUT_VARIABLE msg ERROR_VARIABLE msg)
string(APPEND said "target32: xcc ${built}\n${msg}")
file(WRITE ${OUT}/said "${said}")
execute_process(COMMAND ${CMAKE_COMMAND} -E compare_files ${OUT}/said ${GOLDEN} RESULT_VARIABLE differs)
if(differs)
    if(ACCEPT)
        file(WRITE ${GOLDEN} "${said}")
    else()
        message(FATAL_ERROR "xcc_rust_run: ${OUT}/said differs from ${GOLDEN}")
    endif()
endif()
