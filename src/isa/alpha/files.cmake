# SPDX-License-Identifier: GPL-3.0-or-later
# The DEC Alpha AXP family (src/isa/alpha/README.md, package ISA.ALPHA):
# one description, instantiated for each CPU model of XSPE_ALPHA_MODELS
# (model/<name>.lisp), all of them by default. Encodings from binutils
# (gen/, tools/isagen/alpha.lisp); the guest role (exec, pal, asm); the host role
# (enc, cost).
# the build's models of the family (cmake/models.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(alpha ${CMAKE_CURRENT_LIST_DIR} ev4 ev45 ev5 ev56 pca56 ev6 ev67 ev68)
# xspe_alpha_files(<var> <models>): the files of a description of MODELS (a
# list of model names) in load order
function(xspe_alpha_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files alpha ${d} "${models}")
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files})
    list(APPEND l ${d}/state.lisp ${d}/mmu.lisp ${d}/sys.lisp ${d}/defalpha.lisp ${d}/gen/opcodes.lisp ${d}/lat.lisp ${d}/int.lisp
        ${d}/byte.lisp ${d}/ieee.lisp ${d}/fpmode.lisp ${d}/vax.lisp ${d}/pal.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp
        ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_alpha_files(xspe_alpha_l "${XSPE_ALPHA_MODELS}")
list(APPEND XSPE_LISP ${xspe_alpha_l})
list(REMOVE_DUPLICATES XSPE_LISP)
