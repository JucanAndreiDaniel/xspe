# SPDX-License-Identifier: GPL-3.0-or-later
xspe_eval_test(isel_spu ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${XSPE_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/spu.lisp)
xspe_eval_test(isel_tile ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${XSPE_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/tile.lisp)
# the normalized vocabulary as isel reads it (docs/norm.md), on core's test ISA
xspe_eval_test(isel_norm ${XSPE_CORE} ${XSPE_ISEL_CORE} ${PROJECT_SOURCE_DIR}/tests/core/nisa.lisp ${CMAKE_CURRENT_LIST_DIR}/norm.lisp)
xspe_eval_test(isel_ppu ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${isel_x86_tiles} ${XSPE_ISEL_PPCX86} ${isel_ppu_plans} ${CMAKE_CURRENT_LIST_DIR}/ppu.lisp)
# RSX programs -> SPIR-V: the plans, the tiles' normal forms against the
# SPIR-V semantics, every covering against the RSX semantics on samples
set(rsxspv_lisp ${XSPE_CORE} ${XSPE_RSX} ${XSPE_SPIRV} ${XSPE_VK} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_RSXSPV})
# what prints the SPIR-V the RSX's programs become takes the tests' limits (tests/CMakeLists.txt)
set(rsxspv_lisp_pinned ${XSPE_CORE} ${XSPE_RSX} ${XSPE_SPIRV} ${XSPE_VK_PINNED} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_RSXSPV})
xspe_eval_test(isel_rsxspv ${rsxspv_lisp} ${CMAKE_CURRENT_LIST_DIR}/rsxspv.lisp)
# every operation and GTA SA's programs translated; each module through spirv-val
find_program(XSPE_SPIRV_VAL spirv-val)
add_test(NAME isel_rsxspv_val
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DVAL=${XSPE_SPIRV_VAL}
        "-DINPUT=${rsxspv_lisp_pinned};${PROJECT_SOURCE_DIR}/tests/isa/rsx/gta.lisp;${CMAKE_CURRENT_LIST_DIR}/rsxval.lisp"
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/rsxval -DEXPECTED=${XSPE_GOLDEN_DIR}/isel_rsxspv_val.out
        -DACCEPT=${XSPE_ACCEPT} -DBIN=${PROJECT_BINARY_DIR} -DSRC=${PROJECT_SOURCE_DIR}
        -P ${CMAKE_CURRENT_LIST_DIR}/rsxval.cmake)
