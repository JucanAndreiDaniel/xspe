# SPDX-License-Identifier: GPL-3.0-or-later
# Mali (src/isa/mali): the tables and the Valhall decoder and encoder on each model (g615: v11, the command-stream
# frontend; g57: v9, job manager; g52: v7 Bifrost, job manager), whatever XSPE_MALI_MODEL the build loads. In REGEN
# mode (Mesa's tarball fetched): the committed gen/ against a fresh run of its generator, and the decoder judged by Mesa's
# own disassembly (bifrost/valhall/test/assembler-cases.txt).
set(mali_t ${CMAKE_CURRENT_LIST_DIR})
set(mali_src ${PROJECT_SOURCE_DIR}/src/isa/mali)
foreach(m g615 g57 g52)
    string(TOUPPER ${m} M)
    set(XSPE_MALI_${M} ${mali_src}/package.lisp ${mali_src}/model/${m}.lisp ${mali_src}/defxml.lisp
        ${mali_src}/gen/genxml.lisp ${mali_src}/defva.lisp ${mali_src}/gen/valhall.lisp ${mali_src}/valhall.lisp
        ${mali_src}/defbi.lisp ${mali_src}/gen/bifrost.lisp ${mali_src}/bifrost.lisp ${mali_src}/alu.lisp ${mali_src}/cs.lisp
        ${mali_src}/kmd.lisp ${mali_src}/drm.lisp ${mali_src}/defformats.lisp ${mali_src}/gen/formats.lisp
        ${mali_src}/formats.lisp)
    xspe_eval_test(mali_tables_${m} ${XSPE_CORE} ${XSPE_MALI_${M}} ${mali_t}/tables.lisp)
    xspe_eval_test(mali_cs_${m} ${XSPE_CORE} ${XSPE_MALI_${M}} ${mali_t}/cs.lisp)
    # pan_format.c's tables expanded here against Mesa's compiled ones (all architectures), the model's texel formats
    xspe_eval_test(mali_formats_${m} ${XSPE_CORE} ${XSPE_MALI_${M}} ${mali_t}/formats-mesa.lisp ${mali_t}/formats.lisp)
    # the ALU semantics (alu.lisp): the table against the model's ISA, values arithmetic fixes in each mode
    xspe_eval_test(mali_alu_${m} ${XSPE_CORE} ${XSPE_MALI_${M}} ${mali_t}/alumap.lisp ${mali_t}/alu.lisp)
    xspe_eval_test(mali_shader_${m} ${XSPE_CORE} ${XSPE_MALI_${M}}
        ${mali_src}/shader.lisp ${mali_src}/math.lisp ${mali_src}/message.lisp ${mali_src}/texture.lisp
        ${mali_t}/shader.lisp)
endforeach()
# the ALU semantics judged by NIR's constant folding (tests/isa/nirjudge.cmake: REGEN mode with
# XSPE_MESA_NIR_BUILD), in each flush-to-zero mode Mesa programs: Valhall's preserve, DX11 (32-bit flushed) and
# always; Bifrost's clause header, which Mesa leaves at preserve
include(${mali_t}/../nirjudge.cmake)
set(mali_ftz_preserve 0 0)
set(mali_ftz_dx11 1 0)
set(mali_ftz_always 1 1)
foreach(mm g615:preserve g615:dx11 g615:always g57:preserve g57:dx11 g57:always g52:preserve)
    string(REPLACE ":" ";" mm ${mm})
    list(GET mm 0 m)
    list(GET mm 1 mode)
    string(TOUPPER ${m} M)
    xspe_nir_judge(mali_alujudge_${m}_${mode} ${mali_t}/nirops.txt ${mali_ftz_${mode}} ${XSPE_CORE} ${XSPE_MALI_${M}}
        ${mali_t}/alumap.lisp JUDGE ${mali_t}/alujudge.lisp FOLDS ${mali_t}/alujudge-end.lisp)
