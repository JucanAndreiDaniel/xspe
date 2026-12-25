# SPDX-License-Identifier: GPL-3.0-or-later
# The C-SKY family (src/isa/csky/README.md, package ISA.CSKY): one
# description, instantiated for each CPU model of XSPE_CSKY_MODELS
# (model/<name>.lisp), all of them by default. Encodings from GNU binutils
# (gen/opcodes.lisp, tools/isagen/csky.lisp); guest execution, exceptions and assembler.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(csky ${CMAKE_CURRENT_LIST_DIR} ck610 ck801 ck802 ck803 ck807 ck810 ck860)

function(xspe_csky_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files csky ${d} "${models}")
    set(${var}
        ${XSPE_CORE_ISAFRAME}
        ${d}/package.lisp
        ${d}/model.lisp
        ${model_files}
        ${d}/state.lisp
        ${d}/defcsky.lisp
        ${d}/gen/opcodes.lisp
        ${d}/alu.lisp
        ${d}/move.lisp
        ${d}/flow.lisp
        ${d}/sys.lisp
        ${d}/fpu.lisp
        ${d}/exc.lisp
        ${d}/exec.lisp
        ${d}/asm.lisp
        ${d}/enc.lisp
        PARENT_SCOPE)
endfunction()

xspe_csky_files(xspe_csky_l "${XSPE_CSKY_MODELS}")
list(APPEND XSPE_LISP ${xspe_csky_l})
list(REMOVE_DUPLICATES XSPE_LISP)
