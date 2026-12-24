# SPDX-License-Identifier: GPL-3.0-or-later
# The Q35 machine's tests (src/sys/q35). The firmware is the user's, never in git: XSPE_Q35_BIOS names
# SeaBIOS's bios-256k.bin (QEMU installs one in share/qemu) and registers q35_seabios_post.
xspe_test_input(XSPE_Q35_BIOS FILEPATH "SeaBIOS's bios-256k.bin, as QEMU 11.1.2 installs it ([SEABIOS], docs/refs.md)"
    q35_seabios_post q35_state q35_long64 q35_pm86)
# - q35_mem, in every build: the memory map alone (mem.lisp here, on a bus with no devices): accesses that cross A0000h
#   and 100000h. It compares with its own values and ends with an error when one is wrong
set(xspe_q35_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/storage/pflash/files.cmake)
set(xspe_q35_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_q35_saved})
add_test(NAME q35_mem
    COMMAND $<TARGET_FILE:ctil> --eval ${xspe_ctil_cache_args} ${XSPE_CORE} ${XSPE_LIB} ${xspe_q35_files}
        ${CMAKE_CURRENT_LIST_DIR}/memhead.lisp ${PROJECT_SOURCE_DIR}/src/sys/q35/params.lisp ${XSPE_CORE_BUSMAP}
        ${PROJECT_SOURCE_DIR}/src/sys/q35/mem.lisp ${CMAKE_CURRENT_LIST_DIR}/mem.lisp)
if(NOT XSPE_MACHINE STREQUAL "q35" OR NOT TARGET ${XSPE_PREFIX})
    return()
endif()
# - q35_seabios_post: SeaBIOS with no disc, 900 frames (15 s of the machine's time) headless: its debugcon
#   lines (post.cmake) from the banner through fw_cfg, PCI, SMM, the PM timer, the VGA BIOS and the PS/2
#   keyboard to "No bootable device"
if(XSPE_Q35_BIOS_GIVEN)
    add_test(NAME q35_seabios_post
        COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DBIOS=${XSPE_Q35_BIOS}
            -P ${CMAKE_CURRENT_LIST_DIR}/post.cmake)
    set_tests_properties(q35_seabios_post PROPERTIES TIMEOUT 300)
    # - q35_state: a save state loaded in the same run runs on from its own frame (state.cmake)
    add_test(NAME q35_state
        COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DBIOS=${XSPE_Q35_BIOS}
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/q35_state -P ${CMAKE_CURRENT_LIST_DIR}/state.cmake)
    set_tests_properties(q35_state PROPERTIES TIMEOUT 300)
endif()
# Boot sectors of the tests' own (assembled with nasm when the build finds it; boot.cmake), each with the
# debugcon text QEMU 11.1.2 -machine q35 gives for it:
# - q35_long64 (long64.asm): 64-bit mode, five ticks of the HPET's timer 0 through a 64-bit IDT
# - q35_pm86 (pm86.asm): SAHF's EFLAGS (IOPL kept), LAR, a call gate to CPL 0 with a parameter, the I/O permission bit map, a 16-bit TSS,
#   virtual-8086 mode's entry, INT n and exit
# - q35_repio (repio.asm): REP OUTSB to debugcon and REP INSB of fw_cfg's signature, CX, SI and DI after them
find_program(XSPE_NASM nasm)
foreach(t long64:LtttttK pm86:PSLGgXTtVivnK repio:RocQEMUK)
    string(REPLACE ":" ";" t ${t})
    list(GET t 0 name)
    list(GET t 1 want)
    if(XSPE_Q35_BIOS_GIVEN AND XSPE_NASM)
        add_test(NAME q35_${name}
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DBIOS=${XSPE_Q35_BIOS} -DNASM=${XSPE_NASM}
                -DSRC=${CMAKE_CURRENT_LIST_DIR}/${name}.asm -DOUT=${CMAKE_CURRENT_BINARY_DIR}/q35_${name}
                -DWANT=${want} -P ${CMAKE_CURRENT_LIST_DIR}/boot.cmake)
        set_tests_properties(q35_${name} PROPERTIES TIMEOUT 300)
    elseif(XSPE_Q35_BIOS_GIVEN)
        message(STATUS "q35_${name} not registered: no nasm to assemble tests/sys/q35/${name}.asm")
    endif()
endforeach()