endforeach()
# the Valhall decoder and encoder (v9 on)
foreach(m g615 g57)
    string(TOUPPER ${m} M)
    xspe_eval_test(mali_valhall_${m} ${XSPE_CORE} ${XSPE_MALI_${M}} ${mali_t}/valhall.lisp)
endforeach()
# kbase: the numbers and sizes against [MALISX2]'s asserts, the steps on the reference kernels
foreach(m g615 g57)
    string(TOUPPER ${m} M)
    xspe_eval_test(mali_kmd_${m} ${XSPE_CORE} ${XSPE_MALI_${M}} ${mali_t}/kmd.lisp)
endforeach()
# the steps lowered with the mali resolute and run on this host, which has no /dev/mali0: the refusal
set(mali_rt ${PROJECT_SOURCE_DIR}/tools/ctil/resolute/mali)
xspe_lower_run(lower_mali_kmd mali_kmd NO_ECL ${XSPE_CORE} ${XSPE_MALI_G615} ${mali_t}/lowerkmd.lisp
    ${mali_rt}/mali.h ${mali_rt}/mali.c)
# the Bifrost decoder and encoder (v7): Mesa's disassembler's text for 3912 words, the encoder, the clause
xspe_eval_test(mali_bifrost_g52 ${XSPE_CORE} ${XSPE_MALI_G52} ${mali_t}/bifrost-mesa.lisp ${mali_t}/bifrost.lisp)
# a model's other shader ISA is refused, naming why: Valhall's on the G52, Bifrost's on the G57
foreach(m g52 g57)
    string(TOUPPER ${m} M)
    xspe_eval_test(mali_refuse_isa_${m} EXPECT_NONZERO ${XSPE_CORE} ${XSPE_MALI_${M}} ${mali_t}/refuse-isa.lisp)
endforeach()
if(XSPE_REGEN AND XSPE_MESA_DIR)
    # kmd.lisp's panthor, panfrost and drm.h structs, numbers and constants against Mesa's headers, on this host's OS
    add_test(NAME mali_kmd_layout
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches} -DCTIL_OPTS=@${xspe_ctil_optdir}/mali_kmd_layout.rsp ${XSPE_CC_ARG} -DDRMINC=${XSPE_MESA_DIR}/include/drm-uapi
            "-DINPUT=${XSPE_CORE};${XSPE_MALI_G615};${mali_t}/kmdlayout.lisp"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/mali_kmd_layout -P ${mali_t}/kmdlayout.cmake)
    # gen/ against a fresh run of its generator: mali_<part>_regen (tools/isagen/sources.cmake)
    # Mesa's Valhall disassembler's cases: each line's bytes as a little-endian word and its first token
    set(mali_cases_in ${XSPE_MESA_DIR}/src/panfrost/compiler/bifrost/valhall/test/assembler-cases.txt)
    set(mali_cases ${CMAKE_CURRENT_BINARY_DIR}/mali_mesa_cases.lisp)
    file(STRINGS ${mali_cases_in} mali_lines)
    set(mali_text "(in-package :isa.mali)\n;; from ${mali_cases_in}\n(defparameter *mesa-cases* '(\n")
    set(b "([0-9a-f][0-9a-f])")
    foreach(l ${mali_lines})
        if(l MATCHES "^${b} ${b} ${b} ${b} ${b} ${b} ${b} ${b} +([^ ]+)")
            string(APPEND mali_text "(#x${CMAKE_MATCH_8}${CMAKE_MATCH_7}${CMAKE_MATCH_6}${CMAKE_MATCH_5}"
                "${CMAKE_MATCH_4}${CMAKE_MATCH_3}${CMAKE_MATCH_2}${CMAKE_MATCH_1} \"${CMAKE_MATCH_9}\")\n")
        endif()
    endforeach()
    string(APPEND mali_text "))\n")
    file(WRITE ${mali_cases} "${mali_text}")
    foreach(m g57 g615)
        string(TOUPPER ${m} M)
        xspe_eval_test(mali_mesa_${m} ${XSPE_CORE} ${XSPE_MALI_${M}} ${mali_cases} ${mali_t}/mesa.lisp)
    endforeach()
endif()
