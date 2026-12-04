# SPDX-License-Identifier: GPL-3.0-or-later
xspe_eval_test(isel_spu ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${XSPE_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/spu.lisp)
xspe_eval_test(isel_tile ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${XSPE_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/tile.lisp)
# SPU -> x86-64 lane by lane (src/isel/x86vec.lisp, spux86l.lisp): the lane tiles off the SDM,
# every lane covering proved by SAT (lane and register), the identities, mutants refuted
xspe_eval_test(isel_spux86l ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86} ${CMAKE_CURRENT_LIST_DIR}/spux86l.lisp)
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
# 6502 -> 6502: one description as guest and host (src/isel/m65.lisp,
# m65m65.lisp), the NMOS 6502's tiles priced by their cycles, every
# covering against the guest instruction on random state
xspe_m6502_files(isel_m65_l mos6502 OFF)
xspe_eval_test(isel_m65 ${XSPE_CORE} ${isel_m65_l} ${XSPE_ISEL_CORE} ${XSPE_ISEL_M65} ${XSPE_ISEL_M65M65}
    ${CMAKE_CURRENT_LIST_DIR}/m65.lisp)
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
# x86 block/DAG MCA cost model (ctil's src/mca.c, src/isel/mca.lisp, src/isel/x86.lisp)
xspe_eval_test(isel_mca ${isel_ppcx86_lisp} ${CMAKE_CURRENT_LIST_DIR}/mca.lisp)
if(XSPE_UCAS_DIR AND EXISTS ${XSPE_UCAS_DIR}/src/x86mca.c AND EXISTS ${XSPE_UCAS_DIR}/src/x86data.c)
    add_executable(ctil_mca_diff
        ${PROJECT_SOURCE_DIR}/tests/ctil/mca_diff.c
        ${PROJECT_SOURCE_DIR}/tools/ctil/src/mca.c
        ${XSPE_UCAS_DIR}/src/x86mca.c
        ${XSPE_UCAS_DIR}/src/x86data.c)
    target_compile_definitions(ctil_mca_diff PRIVATE CTIL_MCA_STANDALONE)
    target_include_directories(ctil_mca_diff PRIVATE
        ${PROJECT_SOURCE_DIR}/tools/ctil/src
        ${XSPE_UCAS_DIR}/src)
    target_compile_options(ctil_mca_diff PRIVATE -Wall -Wextra -Wno-unused-parameter)
    set_source_files_properties(${XSPE_UCAS_DIR}/src/x86data.c ${XSPE_UCAS_DIR}/src/x86mca.c
        PROPERTIES COMPILE_OPTIONS "-Wno-comment -Wno-unused-parameter")
    target_link_libraries(ctil_mca_diff PRIVATE m)
    add_test(NAME ctil_mca_diff COMMAND $<TARGET_FILE:ctil_mca_diff>)
endif()
# flat C e-graph, DAG fusion cover with demanded bits, and SAT-proved Ruler rule inference
xspe_eval_test(isel_feg ${XSPE_CORE} ${XSPE_PPC} ${XSPE_ISEL_CORE} ${CMAKE_CURRENT_LIST_DIR}/feg.lisp)
xspe_eval_test(isel_fuse ${XSPE_CORE} ${XSPE_PPC} ${XSPE_ISEL_CORE} ${CMAKE_CURRENT_LIST_DIR}/fuse.lisp)
xspe_eval_test(isel_rules ${isel_ppcx86_lisp} ${CMAKE_CURRENT_LIST_DIR}/rules.lisp)
add_executable(ctil_feg_test
    ${PROJECT_SOURCE_DIR}/tests/ctil/feg_test.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/feg.c)
target_compile_definitions(ctil_feg_test PRIVATE CTIL_FEG_STANDALONE)
target_include_directories(ctil_feg_test PRIVATE ${PROJECT_SOURCE_DIR}/tools/ctil/src)
target_compile_options(ctil_feg_test PRIVATE -Wall -Wextra -Wno-unused-parameter)
add_test(NAME ctil_feg_test COMMAND $<TARGET_FILE:ctil_feg_test>)
add_executable(ctil_fuse_test
    ${PROJECT_SOURCE_DIR}/tests/ctil/fuse_test.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/fuse.c)
target_compile_definitions(ctil_fuse_test PRIVATE CTIL_FUSE_STANDALONE)
target_include_directories(ctil_fuse_test PRIVATE ${PROJECT_SOURCE_DIR}/tools/ctil/src)
target_compile_options(ctil_fuse_test PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(ctil_fuse_test PRIVATE m)
add_test(NAME ctil_fuse_test COMMAND $<TARGET_FILE:ctil_fuse_test>)
add_executable(ctil_rules_test
    ${PROJECT_SOURCE_DIR}/tests/ctil/rules_test.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/rules.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/feg.c)
target_compile_definitions(ctil_rules_test PRIVATE CTIL_RULES_STANDALONE CTIL_FEG_STANDALONE)
target_include_directories(ctil_rules_test PRIVATE ${PROJECT_SOURCE_DIR}/tools/ctil/src)
target_compile_options(ctil_rules_test PRIVATE -Wall -Wextra -Wno-unused-parameter)
add_test(NAME ctil_rules_test COMMAND $<TARGET_FILE:ctil_rules_test>)
# prover extensions: modular polynomial identity mod 2^w (poly.c) & restoring udivrem (sat.c)
xspe_eval_test(isel_poly ${XSPE_CORE} ${XSPE_PPC} ${XSPE_ISEL_CORE} ${CMAKE_CURRENT_LIST_DIR}/poly.lisp)
add_executable(ctil_poly_test
    ${PROJECT_SOURCE_DIR}/tests/ctil/poly_test.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/poly.c)
target_compile_definitions(ctil_poly_test PRIVATE CTIL_POLY_STANDALONE)
target_include_directories(ctil_poly_test PRIVATE ${PROJECT_SOURCE_DIR}/tools/ctil/src)
target_compile_options(ctil_poly_test PRIVATE -Wall -Wextra -Wno-unused-parameter)
add_test(NAME ctil_poly_test COMMAND $<TARGET_FILE:ctil_poly_test>)
# CEGIS with SAT holes, GF(2) affine solver, constant templates, and O(1) snippet DB
xspe_eval_test(isel_holes ${isel_ppcx86_lisp} ${CMAKE_CURRENT_LIST_DIR}/holes.lisp)
add_executable(ctil_holes_test
    ${PROJECT_SOURCE_DIR}/tests/ctil/holes_test.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/holes.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/rules.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/feg.c)
target_compile_definitions(ctil_holes_test PRIVATE CTIL_HOLES_STANDALONE CTIL_RULES_STANDALONE CTIL_FEG_STANDALONE)
target_include_directories(ctil_holes_test PRIVATE ${PROJECT_SOURCE_DIR}/tools/ctil/src)
target_compile_options(ctil_holes_test PRIVATE -Wall -Wextra -Wno-unused-parameter)
add_test(NAME ctil_holes_test COMMAND $<TARGET_FILE:ctil_holes_test>)
# STOKE MCMC superoptimizer (CPU reference + Vulkan GPU-parallel chains + CEGIS SAT)
xspe_eval_test(isel_stoke ${isel_ppcx86_lisp} ${CMAKE_CURRENT_LIST_DIR}/stoke.lisp)
# Unified ported engines wired into isel plan search (PPU + SPU + CEGIS)
xspe_eval_test(isel_port ${XSPE_CORE} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_SPIRV} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${XSPE_ISEL_SPUSPV} ${XSPE_ISEL_X86} ${isel_x86_tiles} ${XSPE_ISEL_PPCX86} ${CMAKE_CURRENT_LIST_DIR}/port.lisp)
add_executable(ctil_stoke_test
    ${PROJECT_SOURCE_DIR}/tests/ctil/stoke_test.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/stoke.c
    ${PROJECT_SOURCE_DIR}/tools/ctil/src/stoke_vk.c)
target_compile_definitions(ctil_stoke_test PRIVATE CTIL_STOKE_STANDALONE)
target_include_directories(ctil_stoke_test PRIVATE ${PROJECT_SOURCE_DIR}/tools/ctil/src)
target_compile_options(ctil_stoke_test PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(ctil_stoke_test PRIVATE m)
add_test(NAME ctil_stoke_test COMMAND $<TARGET_FILE:ctil_stoke_test>)
# XSPE_STOKE_GPU is declared by xspe_switch(stoke-gpu ...) in cmake/switch.cmake
if(XSPE_STOKE_GPU)
    if(NOT CTIL_STOKE_HAVE_VULKAN)
        message(FATAL_ERROR "XSPE_STOKE_GPU=${XSPE_STOKE_GPU}: Vulkan backend not compiled (need vulkan/vulkan.h, libvulkan, and glslangValidator or glslc)")
    endif()
    if(NOT XSPE_VK_LIMITS STREQUAL "device")
        message(FATAL_ERROR "XSPE_STOKE_GPU=${XSPE_STOKE_GPU}: requires a Vulkan device (XSPE_VK_LIMITS=${XSPE_VK_LIMITS}, expected device)")
    endif()
    add_executable(ctil_stoke_gpu
        ${PROJECT_SOURCE_DIR}/tests/ctil/stoke_gpu_test.c
        ${PROJECT_SOURCE_DIR}/tools/ctil/src/stoke.c
        ${PROJECT_SOURCE_DIR}/tools/ctil/src/stoke_vk.c
        ${CTIL_STOKE_SPV_H})
    target_compile_definitions(ctil_stoke_gpu PRIVATE CTIL_STOKE_STANDALONE CTIL_HAVE_VULKAN=1)
    target_include_directories(ctil_stoke_gpu PRIVATE
        ${PROJECT_SOURCE_DIR}/tools/ctil/src
        ${CTIL_VULKAN_INCLUDE}
        ${CTIL_STOKE_SPV_DIR})
    target_compile_options(ctil_stoke_gpu PRIVATE -Wall -Wextra -Wno-unused-parameter)
    target_link_libraries(ctil_stoke_gpu PRIVATE ${CTIL_VULKAN_LIB} m)
    add_dependencies(ctil_stoke_gpu ctil_stoke_spv_gen)
    add_test(NAME ctil_stoke_gpu COMMAND $<TARGET_FILE:ctil_stoke_gpu>)
    set_tests_properties(ctil_stoke_gpu PROPERTIES RUN_SERIAL TRUE)
else()
    message(STATUS "ctil_stoke_gpu: not registered (XSPE_STOKE_GPU is ${XSPE_STOKE_GPU}; pass -DXSPE_STOKE_GPU=ON on a system with a Vulkan compute device)")
endif()
if(CTIL_STOKE_HAVE_VULKAN AND XSPE_SPIRV_VAL)
    add_test(NAME ctil_stoke_spv_val COMMAND ${XSPE_SPIRV_VAL} ${CTIL_STOKE_SPV})
else()
    message(STATUS "ctil_stoke_spv_val: not registered (CTIL_STOKE_HAVE_VULKAN is ${CTIL_STOKE_HAVE_VULKAN}, XSPE_SPIRV_VAL is ${XSPE_SPIRV_VAL})")
endif()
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
    # R3000A -> IA-32 (src/isel/i386.lisp, mipsi386.lisp): each model's tiles, priced by its cost model (i486:
    # intel486, i586: p5, i686: p6); every covering sampled and proved; the forms of the plans, each in the
    # model. Then the host map (:xor k) of the build model: the XOR in the access plans
    set(xspe_i386_cost_i486 i486)
    set(xspe_i386_cost_i586 p5)
    set(xspe_i386_cost_i686 p6)
    foreach(m i486 i586 i686)
        i386_files(f ${m} ${PROJECT_SOURCE_DIR}/tests/isa/i386/feat0.lisp)
        set(mipsi386_${m} ${XSPE_CORE} ${XSPE_MIPS} ${f} ${PROJECT_SOURCE_DIR}/src/isa/i386/cost/${xspe_i386_cost_${m}}.lisp
            ${PROJECT_SOURCE_DIR}/src/isa/i386/cost.lisp ${XSPE_ISEL_CORE} ${XSPE_ISEL_I386} ${XSPE_ISEL_MIPSI386})
        xspe_eval_test(isel_mipsi386_${m} ${mipsi386_${m}} ${CMAKE_CURRENT_LIST_DIR}/mipsi386.lisp)
    endforeach()
    list(REMOVE_ITEM mipsi386_i686 ${XSPE_CORE})
    xspe_eval_test(isel_mipsi386_xor ${XSPE_CORE} ${PROJECT_SOURCE_DIR}/tests/isa/x86/map-xor.lisp ${mipsi386_i686}
        ${CMAKE_CURRENT_LIST_DIR}/mipsi386x.lisp)
endif()
# VR4300 -> IA-32 (i486), an HLE build's (tests/isa/mips/vrhle.lisp): a 64-bit register as two halves of 32
# bits, "high = the sign of low" where proved (mipsi386.lisp); every plan proved. The VR4300 alone, without
# a machine's bus, in any build
xspe_mips_files(isel_vr vr4300 OFF)
i386_files(isel_vr_i386 i486 ${PROJECT_SOURCE_DIR}/tests/isa/i386/feat0.lisp)
xspe_eval_test(isel_vr4300i386 ${XSPE_CORE} ${PROJECT_SOURCE_DIR}/tests/isa/mips/vrhle.lisp ${isel_vr} ${isel_vr_i386}
    ${PROJECT_SOURCE_DIR}/src/isa/i386/cost/i486.lisp ${PROJECT_SOURCE_DIR}/src/isa/i386/cost.lisp
    ${XSPE_ISEL_CORE} ${XSPE_ISEL_I386} ${XSPE_ISEL_MIPSI386} ${CMAKE_CURRENT_LIST_DIR}/vr4300i386.lisp)
# 680x0 -> 680x0: the 68020 as its own host and as the 68000's, the 68060 as its own
# (src/isel/m68k.lisp, m68km68k.lisp), every covering against the guest instruction on random inputs
xspe_eval_test(isel_m68k ${XSPE_CORE} ${XSPE_M68K} ${XSPE_ISEL_CORE} ${XSPE_ISEL_M68K} ${XSPE_ISEL_M68KM68K}
    ${CMAKE_CURRENT_LIST_DIR}/m68k.lisp)
# SuperH -> SuperH: the SH-2 as its own host and as the SH-1's, the SH-4 as its own
# (src/isel/sh.lisp, shsh.lisp), every covering against the guest instruction on random inputs
xspe_eval_test(isel_sh ${XSPE_CORE} ${XSPE_SH} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SH} ${XSPE_ISEL_SHSH}
    ${CMAKE_CURRENT_LIST_DIR}/sh.lisp)
# PDP-11 -> PDP-11: the J-11 as its own host and as the LSI-11's, the 11/70 as its own
# (src/isel/p11.lisp, p11p11.lisp), every covering against the guest instruction on random inputs
xspe_eval_test(isel_p11 ${XSPE_CORE} ${XSPE_PDP11} ${XSPE_ISEL_CORE} ${XSPE_ISEL_P11} ${XSPE_ISEL_P11P11}
    ${CMAKE_CURRENT_LIST_DIR}/p11.lisp)
# Alpha -> Alpha: the EV67 as its own host and as the EV4's and the EV56's, the EV5 as its own
# (src/isel/alpha.lisp, alphaalpha.lisp), every covering against the guest instruction on random inputs
xspe_eval_test(isel_alpha ${XSPE_CORE} ${XSPE_ALPHA} ${XSPE_ISEL_CORE} ${XSPE_ISEL_ALPHA} ${XSPE_ISEL_ALPHAALPHA}
    ${CMAKE_CURRENT_LIST_DIR}/alpha.lisp)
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
# AArch32 -> x86-64 (src/isel/a32x86.lisp): the plans of the instructions
# a32names.lisp lists, checked on samples, the conditions' plans, and each
# covering proved by SAT (a32x86p.lisp); on the Vita's model, a9, whatever the
# build's XSPE_A32_MODEL
list(TRANSFORM XSPE_A32 REPLACE "/model/${XSPE_A32_MODEL}\\.lisp$" "/model/a9.lisp" OUTPUT_VARIABLE isel_a32_a9)
set(isel_a32x86_lisp ${XSPE_CORE} ${isel_a32_a9} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_A32X86}
    ${CMAKE_CURRENT_LIST_DIR}/a32names.lisp)
