# SPDX-License-Identifier: GPL-3.0-or-later
# The N64 machine (src/sys/n64), in a build of it (XSPE_MACHINE=n64: its
# CPU accesses go through its memory map, src/isa/mips/bus.lisp): the
# hardware on hand-made cases (n64_dev; in an lle build n64_dev_lle, whose
# LLE-only cases differ), and the machine as a program, evaluated and
# lowered (n64_low, lower_n64_low).
if(XSPE_MACHINE STREQUAL "n64")
    set(n64_t ${CMAKE_CURRENT_LIST_DIR})
    set(n64_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_MIPS} ${XSPE_RDP} ${XSPE_N64})
    if(XSPE_MODE STREQUAL "lle")
        xspe_eval_test(n64_dev_lle ${n64_lisp} ${n64_t}/dev.lisp)
    else()
        xspe_eval_test(n64_dev ${n64_lisp} ${n64_t}/dev.lisp)
    endif()
    xspe_eval_test(n64_low ${n64_lisp} ${n64_t}/low.lisp ${n64_t}/run.lisp)
    xspe_lower_test(n64_low ${n64_lisp} ${n64_t}/low.lisp)
endif()

# a cartridge the user has (never in git): the binary boots it and runs
include(${PROJECT_SOURCE_DIR}/tests/input.cmake)
if(XSPE_MACHINE STREQUAL "n64")
    xspe_test_input(XSPE_TEST_N64_ROM FILEPATH "an N64 ROM image for the game run gamerun_n64_rom" gamerun_n64_rom)
endif()
if(XSPE_MACHINE STREQUAL "n64" AND TARGET ${XSPE_PREFIX} AND XSPE_TEST_N64_ROM_GIVEN)
    add_custom_target(gamerun_n64_rom
        COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> "-DROM=${XSPE_TEST_N64_ROM}" -DFRAMES=60
            -P ${CMAKE_CURRENT_LIST_DIR}/rom.cmake
        DEPENDS ${XSPE_PREFIX} USES_TERMINAL VERBATIM)
endif()
