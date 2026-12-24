# SPDX-License-Identifier: GPL-3.0-or-later
# cxx.cmake: cxxparse, the C++ front end's parser as a program: xcc's sources up to its preprocessor, then
# tools/xcc/cxx/. Included by tools/xcc/CMakeLists.txt, whose xcc_lisp, xcc_set, xcc_ctil and xcc_rt it takes.
set(cxx_lisp)
foreach(f ${xcc_lisp})
    list(APPEND cxx_lisp ${f})
    if(f MATCHES "/tools/xcc/src/ppdir\\.lisp$")
        break()
    endif()
endforeach()
foreach(f package lex tree names sema gram parse main)
    list(APPEND cxx_lisp ${PROJECT_SOURCE_DIR}/tools/xcc/cxx/${f}.lisp)
endforeach()
add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/cxxparse.c
    COMMAND $<TARGET_FILE:${xcc_ctil}> ${xcc_set} --emit ${CMAKE_CURRENT_BINARY_DIR}/cxxparse.c --prefix cxx ${cxx_lisp}
    DEPENDS ${xcc_ctil} ${cxx_lisp}
    COMMENT "ctil: tools/xcc/cxx (Lisp) to C"
    VERBATIM)
if(WIN32 OR XSPE_PLATFORM STREQUAL "win32")
    add_executable(cxxparse ${CMAKE_CURRENT_BINARY_DIR}/cxxparse.c ${xcc_rt}/win32/win32.c ${xcc_rt}/unix/media.c)
    target_include_directories(cxxparse PRIVATE ${xcc_rt}/common ${xcc_rt}/win32 ${xcc_rt}/unix)
    target_link_libraries(cxxparse PRIVATE ws2_32 winmm)
else()
    add_executable(cxxparse ${CMAKE_CURRENT_BINARY_DIR}/cxxparse.c ${xcc_rt}/unix/unix.c ${xcc_rt}/unix/media.c
        ${xcc_rt}/unix/oss.c)
    target_include_directories(cxxparse PRIVATE ${xcc_rt}/common ${xcc_rt}/unix)
    find_package(Threads REQUIRED)
    target_link_libraries(cxxparse PRIVATE m Threads::Threads)
endif()
set_target_properties(cxxparse PROPERTIES C_STANDARD 99 C_STANDARD_REQUIRED ON C_EXTENSIONS OFF)
target_compile_options(cxxparse PRIVATE -ffp-contract=off -w)
target_compile_definitions(cxxparse PRIVATE CTIL_PREFIX=cxx "CTIL_ENV_PREFIX=\"CXX_\"")
