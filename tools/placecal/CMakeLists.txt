# SPDX-License-Identifier: GPL-3.0-or-later
# placecal: live host-silicon cost calibrator & multi-silicon placement probe.
# Builds standalone with zero external shader-compiler or link-time Vulkan dependencies
# (libvulkan is loaded dynamically at runtime; falls back cleanly to CPU-only mode):
#
#   cmake -S tools/placecal -B build-placecal && cmake --build build-placecal
#   ./build-placecal/placecal --format all
cmake_minimum_required(VERSION 3.21)
if(PROJECT_IS_TOP_LEVEL OR NOT DEFINED PROJECT_NAME)
    project(placecal C)
endif()

add_executable(placecal placecal.c)
set_target_properties(placecal PROPERTIES C_STANDARD 99 C_STANDARD_REQUIRED ON C_EXTENSIONS OFF)
if(MSVC)
    target_compile_options(placecal PRIVATE /W4)
else()
    target_compile_options(placecal PRIVATE -Wall -Wextra -Werror)
endif()
if(NOT WIN32)
    target_link_libraries(placecal PRIVATE ${CMAKE_DL_LIBS} m)
endif()

if(PROJECT_IS_TOP_LEVEL)
    enable_testing()
    add_test(NAME placecal_mock_json COMMAND placecal --mock --format json)
    add_test(NAME placecal_mock_lisp COMMAND placecal --mock --format lisp)
endif()
