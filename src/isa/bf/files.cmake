# SPDX-License-Identifier: GPL-3.0-or-later
# brainfuck (src/isa/bf/README.md, package ISA.BF): one description, instantiated for each model
# of XSPE_BF_MODELS (model/<name>.lisp: the cell width, the tape length, the end of the input).
# the maintainer chose (d): every model, mul93 first
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(bf ${CMAKE_CURRENT_LIST_DIR} mul93 bf8z bf8m bf32 bfi93)
# xspe_bf_files(<var> <models>): the files of a description of MODELS in load order
function(xspe_bf_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files bf ${d} "${models}")
    set(${var} ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/sem.lisp
        ${d}/exec.lisp PARENT_SCOPE)
endfunction()
xspe_bf_files(xspe_bf_l "${XSPE_BF_MODELS}")
list(APPEND XSPE_LISP ${xspe_bf_l})
list(REMOVE_DUPLICATES XSPE_LISP)
