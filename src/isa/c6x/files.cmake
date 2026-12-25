# SPDX-License-Identifier: GPL-3.0-or-later
# The TI TMS320C6000 (C6x) VLIW DSP family (src/isa/c6x/README.md, package ISA.C6X):
# one description, instantiated for each CPU model of XSPE_C6X_MODELS
# (model/<name>.lisp), all of them by default. Encodings from GNU binutils
# (gen/opcodes.lisp, tools/isagen/c6x.lisp); guest execution, exceptions and assembler.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(c6x ${CMAKE_CURRENT_LIST_DIR} c62x c64x c64xp c67x c674x)

function(xspe_c6x_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files c6x ${d} "${models}")
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model.lisp
        ${model_files}
        ${d}/state.lisp
        ${d}/defc6x.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/move.lisp
        ${d}/simd.lisp
        ${d}/fpu.lisp
        ${d}/flow.lisp
        ${d}/exc.lisp
        ${d}/exec.lisp
        ${d}/asm.lisp
        ${d}/enc.lisp
        PARENT_SCOPE)
endfunction()

xspe_c6x_files(xspe_c6x_l "${XSPE_C6X_MODELS}")
list(APPEND XSPE_LISP ${xspe_c6x_l})
list(REMOVE_DUPLICATES XSPE_LISP)
