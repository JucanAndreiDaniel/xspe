# SPDX-License-Identifier: GPL-3.0-or-later
# The loader: crypto and inflate vectors, ISO 9660 / PARAM.SFO, SELF
# decryption of a SELF built here, ELF loading and import binding, boot,
# the RTTI reader fed from an executable's symbols (rtti).
# Each checks itself; ctil --eval prints its golden output.
set(ldr_tests ${CMAKE_CURRENT_LIST_DIR})
# They load LV2's libraries and the loader's, which an lle build does not have (src/sys/ps3/machine.cmake).
if(NOT XSPE_MODE STREQUAL "lle")
    foreach(t crypto elf self iso prx mle edat pup pkg rtti match)
        xspe_eval_test(loader_${t} ${XSPE_CORE} ${XSPE_LIB} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_RSX} ${XSPE_LV2} ${XSPE_LOADER}
            ${ldr_tests}/check.lisp ${ldr_tests}/mkelf.lisp ${ldr_tests}/${t}.lisp)
    endforeach()
    # the same programs booted by an mle build (mlebuild.lisp, the model before the sources): the process enters
    # through the flash's liblv2.sprx, the tests' own (mkelf.lisp), and the firmware's modules load as such
    foreach(t elf prx mle match)
        xspe_eval_test(loader_${t}_mle ${XSPE_CORE} ${ldr_tests}/mlebuild.lisp ${XSPE_LIB} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_RSX}
            ${XSPE_LV2} ${XSPE_LOADER} ${ldr_tests}/check.lisp ${ldr_tests}/mkelf.lisp ${ldr_tests}/${t}.lisp)
    endforeach()
endif()

# The real disc, when there is one: the emulator binary boots it headless
# and runs it to its frame loop: the game run gamerun_kit_disc (kitdisc.cmake),
# not a test, so the suite runs anywhere. -DXSPE_TEST_DISC=<image>
include(${PROJECT_SOURCE_DIR}/tests/input.cmake)
xspe_test_input(XSPE_TEST_DISC FILEPATH "a PS3 disc image the game runs gamerun_kit_disc and gamerun_rec_disc boot" gamerun_kit_disc)
if(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3" AND XSPE_TEST_DISC_GIVEN)
    add_custom_target(gamerun_kit_disc
        COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> "-DDISC=${XSPE_TEST_DISC}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/kit_disc -DFRAMES=120 -DMIN_FLIPS=100
            -P ${ldr_tests}/kitdisc.cmake
        DEPENDS ${XSPE_PREFIX} USES_TERMINAL VERBATIM)
endif()

# the kit's SPU options: in its help with their defaults, a contradiction refused
# not in an lle build: its kit runs LV0 and LV1, with no LV2 loader and no SPU options
if(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3" AND NOT XSPE_MODE STREQUAL "lle")
    add_test(NAME kit_spu_options COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DHOST=${XSPE_THREADS_HOST}
        -P ${ldr_tests}/spuopts.cmake)
    set_tests_properties(kit_spu_options PROPERTIES TIMEOUT 120)
endif()

# a PPU program of ours, assembled and linked here (synth.s, synth.ld): the loader, its syscalls and its exit
find_program(XSPE_LLVM_MC llvm-mc)
find_program(XSPE_LD_LLD NAMES ld.lld ld.lld-19 ld.lld-18)
if(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3" AND NOT XSPE_MODE STREQUAL "lle" AND XSPE_LLVM_MC AND XSPE_LD_LLD)
    add_test(NAME ps3_synth COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DMC=${XSPE_LLVM_MC}
        -DLD=${XSPE_LD_LLD} -DSRC=${ldr_tests} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/ps3_synth -P ${ldr_tests}/synth.cmake)
    set_tests_properties(ps3_synth PROPERTIES TIMEOUT 60)
elseif(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3" AND NOT XSPE_MODE STREQUAL "lle")
    message(STATUS "ps3_synth: not registered, it needs llvm-mc and ld.lld")
endif()

# a PPU program of ours that draws with the RSX (../rsxdraw): its frame as the CPU's rasterizer draws it
if(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3" AND NOT XSPE_MODE STREQUAL "lle" AND XSPE_LLVM_MC AND XSPE_LD_LLD
        AND XSPE_GPU MATCHES "^(sw|nvrm|d3dkmt_nv)$")
    add_test(NAME ps3_rsxdraw COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches}
        -DCTIL_OPTS=@${xspe_ctil_optdir}/ps3_rsxdraw.rsp -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DMC=${XSPE_LLVM_MC}
        -DLD=${XSPE_LD_LLD} -DSRC=${ldr_tests}/../rsxdraw -DOUT=${CMAKE_CURRENT_BINARY_DIR}/ps3_rsxdraw
        -DEXPECTED=${XSPE_GOLDEN_DIR}/ps3_rsxdraw.out -DACCEPT=${XSPE_ACCEPT} -DBIN=${CMAKE_BINARY_DIR} "-DINPUT=${XSPE_CORE};${XSPE_RSX}"
        -P ${ldr_tests}/../rsxdraw/draw.cmake)
    set_tests_properties(ps3_rsxdraw PROPERTIES TIMEOUT 300 LABELS golden)
endif()
