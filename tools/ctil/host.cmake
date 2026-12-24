# SPDX-License-Identifier: GPL-3.0-or-later
# ctil in a cross build (CMAKE_CROSSCOMPILING; docs/ctil.md, "Cross builds"). The build's C compiler makes programs
# for the target, which this machine cannot run, and ctil runs during the build: every step that lowers Lisp to C
# (the kit, the plans, the tables, the tests' ctil) runs $<TARGET_FILE:ctil>. Here ctil, ctil2 and ctil_moved are
# imported targets, programs of the building machine:
#
#   -DXSPE_HOST_CTIL=<ctil>   a ctil of this machine, built before from the same revision (each of the three is it)
#   else                      ctil_host: tools/ctil/host, an external project made with the building machine's C
#                             compiler (cmake/buildcc.cmake: XSPE_BUILD_CC, CC_FOR_BUILD, HOSTCC, cc, gcc, clang)
#
# The steps that run them name the same targets as a native build, which makes ctil in three stages instead
# (tools/ctil/CMakeLists.txt). A cross build makes no ctil for the target.
set(XSPE_HOST_CTIL "" CACHE FILEPATH
    "cross builds: a ctil of the building machine, built from the same revision, in place of the one made here")
if(XSPE_TOOLS_CC STREQUAL "xcc")
    message(FATAL_ERROR "XSPE_TOOLS_CC=xcc in a cross build: xcc makes ctil for the target, which this machine "
        "cannot run; use XSPE_TOOLS_CC=cc (a ctil of this machine is made for the build's steps)")
endif()
set(ctil_host_names ctil ctil2 ctil_moved)
if(XSPE_HOST_CTIL)
    if(NOT EXISTS "${XSPE_HOST_CTIL}" OR IS_DIRECTORY "${XSPE_HOST_CTIL}")
        message(FATAL_ERROR "XSPE_HOST_CTIL=${XSPE_HOST_CTIL}: no such program")
    endif()
    foreach(name ${ctil_host_names})
        set(ctil_host_${name} ${XSPE_HOST_CTIL})
    endforeach()
    message(STATUS "Cross build: ctil is ${XSPE_HOST_CTIL} (XSPE_HOST_CTIL)")
else()
    include(${PROJECT_SOURCE_DIR}/cmake/buildcc.cmake)
    include(ExternalProject)
    set(ctil_host_dir ${CMAKE_CURRENT_BINARY_DIR}/host)
    set(ctil_host_suffix "")
    if(CMAKE_HOST_WIN32)
        set(ctil_host_suffix .exe)
    endif()
    set(ctil_host_byproducts)
    foreach(name ${ctil_host_names})
        set(ctil_host_${name} ${ctil_host_dir}/ctil/${name}${ctil_host_suffix})
        list(APPEND ctil_host_byproducts ${ctil_host_${name}})
    endforeach()
    # the target's flags stay out (they are the cross compiler's): the building machine's are options
    set(XSPE_BUILD_CFLAGS "" CACHE STRING "cross builds: C flags for the building machine's ctil")
    set(XSPE_BUILD_LDFLAGS "" CACHE STRING "cross builds: link flags for the building machine's ctil")
    string(REPLACE ";" "|" ctil_host_cc "${xspe_build_cc}")
    set(ctil_host_args
        -DCMAKE_C_COMPILER=${ctil_host_cc}
        "-DCMAKE_C_FLAGS=${XSPE_BUILD_CFLAGS}"
        "-DCMAKE_EXE_LINKER_FLAGS=${XSPE_BUILD_LDFLAGS}"
        -DXSPE_CTIL_GPU_BACKENDS=${XSPE_CTIL_GPU_BACKENDS}
        -DXSPE_BUILD_COST_CPU=${XSPE_BUILD_COST_CPU})
    if(CMAKE_BUILD_TYPE)
        list(APPEND ctil_host_args -DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE})
    endif()
    if(CMAKE_C_COMPILER_LAUNCHER)
        string(REPLACE ";" "|" ctil_host_launcher "${CMAKE_C_COMPILER_LAUNCHER}")
        list(APPEND ctil_host_args -DCMAKE_C_COMPILER_LAUNCHER=${ctil_host_launcher})
    endif()
    # BUILD_ALWAYS: the inner build sees a change to ctil's sources; when there is none it changes no file, and
    # the steps that run ctil stay done
    ExternalProject_Add(ctil_host
        SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/host
        BINARY_DIR ${ctil_host_dir}
        LIST_SEPARATOR |
        CMAKE_ARGS ${ctil_host_args}
        BUILD_COMMAND ${CMAKE_COMMAND} --build <BINARY_DIR> --target ${ctil_host_names}
        BUILD_ALWAYS ON
        BUILD_BYPRODUCTS ${ctil_host_byproducts}
        INSTALL_COMMAND ""
        USES_TERMINAL_CONFIGURE ON
        USES_TERMINAL_BUILD ON)
    message(STATUS "Cross build: ctil is ${ctil_host_ctil}, made by ${xspe_build_cc_text} (ctil_host)")
endif()
foreach(name ${ctil_host_names})
    add_executable(${name} IMPORTED GLOBAL)
    set_target_properties(${name} PROPERTIES IMPORTED_LOCATION ${ctil_host_${name}})
    if(TARGET ctil_host)
        add_dependencies(${name} ctil_host)
    endif()
endforeach()
