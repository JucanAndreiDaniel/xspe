# SPDX-License-Identifier: GPL-3.0-or-later
lps3_eval_test(isel_spu ${LPS3_CORE} ${LPS3_PPC} ${LPS3_SPU} ${LPS3_SPIRV} ${LPS3_X86} ${LPS3_ISEL_CORE} ${LPS3_ISEL_SPUSPV} ${LPS3_ISEL_X86} ${LPS3_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/spu.lisp)
lps3_eval_test(isel_tile ${LPS3_CORE} ${LPS3_PPC} ${LPS3_SPU} ${LPS3_SPIRV} ${LPS3_X86} ${LPS3_ISEL_CORE} ${LPS3_ISEL_SPUSPV} ${LPS3_ISEL_X86} ${LPS3_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/tile.lisp)
lps3_eval_test(isel_ppu ${LPS3_CORE} ${LPS3_PPC} ${LPS3_SPU} ${LPS3_SPIRV} ${LPS3_X86} ${LPS3_ISEL_CORE} ${LPS3_ISEL_SPUSPV} ${LPS3_ISEL_X86} ${LPS3_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/ppu.lisp)
# RSX programs -> SPIR-V: the plans, the tiles' normal forms against the
# SPIR-V semantics, every covering against the RSX semantics on samples
set(rsxspv_lisp ${LPS3_CORE} ${LPS3_RSX} ${LPS3_SPIRV} ${LPS3_VK} ${LPS3_ISEL_CORE} ${LPS3_ISEL_RSXSPV})
lps3_eval_test(isel_rsxspv ${rsxspv_lisp} ${CMAKE_CURRENT_LIST_DIR}/rsxspv.lisp)
# every operation and GTA SA's programs translated; each module through spirv-val
find_program(LPS3_SPIRV_VAL spirv-val)
add_test(NAME isel_rsxspv_val
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DVAL=${LPS3_SPIRV_VAL}
        "-DINPUT=${rsxspv_lisp};${PROJECT_SOURCE_DIR}/tests/isa/rsx/gta.lisp;${CMAKE_CURRENT_LIST_DIR}/rsxval.lisp"
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/rsxval -DEXPECTED=${LPS3_GOLDEN_DIR}/isel_rsxspv_val.out
        -DACCEPT=${LPS3_ACCEPT} -DBIN=${PROJECT_BINARY_DIR} -DSRC=${PROJECT_SOURCE_DIR}
        -P ${CMAKE_CURRENT_LIST_DIR}/rsxval.cmake)
set_tests_properties(isel_rsxspv_val PROPERTIES LABELS golden)
# the run-time translator lowered to C (GTA SA's programs, precisions)
lps3_lower_test(rsxspv ${rsxspv_lisp} ${PROJECT_SOURCE_DIR}/tests/isa/rsx/gta.lisp ${CMAKE_CURRENT_LIST_DIR}/rsxlow.lisp)
# differential GPU tests: random and structured programs, the interpreters against the device
find_library(LPS3_VULKAN_LIB vulkan)
if(LPS3_VULKAN_INCLUDE AND LPS3_VULKAN_LIB)
    add_test(NAME isel_rsxspv_gpu
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${LPS3_CC_ARG}
            -DVKINC=${LPS3_VULKAN_INCLUDE} -DVKLIB=${LPS3_VULKAN_LIB}
            "-DINPUT=${rsxspv_lisp};${CMAKE_CURRENT_LIST_DIR}/rsxgpu.lisp" -DRUNNER=${CMAKE_CURRENT_LIST_DIR}/gpurun.c
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/rsxgpu -P ${CMAKE_CURRENT_LIST_DIR}/rsxgpu.cmake)
    set_tests_properties(isel_rsxspv_gpu PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " RUN_SERIAL TRUE)
endif()
# RV64 -> RV64: one description as guest and host (src/isel/rv64.lisp,
# rv64rv64.lisp), every covering against the guest instruction on random inputs
lps3_eval_test(isel_rv64 ${LPS3_CORE} ${LPS3_RV64} ${LPS3_ISEL_CORE} ${LPS3_ISEL_RV64} ${LPS3_ISEL_RV64RV64}
    ${CMAKE_CURRENT_LIST_DIR}/rv64.lisp)
# proofs instead of samples (src/isel/prove.lisp): the bit-blaster against
# CL, identities, and every integer covering of the CPU pairs proved by SAT
lps3_eval_test(isel_prove ${LPS3_CORE} ${LPS3_PPC} ${LPS3_SPU} ${LPS3_SPIRV} ${LPS3_X86} ${LPS3_ISEL_CORE} ${LPS3_ISEL_SPUSPV} ${LPS3_ISEL_X86} ${LPS3_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/prove.lisp)
lps3_eval_test(isel_prove_rv64 ${LPS3_CORE} ${LPS3_RV64} ${LPS3_ISEL_CORE} ${LPS3_ISEL_RV64} ${LPS3_ISEL_RV64RV64}
    ${CMAKE_CURRENT_LIST_DIR}/proverv.lisp)
# MIPS -> MIPS: the R5900 as its own host and as the R3000A's (src/isel/mips.lisp,
# mipsmips.lisp), every covering against the guest instruction on random inputs
# (not in a build whose machine maps MIPS memory, LPS3_MIPS_BUS: the loads and
# stores are then calls of its bus, src/isa/mips/bus.lisp, which no tile covers)
if(NOT LPS3_MIPS_BUS)
    lps3_eval_test(isel_mips ${LPS3_CORE} ${LPS3_MIPS} ${LPS3_ISEL_CORE} ${LPS3_ISEL_MIPS} ${LPS3_ISEL_MIPSMIPS}
        ${CMAKE_CURRENT_LIST_DIR}/mips.lisp)
endif()
