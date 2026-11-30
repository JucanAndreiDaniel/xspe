# SPDX-License-Identifier: GPL-3.0-or-later
# The loader: crypto and inflate vectors, ISO 9660 / PARAM.SFO, SELF
# decryption of a SELF built here, ELF loading and import binding, boot.
# Each checks itself; ctil --eval prints its golden output.
set(ldr_tests ${CMAKE_CURRENT_LIST_DIR})
foreach(t crypto elf self iso)
    lps3_eval_test(loader_${t} ${LPS3_CORE} ${LPS3_LIB} ${LPS3_PPC} ${LPS3_RSX} ${LPS3_LV2} ${LPS3_LOADER}
        ${ldr_tests}/check.lisp ${ldr_tests}/mkelf.lisp ${ldr_tests}/${t}.lisp)
endforeach()

# The real disc, when there is one: the emulator binary boots it headless
# and runs it to its frame loop (kit_disc: disc.cmake). -DLPS3_TEST_DISC=<image>
set(LPS3_TEST_DISC "/tank/ps3/Grand Theft Auto - San Andreas (Europe) (En,Fr,De,Es,It,Ru).iso"
    CACHE FILEPATH "a PS3 disc image the kit_disc test boots")
if(TARGET ${LPS3_PREFIX} AND LPS3_MACHINE STREQUAL "ps3")
    add_test(NAME kit_disc
        COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${LPS3_PREFIX}> "-DDISC=${LPS3_TEST_DISC}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/kit_disc -DFRAMES=120 -DMIN_FLIPS=100
            -P ${ldr_tests}/kitdisc.cmake)
    set_tests_properties(kit_disc PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " TIMEOUT 900 LABELS disc RUN_SERIAL TRUE)
endif()
