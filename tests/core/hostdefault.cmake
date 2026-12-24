# SPDX-License-Identifier: GPL-3.0-or-later
# Default XSPE_HOST from CMAKE_SYSTEM_PROCESSOR (cmake/hostdefault.cmake).
# cmake -DSRC=<source tree> -P hostdefault.cmake
cmake_minimum_required(VERSION 3.28)
if(FILES)
    set(PROJECT_SOURCE_DIR ${SRC})
    set(CMAKE_SYSTEM_PROCESSOR mips64)
    include(${SRC}/src/files.cmake)
    return()
endif()
include(${SRC}/cmake/hostdefault.cmake)
set(failed "")
foreach(c "x86_64;x86" "amd64;x86" "AMD64;x86" "mips64;" "armv7l;" "s390x;" "sparc64;" ";"
          "arm64;a64" "ARM64;a64" "aarch64;a64" "AARCH64;a64"
          "riscv64;rv64" "RISCV64;rv64"
          "ppc64;ppc" "powerpc64;ppc" "ppc64le;ppc"
          "i386;i386" "i686;i386" "x86;i386")
    list(GET c 0 proc)
    list(GET c 1 want)
    xspe_default_host(got "${proc}")
    message(STATUS "${proc}: ${got}")
    if(NOT got STREQUAL want)
        string(APPEND failed "\n  ${proc}: ${got}, not ${want}")
    endif()
endforeach()
# and src/files.cmake refuses such a processor, naming it and the hosts there are, instead of building for another one
execute_process(COMMAND ${CMAKE_COMMAND} -DSRC=${SRC} -DFILES=ON -P ${CMAKE_CURRENT_LIST_FILE}
    OUTPUT_VARIABLE out ERROR_VARIABLE out RESULT_VARIABLE rc)
string(REGEX REPLACE "[ \n]+" " " out "${out}")
if(rc EQUAL 0 OR NOT out MATCHES "no CPU host for CMAKE_SYSTEM_PROCESSOR='mips64'.*one of a64, .*x86, i386")
    string(APPEND failed "\n  src/files.cmake on mips64: exit ${rc}: ${out}")
endif()
if(failed)
    message(FATAL_ERROR "hostdefault:${failed}")
endif()
