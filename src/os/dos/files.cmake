# SPDX-License-Identifier: GPL-3.0-or-later
# MS-DOS (README.md), in load order. XSPE_DOS_DECLS is the declarations alone, for a layer that shares the numbers and
# errors (src/os/townsos) and for the kit side's generator (tools/dos). XSPE_DOS_I386 is the binding to IA-32's
# real-address mode (isa.i386 with its system level), for a board that runs DOS on that CPU.
include(${CMAKE_CURRENT_LIST_DIR}/decls.cmake)
list(APPEND XSPE_LISP ${XSPE_DOS_DECLS})
# the host's files (HOST-FS-*), which another area of the build may have listed
if(NOT "${CMAKE_CURRENT_LIST_DIR}/../../lib/savefile.lisp" IN_LIST XSPE_LISP)
    list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/../../lib/savefile.lisp)
endif()
foreach(f state arena path file console fcb search proc int)
    list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/${f}.lisp)
endforeach()
set(XSPE_DOS_I386 ${CMAKE_CURRENT_LIST_DIR}/i386.lisp)