xspe_eval_test(isel_a32 ${isel_a32x86_lisp} ${CMAKE_CURRENT_LIST_DIR}/a32.lisp)
xspe_eval_test(isel_prove_a32 ${isel_a32x86_lisp} ${CMAKE_CURRENT_LIST_DIR}/provea32.lisp)
# the generic front's (src/isel/front.lisp) other clients on the x86-64 table: the SPU (128-bit
# registers, the local store as a declared space) and A64 (the wide space, register 31, NZCV),
# every covering checked on samples and proved
xspe_eval_test(isel_spux86 ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86}
    ${CMAKE_CURRENT_LIST_DIR}/x86model.lisp ${CMAKE_CURRENT_LIST_DIR}/spux86.lisp)
xspe_eval_test(isel_a64x86 ${XSPE_CORE} ${XSPE_A64} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_A64X86}
    ${CMAKE_CURRENT_LIST_DIR}/a64x86.lisp)
# a pair's plan search past its limit stops, the pair and the limit said, where a build would seem
# to hang (src/isel/front.lisp, pair-search)
xspe_eval_test(isel_pairsearch ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86}
    ${CMAKE_CURRENT_LIST_DIR}/pairsearch.lisp)
# its golden file is the search's own error: in workers the error comes through WORKER-MAP, with the
# instruction of the worker that met the limit first, which changes from run to run
set_tests_properties(isel_pairsearch PROPERTIES ENVIRONMENT CTIL_WORKERS=1)
# the same limit in 4 workers: the search stops, and the error names the work, an instruction and the limit
add_test(NAME isel_pairsearchw
    COMMAND $<TARGET_FILE:ctil> --eval ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86}
        ${XSPE_ISEL_SPUX86} ${CMAKE_CURRENT_LIST_DIR}/pairsearch.lisp)
