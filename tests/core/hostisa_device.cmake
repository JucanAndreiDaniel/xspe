# SPDX-License-Identifier: GPL-3.0-or-later
# hostisa_device.cmake: XSPE_HOSTISA_DEVICE must match at least one override file
# (src/hostisa/<option>/<host>-<device>.lisp) when non-empty, or fail configure cleanly (#2920).
# cmake -DSRC=<source tree> -DOUT=<scratch dir> -P hostisa_device.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})

set(proj ${OUT}/proj)
file(MAKE_DIRECTORY ${proj})
file(WRITE ${proj}/empty.c "int dummy_hostisa_test(void) { return 0; }\n")
file(WRITE ${proj}/CMakeLists.txt "cmake_minimum_required(VERSION 3.28)
project(hostisadev C)
set(XSPE_PLATFORM \"\${TEST_PLAT}\")
set(XSPE_GPU sw)
set(XSPE_WINDOW_HOST_IS none)
set(XSPE_INPUT_HOST_IS none)
set(XSPE_AUDIO_HOST_IS none)
set(XSPE_WAIT_HOST_IS poll)
set(XSPE_ON_WINDOWS OFF)
set(XSPE_HOST x86)
set(XSPE_GEN_DIR \"\${CMAKE_BINARY_DIR}/gen\")
file(MAKE_DIRECTORY \"\${XSPE_GEN_DIR}\")
set(XSPE_CORE)
set(XSPE_ISEL_GRV)
set(XSPE_ISEL_HOSTISA)
add_executable(ctil IMPORTED)
set_target_properties(ctil PROPERTIES IMPORTED_LOCATION /bin/true)
add_library(dummy OBJECT empty.c)
include(\"\${XSPE_SRC}/cmake/hostisa.cmake\")
set(PROJECT_SOURCE_DIR \"\${XSPE_SRC}\")
xspe_hostisa_table(dummy)
")

# 1. Unknown XSPE_HOSTISA_DEVICE fails configure naming the value
set(d_bad ${OUT}/bad)
execute_process(COMMAND ${CMAKE_COMMAND} -S ${proj} -B ${d_bad}
        -DXSPE_SRC=${SRC} -DTEST_PLAT=unix -DXSPE_HOSTISA_DEVICE=bogus-device
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
set(all "${out}${err}")
if(rc EQUAL 0)
    message(FATAL_ERROR "unknown XSPE_HOSTISA_DEVICE=bogus-device unexpectedly succeeded:\n${all}")
endif()
if(NOT all MATCHES "XSPE_HOSTISA_DEVICE=bogus-device matched no override file")
    message(FATAL_ERROR "unexpected error for unknown XSPE_HOSTISA_DEVICE:\n${all}")
endif()

# 2. Known override (android + tensor-g4 -> src/hostisa/platform/android-tensor-g4.lisp) succeeds
set(d_ok ${OUT}/ok)
execute_process(COMMAND ${CMAKE_COMMAND} -S ${proj} -B ${d_ok}
        -DXSPE_SRC=${SRC} -DTEST_PLAT=android -DXSPE_HOSTISA_DEVICE=tensor-g4
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
set(all "${out}${err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "known XSPE_HOSTISA_DEVICE=tensor-g4 failed (${rc}):\n${all}")
endif()
if(NOT all MATCHES "hostisa: android \\(platform\\) with the device's rows: tensor-g4")
    message(FATAL_ERROR "missing override status line for tensor-g4:\n${all}")
endif()

# 3. Known override (unix + znver2 -> src/hostisa/platform/unix-znver2.lisp) succeeds
set(d_unix ${OUT}/unix)
execute_process(COMMAND ${CMAKE_COMMAND} -S ${proj} -B ${d_unix}
        -DXSPE_SRC=${SRC} -DTEST_PLAT=unix -DXSPE_HOSTISA_DEVICE=znver2
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
set(all "${out}${err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "known XSPE_HOSTISA_DEVICE=znver2 failed (${rc}):\n${all}")
endif()
if(NOT all MATCHES "hostisa: unix \\(platform\\) with the device's rows: znver2")
    message(FATAL_ERROR "missing override status line for znver2:\n${all}")
endif()

# 4. Known override (unix + znver1 -> src/hostisa/platform/unix-znver1.lisp) succeeds
set(d_unix_z1 ${OUT}/unix-znver1)
execute_process(COMMAND ${CMAKE_COMMAND} -S ${proj} -B ${d_unix_z1}
        -DXSPE_SRC=${SRC} -DTEST_PLAT=unix -DXSPE_HOSTISA_DEVICE=znver1
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
set(all "${out}${err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "known XSPE_HOSTISA_DEVICE=znver1 failed (${rc}):\n${all}")
endif()
if(NOT all MATCHES "hostisa: unix \\(platform\\) with the device's rows: znver1")
    message(FATAL_ERROR "missing override status line for znver1:\n${all}")
endif()

message(STATUS "cmake_hostisa_device: passed")
