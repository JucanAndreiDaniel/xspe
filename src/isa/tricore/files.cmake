# SPDX-License-Identifier: GPL-3.0-or-later
# Infineon TriCore (TC1.3 through TC1.6.2, src/isa/tricore/README.md, package ISA.TRICORE):
# one description instantiated per model of XSPE_TRICORE_MODELS (all five by default).
# Encodings and CSFR definitions generated from QEMU target/tricore (tools/isagen/tricore.lisp).
xspe_isa_models(tricore ${CMAKE_CURRENT_LIST_DIR} tc13 tc131 tc16 tc161 tc162)

function(xspe_tricore_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files tricore ${d} "${models}")
    set(l ${d}/package.lisp ${d}/model.lisp ${model_files})
    list(APPEND l ${d}/state.lisp ${d}/deftc.lisp ${d}/gen/opcodes.lisp ${d}/gen/csfr.lisp
        ${d}/mmu.lisp ${d}/sys.lisp ${d}/alu.lisp ${d}/mem.lisp ${d}/branch.lisp
        ${d}/exc.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()

xspe_tricore_files(xspe_tricore_l "${XSPE_TRICORE_MODELS}")
list(APPEND XSPE_LISP ${xspe_tricore_l})
