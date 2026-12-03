# SPDX-License-Identifier: GPL-3.0-or-later
# The loader: crypto and inflate vectors, ISO 9660 / PARAM.SFO, SELF
# decryption of a SELF built here, ELF loading and import binding, boot.
# Each checks itself; ctil --eval prints its golden output.
set(ldr_tests ${CMAKE_CURRENT_LIST_DIR})
foreach(t crypto elf self iso)
    xspe_eval_test(loader_${t} ${XSPE_CORE} ${XSPE_LIB} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_RSX} ${XSPE_LV2} ${XSPE_LOADER}
        ${ldr_tests}/check.lisp ${ldr_tests}/mkelf.lisp ${ldr_tests}/${t}.lisp)
endforeach()

# The real disc, when there is one: the emulator binary boots it headless
# and runs it to its frame loop (kit_disc: disc.cmake). -DXSPE_TEST_DISC=<image>
set(XSPE_TEST_DISC "/tank/ps3/Grand Theft Auto - San Andreas (Europe) (En,Fr,De,Es,It,Ru).iso"
    CACHE FILEPATH "a PS3 disc image the kit_disc test boots")
if(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3")
    add_test(NAME kit_disc
        COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> "-DDISC=${XSPE_TEST_DISC}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/kit_disc -DFRAMES=120 -DMIN_FLIPS=100
            -P ${ldr_tests}/kitdisc.cmake)
    set_tests_properties(kit_disc PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " TIMEOUT 900 LABELS disc RUN_SERIAL TRUE)
endif()

# the kit's SPU options: in its help with their defaults, a contradiction refused
if(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3")
    add_test(NAME kit_spu_options COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -P ${ldr_tests}/spuopts.cmake)
    set_tests_properties(kit_spu_options PROPERTIES TIMEOUT 120)
endif()