set_tests_properties(isel_pairsearchw PROPERTIES ENVIRONMENT CTIL_WORKERS=4
    PASS_REGULAR_EXPRESSION "the spu plan search: [a-z0-9]+, in one of 4 workers, failed: [^\n]*search ran past its limit of 0 s"
    FAIL_REGULAR_EXPRESSION "not reached")
# the float exact cases (src/isel/fexact.lisp): facts, conditions, sampled checks in every mode,
# and the prover's float questions
xspe_eval_test(isel_fexact ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${CMAKE_CURRENT_LIST_DIR}/fexact.lisp)
# SPU single precision on x86-64 in an hle build: the float coverings proved, each plan run by the
# x86 model on edge operands against the interpreter
xspe_eval_test(isel_spux86f ${XSPE_CORE} ${CMAKE_CURRENT_LIST_DIR}/../isa/spu/hlebuild.lisp ${XSPE_SPU}
    ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86} ${CMAKE_CURRENT_LIST_DIR}/x86model.lisp
    ${CMAKE_CURRENT_LIST_DIR}/spux86f.lisp)
# the SPU's searches over the whole table run up to 1793 s on the slowest host measured: an hour
# each, whatever a run's global --timeout
set_tests_properties(isel_spux86 isel_spux86l isel_spux86f PROPERTIES TIMEOUT 3600)
# an SPU instruction's plan the same whatever the search did before it (tile.lisp, *cover-scratch*)
xspe_eval_test(isel_coverord ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86}
    ${CMAKE_CURRENT_LIST_DIR}/coverord.lisp)
# a cover with its own memo table, inside another cover: it does not read the covers that met a cycle there
xspe_eval_test(isel_covermem ${XSPE_CORE} ${XSPE_ISEL_CORE} ${CMAKE_CURRENT_LIST_DIR}/covermem.lisp)
# the SPU's plans searched in 4 workers (src/core/worker.lisp) the same, byte for byte, as in one process
xspe_eval_test(isel_workers ${XSPE_CORE} ${XSPE_SPU} ${XSPE_X86} ${XSPE_ISEL_CORE} ${XSPE_ISEL_X86} ${XSPE_ISEL_SPUX86}
    ${CMAKE_CURRENT_LIST_DIR}/workers.lisp)
set_tests_properties(isel_workers PROPERTIES ENVIRONMENT CTIL_WORKERS=4)
