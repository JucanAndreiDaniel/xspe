# SPDX-License-Identifier: GPL-3.0-or-later
# MS-DOS (src/os/dos), in any build with clang and ld.lld:
# - os_dos_prog: the include that the kit side's generator (tools/dos) writes, and the test programs assembled with it;
# - os_dos / lower_os_dos: they run on IA-32 in real-address mode over a board of the test's own (dos.lisp).
find_program(XSPE_DOS_CLANG NAMES clang)
find_program(XSPE_DOS_LLD NAMES ld.lld)
if(NOT XSPE_DOS_CLANG OR NOT XSPE_DOS_LLD)
    message(STATUS "os_dos: no clang or ld.lld, so no test of src/os/dos")
    return()
endif()
# IA-32 with its system level, whatever this build's machine takes
block(SCOPE_FOR VARIABLES PROPAGATE os_dos_in os_dos_gen)
    set(XSPE_I386_BUS ON)
    set(XSPE_I386_SYSTEM ON)
    set(XSPE_X86_BUS OFF)
    set(XSPE_X86_SYSTEM OFF)
    set(XSPE_GUESTS x86)
    set(XSPE_LISP)
    include(${PROJECT_SOURCE_DIR}/src/isa/x86/files.cmake)
    set(cpu ${XSPE_I386})
    set(XSPE_LISP)
    include(${PROJECT_SOURCE_DIR}/src/os/dos/files.cmake)
    set(os_dos_in ${XSPE_CORE} ${CMAKE_CURRENT_LIST_DIR}/build.lisp ${XSPE_LIB} ${cpu} ${XSPE_LISP} ${XSPE_DOS_I386})
    set(os_dos_gen ${XSPE_CORE} ${XSPE_LIB} ${XSPE_DOS_DECLS} ${PROJECT_SOURCE_DIR}/tools/dos/dosgen.lisp)
endblock()
set(os_dos_out ${CMAKE_CURRENT_BINARY_DIR}/os_dos)
file(MAKE_DIRECTORY ${os_dos_out})
list(JOIN os_dos_gen "|" os_dos_gen)
add_test(NAME os_dos_inc COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DRUN_CACHE=OFF
    "-DINPUT=${os_dos_gen}" -DOUT=${os_dos_out}/dosfn.inc -P ${PROJECT_SOURCE_DIR}/tools/isagen/buildgen.cmake)
set_tests_properties(os_dos_inc PROPERTIES FIXTURES_SETUP os_dos_inc)
add_test(NAME os_dos_prog COMMAND ${CMAKE_COMMAND} -DCC=${XSPE_DOS_CLANG} -DLLD=${XSPE_DOS_LLD} -DINC=${os_dos_out}
    -DSRC=${CMAKE_CURRENT_LIST_DIR} -DOUT=${os_dos_out}/progs.lisp -P ${CMAKE_CURRENT_LIST_DIR}/asm.cmake)
set_tests_properties(os_dos_prog PROPERTIES FIXTURES_REQUIRED os_dos_inc FIXTURES_SETUP os_dos_prog)
set(os_dos_in ${os_dos_in} ${CMAKE_CURRENT_LIST_DIR}/pkg.lisp ${os_dos_out}/progs.lisp ${CMAKE_CURRENT_LIST_DIR}/dos.lisp)
xspe_eval_test(os_dos ${os_dos_in} ${CMAKE_CURRENT_LIST_DIR}/run.lisp)
xspe_lower_test(os_dos ${os_dos_in})
set_tests_properties(os_dos lower_os_dos PROPERTIES FIXTURES_REQUIRED os_dos_prog)
