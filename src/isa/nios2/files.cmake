# SPDX-License-Identifier: GPL-3.0-or-later
# Altera/Intel Nios II (R1 classic and R2/CDX, src/isa/nios2/README.md, package ISA.NIOS2):
# one description instantiated per model of XSPE_NIOS2_MODELS (r1 and r2 by default).
# Encodings generated from GNU binutils 2.43.1 (tools/isagen/nios2.lisp).
xspe_isa_models(nios2 ${CMAKE_CURRENT_LIST_DIR} r1 r2)

function(xspe_nios2_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files nios2 ${d} "${models}")
    set(l ${d}/package.lisp ${d}/model.lisp ${model_files})
    list(APPEND l ${d}/state.lisp ${d}/mmu.lisp ${d}/exc.lisp ${d}/defnios2.lisp ${d}/gen/opcodes.lisp
        ${d}/alu.lisp ${d}/mem.lisp ${d}/branch.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()

xspe_nios2_files(xspe_nios2_l "${XSPE_NIOS2_MODELS}")
list(APPEND XSPE_LISP ${xspe_nios2_l})
