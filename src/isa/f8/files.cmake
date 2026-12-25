# SPDX-License-Identifier: GPL-3.0-or-later
# The Fairchild F8 (src/isa/f8/README.md, package ISA.F8): one description, instantiated for each chip
# set of XSPE_F8_MODELS (model/<name>.lisp), both by default.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(f8 ${CMAKE_CURRENT_LIST_DIR} f3851 f3853)
set(XSPE_ISEL_FAMILY_f8 acc)
# xspe_f8_files(<var> <models>): the files of a description of MODELS in load order
function(xspe_f8_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files f8 ${d} "${models}")
    set(${var} ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/ops.lisp
        ${d}/sem.lisp ${d}/exec.lisp ${d}/asm.lisp PARENT_SCOPE)
endfunction()
xspe_f8_files(xspe_f8_l "${XSPE_F8_MODELS}")
list(APPEND XSPE_LISP ${xspe_f8_l})
list(REMOVE_DUPLICATES XSPE_LISP)
