# SPDX-License-Identifier: GPL-3.0-or-later
# run.cmake: cxxparse on each file of FILES (in this directory), and what it prints and its exit status against
# the golden file.
#   cmake -DCXXPARSE=<program> "-DFILES=a.cpp;b.cpp" [-DTREE=ON] -DEXPECTED=f.out [-DACCEPT=ON] -P run.cmake
cmake_minimum_required(VERSION 3.28)
include(${CMAKE_CURRENT_LIST_DIR}/../../goldcmp.cmake)
set(args -t x86_64-sysv)
if(TREE)
    list(APPEND args --tree)
endif()
set(all "")
foreach(f ${FILES})
    execute_process(COMMAND ${CXXPARSE} ${args} ${f} WORKING_DIRECTORY ${CMAKE_CURRENT_LIST_DIR}
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    string(APPEND all "== ${f}\n${out}${err}[exit ${rc}]\n")
endforeach()
golden_check("${all}" "${EXPECTED}")
