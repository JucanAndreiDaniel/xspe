# SPDX-License-Identifier: GPL-3.0-or-later
# The loader XSPE.COM (README.md): dosload.S, AT&T syntax, assembled by the C compiler (clang's
# integrated assembler) and linked to a flat .COM by ld.lld with dosload.ld. Built where the C
# compiler is clang and ld.lld is there; XSPE_DOSLOAD is its path then, else empty.
find_program(XSPE_LLD NAMES ld.lld ld.lld-19 ld.lld-18)
set(XSPE_DOSLOAD "" CACHE INTERNAL "the loader XSPE.COM")
if(CMAKE_C_COMPILER_ID MATCHES "Clang" AND XSPE_LLD)
    set(dl_dir ${CMAKE_CURRENT_SOURCE_DIR})
    set(dl_out ${CMAKE_CURRENT_BINARY_DIR}/XSPE.COM)
    # INT 21h's numbers, from src/os/dos's declarations
    set(dl_inc ${CMAKE_CURRENT_BINARY_DIR}/dos21.inc)
    include(${XSPE_OS_DIR}/dos/decls.cmake)
    add_custom_command(OUTPUT ${dl_inc}
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DOUT=${dl_inc} -P ${dl_dir}/../dos/inc.cmake
        DEPENDS ctil ${XSPE_DOS_DECLS} ${PROJECT_SOURCE_DIR}/src/core/package.lisp ${PROJECT_SOURCE_DIR}/src/lib/package.lisp
            ${dl_dir}/../dos/dosgen.lisp ${dl_dir}/../dos/inc.cmake
        COMMENT "dosload: dos21.inc"
        VERBATIM)
    add_custom_command(OUTPUT ${dl_out}
        COMMAND ${CMAKE_C_COMPILER} --target=i386-unknown-none-elf -I ${CMAKE_CURRENT_BINARY_DIR} -c ${dl_dir}/dosload.S -o ${CMAKE_CURRENT_BINARY_DIR}/dosload.o
        COMMAND ${XSPE_LLD} -m elf_i386 -T ${dl_dir}/dosload.ld ${CMAKE_CURRENT_BINARY_DIR}/dosload.o -o ${dl_out}
        DEPENDS ${dl_dir}/dosload.S ${dl_dir}/dosload.ld ${dl_inc}
        COMMENT "dosload: XSPE.COM"
        VERBATIM)
    add_custom_target(dosload ALL DEPENDS ${dl_out})
    set(XSPE_DOSLOAD ${dl_out} CACHE INTERNAL "the loader XSPE.COM")
else()
    message(STATUS "tools/dosload: XSPE.COM is not built (it needs clang and ld.lld)")
endif()