set_tests_properties(isel_rsxspv_val PROPERTIES LABELS golden)
# the run-time translator lowered to C (GTA SA's programs, precisions)
# several instructions as one expression for the cover (src/isel/rsxspvshape.lisp)
xspe_eval_test(isel_rsxshape ${rsxspv_lisp_pinned} ${CMAKE_CURRENT_LIST_DIR}/rsxshape.lisp)
# the lane functions around an operation (precisions, modifiers, scale) covered, against their meaning
xspe_eval_test(isel_rsxspvlane ${rsxspv_lisp_pinned} ${CMAKE_CURRENT_LIST_DIR}/rsxspvlane.lisp)
# the vector functions around an operation (operand swizzle, masked and conditional write) covered, against
# their meaning and SPIR-V's
xspe_eval_test(isel_rsxspvvec ${rsxspv_lisp_pinned} ${CMAKE_CURRENT_LIST_DIR}/rsxspvvec.lisp)
xspe_lower_test(rsxspv ${rsxspv_lisp_pinned} ${PROJECT_SOURCE_DIR}/tests/isa/rsx/gta.lisp ${CMAKE_CURRENT_LIST_DIR}/rsxlow.lisp)
# differential GPU tests: random and structured programs, the interpreters against the device
find_library(XSPE_VULKAN_LIB vulkan)
if(XSPE_VULKAN_INCLUDE AND XSPE_VULKAN_LIB)
    add_test(NAME isel_rsxspv_gpu
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${XSPE_VK_PINNED_CC_ARG}
            -DVKINC=${XSPE_VULKAN_INCLUDE} -DVKLIB=${XSPE_VULKAN_LIB}
            "-DINPUT=${rsxspv_lisp_pinned};${CMAKE_CURRENT_LIST_DIR}/rsxgpu.lisp" -DRUNNER=${CMAKE_CURRENT_LIST_DIR}/gpurun.c
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/rsxgpu -P ${CMAKE_CURRENT_LIST_DIR}/rsxgpu.cmake)
    set_tests_properties(isel_rsxspv_gpu PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " RUN_SERIAL TRUE)
endif()
# RV64 -> RV64: one description as guest and host (src/isel/rv64.lisp,
# rv64rv64.lisp), every covering against the guest instruction on random inputs
xspe_eval_test(isel_rv64 ${XSPE_CORE} ${XSPE_RV64} ${XSPE_ISEL_CORE} ${XSPE_ISEL_RV64} ${XSPE_ISEL_RV64RV64}
    ${CMAKE_CURRENT_LIST_DIR}/rv64.lisp)
# proofs instead of samples (src/isel/prove.lisp): the bit-blaster against
# CL, identities, and every integer covering of the CPU pairs proved by SAT
xspe_eval_test(isel_prove ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${isel_x86_tiles} ${XSPE_ISEL_PPCX86} ${isel_ppu_plans} ${CMAKE_CURRENT_LIST_DIR}/prove.lisp)
xspe_eval_test(isel_prove_rv64 ${XSPE_CORE} ${XSPE_RV64} ${XSPE_ISEL_CORE} ${XSPE_ISEL_RV64} ${XSPE_ISEL_RV64RV64}
    ${CMAKE_CURRENT_LIST_DIR}/proverv.lisp)
# the e-graph (src/isel/egraph.lisp): every axiom proved by SAT, saturation,
# and PPU plans tiled over its classes against the tree cover's
set(isel_ppcx86_lisp ${XSPE_CORE} ${XSPE_PPC} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${isel_x86_tiles} ${XSPE_ISEL_PPCX86})
xspe_eval_test(isel_egraph ${isel_ppcx86_lisp} ${isel_ppu_plans} ${CMAKE_CURRENT_LIST_DIR}/egraph.lisp)
# CEGIS (src/isel/synth.lisp, ppcx86s.lisp): programs for what the covers
# leave to the interpreter, each proved
xspe_eval_test(isel_synth ${isel_ppcx86_lisp} ${CMAKE_CURRENT_LIST_DIR}/synth.lisp)
# the evaluator's C SYNTH-ENUMERATE (ctil's src/synth.c) against the Lisp
xspe_eval_test(isel_synthnative ${isel_ppcx86_lisp} ${CMAKE_CURRENT_LIST_DIR}/synthnative.lisp)
# the evaluator's C versions of the e-graph's functions (ctil's src/egraph.c) against the Lisp
xspe_eval_test(isel_egnative ${XSPE_CORE} ${XSPE_PPC} ${XSPE_ISEL_CORE} ${CMAKE_CURRENT_LIST_DIR}/egnative.lisp)
# the evaluator's C versions of the prover's gates and bit vectors (ctil's src/blast.c) against the Lisp
xspe_eval_test(isel_blastnative ${XSPE_CORE} ${XSPE_ISEL_CORE} ${CMAKE_CURRENT_LIST_DIR}/blastnative.lisp)
# the tiles the build made once (tests/CMakeLists.txt) against the ones made here
xspe_eval_test(isel_x86tiles ${isel_x86_tiles_in} ${CMAKE_CURRENT_LIST_DIR}/x86tiles1.lisp ${isel_x86_tiles}
    ${CMAKE_CURRENT_LIST_DIR}/x86tiles2.lisp)
# X86-ALL-TILES kept as one list (the indices of the tiles are kept per list), its tiles by operation
xspe_eval_test(isel_x86alltiles ${isel_ppcx86_lisp} ${CMAKE_CURRENT_LIST_DIR}/x86alltiles.lisp)
# X86-COST's kept answers against those computed now, the tables, the model, the forms and the tiles changed
xspe_eval_test(isel_x86costanswers ${isel_ppcx86_lisp} ${CMAKE_CURRENT_LIST_DIR}/x86costanswers.lisp)
# MIPS -> MIPS: the R5900 as its own host and as the R3000A's (src/isel/mips.lisp,
# mipsmips.lisp), every covering against the guest instruction on random inputs
# (not in a build whose machine maps MIPS memory, XSPE_MIPS_BUS: the loads and
# stores are then calls of its bus, src/isa/mips/bus.lisp, which no tile covers)
if(NOT XSPE_MIPS_BUS)
    xspe_eval_test(isel_mips ${XSPE_CORE} ${XSPE_MIPS} ${XSPE_ISEL_CORE} ${XSPE_ISEL_MIPS} ${XSPE_ISEL_MIPSMIPS}
        ${CMAKE_CURRENT_LIST_DIR}/mips.lisp)
endif()
# USSE programs (the PS Vita's shaders) -> SPIR-V (src/isel/ussespv*.lisp): the plans, each covering against the
# USSE semantics on samples; the translator evaluated and lowered (the same modules); spirv-val on its modules; the
# interpreter against the device (the RSX's runner, gpurun.c)
set(ussespv_lisp ${XSPE_CORE} ${XSPE_USSE} ${XSPE_SPIRV} ${XSPE_VK_PINNED} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_USSESPV})
xspe_eval_test(isel_ussespv ${ussespv_lisp} ${CMAKE_CURRENT_LIST_DIR}/ussespv.lisp)
xspe_lower_test(ussespv ${ussespv_lisp} ${CMAKE_CURRENT_LIST_DIR}/usselow.lisp)
add_test(NAME isel_ussespv_val
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DVAL=${XSPE_SPIRV_VAL}
        "-DINPUT=${ussespv_lisp};${CMAKE_CURRENT_LIST_DIR}/usselow.lisp;${CMAKE_CURRENT_LIST_DIR}/usseval.lisp"
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/usseval -P ${CMAKE_CURRENT_LIST_DIR}/usseval.cmake)
if(XSPE_VULKAN_INCLUDE AND XSPE_VULKAN_LIB)
    add_test(NAME isel_ussespv_gpu
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${XSPE_VK_PINNED_CC_ARG}
            -DVKINC=${XSPE_VULKAN_INCLUDE} -DVKLIB=${XSPE_VULKAN_LIB}
            "-DINPUT=${ussespv_lisp};${CMAKE_CURRENT_LIST_DIR}/ussegpu.lisp" -DRUNNER=${CMAKE_CURRENT_LIST_DIR}/gpurun.c
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/ussegpu -P ${CMAKE_CURRENT_LIST_DIR}/rsxgpu.cmake)
    set_tests_properties(isel_ussespv_gpu PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " RUN_SERIAL TRUE)
endif()
