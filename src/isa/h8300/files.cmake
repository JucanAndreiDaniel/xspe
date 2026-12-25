# SPDX-License-Identifier: GPL-3.0-or-later
# The Hitachi/Renesas H8/300 family (src/isa/h8300/README.md, package ISA.H8300): one
# description instantiated for each CPU model of XSPE_H8300_MODELS
# (model/<name>.lisp), all four by default (h8300, h8300h, h8s, h8sx).
# Encodings from GNU binutils (gen/, tools/isagen/h8300.lisp); the guest role (exec, exc, asm) and encoders.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(h8300 ${CMAKE_CURRENT_LIST_DIR} h8300 h8300h h8s h8sx)
function(xspe_h8300_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files h8300 ${d} "${models}")
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files})
    list(APPEND l ${d}/state.lisp ${d}/defh8.lisp ${d}/gen/opcodes.lisp
        ${d}/alu.lisp ${d}/move.lisp ${d}/bits.lisp ${d}/flow.lisp
        ${d}/exc.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_h8300_files(xspe_h8300_l "${XSPE_H8300_MODELS}")
list(APPEND XSPE_LISP ${xspe_h8300_l})
list(REMOVE_DUPLICATES XSPE_LISP)
