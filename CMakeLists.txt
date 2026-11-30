# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.28)
project(lisp-ps3 LANGUAGES C)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    # ctil evaluates the whole description at build time: build it optimised
    set(CMAKE_BUILD_TYPE RelWithDebInfo CACHE STRING "Build type" FORCE)
endif()

set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)

enable_testing()
include(cmake/deps.cmake)

# A build is made for the system that builds it (README, docs/design.md): every C target, and
# the C the tests and scripts compile from generated code, use the host CPU's full ISA.
set(LPS3_NATIVE_CFLAGS -march=native -mtune=native CACHE STRING "C flags for the building system's CPU")
include(CheckCCompilerFlag)
list(JOIN LPS3_NATIVE_CFLAGS " " lps3_native)
check_c_compiler_flag("${lps3_native}" LPS3_NATIVE_CFLAGS_OK)
if(NOT LPS3_NATIVE_CFLAGS_OK)
    message(FATAL_ERROR "${CMAKE_C_COMPILER} does not take LPS3_NATIVE_CFLAGS (${lps3_native})")
endif()
add_compile_options(${LPS3_NATIVE_CFLAGS})

# the C prefix of the code ctil emits (ctil --prefix; tests/prefix.cmake)
set(LPS3_PREFIX kit CACHE STRING "the C prefix of the generated code and the resolutes")
# the Vulkan limits: <build>/gen/vklimits.{lisp,h} (LPS3_VK_LIMITS, LPS3_VK_API, LPS3_VK_GPU)
include(cmake/vklimits.cmake)
# the building CPU's x86-64 features and cost model: <build>/gen/hostcpu.{lisp,h} (LPS3_X86_FEATURES)
include(cmake/hostcpu.cmake)

# the C compiler as scripts and tests run it on generated C (-DCC=${LPS3_CC}: a list),
# with the build's headers (<build>/gen/vklimits.h)
set(LPS3_CC ${CMAKE_C_COMPILER} ${LPS3_NATIVE_CFLAGS} -I${LPS3_GEN_DIR})
# ... as one -DCC= argument: ${LPS3_CC_ARG} in add_test, "${LPS3_CC_ARG}" in set() of a list
string(REPLACE ";" "\\;" lps3_cc_escaped "${LPS3_CC}")
set(LPS3_CC_ARG "-DCC=${lps3_cc_escaped}")

# ctil (Clisp TranspILer): the build-time transpiler (Common Lisp machine description -> C99)
add_subdirectory(tools/ctil)
include(cmake/kit.cmake)
if(LPS3_REGEN)
    add_subdirectory(tools/spvgen)
    add_subdirectory(tools/sdmgen)
    add_subdirectory(tools/vkgen)
    add_subdirectory(tools/rvgen)
    add_subdirectory(tools/sailscaf)
    add_subdirectory(tools/mipsgen)
    set(LPS3_UCAS_DIR "" CACHE PATH "a ucas checkout, for tools/costgen (the cost models)")
    if(LPS3_UCAS_DIR)
        add_subdirectory(tools/costgen)
    endif()
endif()
add_subdirectory(tests)
