# SPDX-License-Identifier: GPL-3.0-or-later
# The National Semiconductor NS32000 family (src/isa/ns32k/README.md, package ISA.NS32K): one
# description instantiated for each CPU model of XSPE_NS32K_MODELS
# (model/<name>.lisp), both by default (ns32032, ns32532).
# Encodings from GNU binutils (gen/, tools/isagen/ns32k.lisp); the guest role (exec, exc, asm) and encoders.
xspe_isa_models(ns32k ${CMAKE_CURRENT_LIST_DIR} ns32032 ns32532)
function(xspe_ns32k_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files ns32k ${d} "${models}")
    set(l ${d}/package.lisp ${d}/model.lisp ${model_files})
    list(APPEND l ${d}/state.lisp ${d}/mmu.lisp ${d}/defns32k.lisp ${d}/gen/opcodes.lisp
        ${d}/addr.lisp ${d}/alu.lisp ${d}/move.lisp ${d}/flow.lisp ${d}/fpu.lisp
        ${d}/exc.lisp ${d}/sys.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_ns32k_files(xspe_ns32k_l "${XSPE_NS32K_MODELS}")
list(APPEND XSPE_LISP ${xspe_ns32k_l})
