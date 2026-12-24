# SPDX-License-Identifier: GPL-3.0-or-later
# The Unix systems (src/os/unix, linux, freebsd), in any build:
# - lower_os_unix: a program of them serves calls with each system's numbers (unix.lisp, tests/golden/os_unix.out)
set(os_unix_in ${XSPE_CORE} ${XSPE_LIB})
block(SCOPE_FOR VARIABLES PROPAGATE os_unix_in os_unix_linux)
    set(XSPE_LISP)
    include(${PROJECT_SOURCE_DIR}/src/os/linux/files.cmake)
    set(os_unix_linux ${os_unix_in} ${XSPE_LISP})
    include(${PROJECT_SOURCE_DIR}/src/os/freebsd/files.cmake)
    list(REMOVE_DUPLICATES XSPE_LISP)
    list(APPEND os_unix_in ${XSPE_LISP})
endblock()
xspe_lower_test(os_unix ${os_unix_in} ${CMAKE_CURRENT_LIST_DIR}/unix.lisp)
# - os_unix_kit: on an x86-64 Linux host, the header a kit takes (tools/osgen/osnums.lisp) agrees with the host's
if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64")
    set(os_unix_nums ${PROJECT_SOURCE_DIR}/tools/isagen/core/package.lisp
        ${PROJECT_SOURCE_DIR}/tools/isagen/core/text.lisp ${PROJECT_SOURCE_DIR}/tools/ostrap/trapc.lisp
        ${os_unix_linux} ${PROJECT_SOURCE_DIR}/tools/osgen/osnums.lisp)
    string(REPLACE ";" "|" os_unix_nums "${os_unix_nums}")
    add_test(NAME os_unix_kit COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DRUN_CACHE=OFF
        -DCTIL_OPTS=@${xspe_ctil_optdir}/os_unix_kit.rsp "-DINPUT=${os_unix_nums}" -DCC=${CMAKE_C_COMPILER}
        -DSRC=${CMAKE_CURRENT_LIST_DIR}/kit.c -DOUT=${CMAKE_CURRENT_BINARY_DIR}/os_unix_kit
        -P ${CMAKE_CURRENT_LIST_DIR}/kit.cmake)
endif()
# - os_unix_regen: tools/osgen on the pinned tables would change none of the committed files
if(XSPE_REGEN)
    find_package(Python3 COMPONENTS Interpreter REQUIRED)
    add_test(NAME os_unix_regen COMMAND ${Python3_EXECUTABLE} -I ${PROJECT_SOURCE_DIR}/tools/osgen/osgen.py
        --src ${CMAKE_BINARY_DIR}/osgen-src --fetch --check)
endif()
# NetBSD and OpenBSD
include(${CMAKE_CURRENT_LIST_DIR}/netopen.cmake)
