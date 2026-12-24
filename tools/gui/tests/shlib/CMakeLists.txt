# SPDX-License-Identifier: GPL-3.0-or-later
# tests/shlib.sh: a small project that the GUI (and cmake) builds: a shared library with the properties that
# tools/cbcaot gives its own, and a program that loads it and prints what the project saw
cmake_minimum_required(VERSION 3.28)
project(shlib C)
set(XSPE_PREFIX kit)
if(APPLE)
    set(lib ${CMAKE_BINARY_DIR}/lib/libpart.dylib)
else()
    set(lib ${CMAKE_BINARY_DIR}/lib/libpart.so)
endif()
add_library(the-part SHARED part.c)
set_target_properties(the-part PROPERTIES OUTPUT_NAME part
    LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/lib
    INSTALL_NAME_DIR "@loader_path"
    BUILD_WITH_INSTALL_NAME_DIR ON)
target_compile_definitions(the-part PRIVATE PART=42)
add_executable(kit kit.c)
target_compile_definitions(kit PRIVATE "LIB=\"${lib}\"" POINTER=${CMAKE_SIZEOF_VOID_P}
    "SYSTEM=\"UNIX=${UNIX} APPLE=${APPLE} LINUX=${LINUX} BSD=${BSD}\"")
# only the SDK has it on macOS, whose folders come with project()
find_library(LIBM m REQUIRED)
target_link_libraries(kit PRIVATE ${CMAKE_DL_LIBS} ${LIBM})
add_dependencies(kit the-part)
