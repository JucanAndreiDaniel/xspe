# SPDX-License-Identifier: GPL-3.0-or-later
# The UNIVAC 1100 series (src/isa/u1100/README.md, package ISA.U1100): the 1107 and the 1108, each a model
# (model/<name>.lisp) and its own ISA on one state. The guest role (exec) and the host role (enc).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(u1100 ${CMAKE_CURRENT_LIST_DIR} u1108 u1107)
# xspe_u1100_files(<var> <models>): the files of a description of MODELS in load order
function(xspe_u1100_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files u1100 ${d} "${models}")
    set(${var} ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/mmu.lisp
        ${d}/ops.lisp ${d}/sys.lisp ${d}/sem.lisp ${d}/exec.lisp ${d}/enc.lisp PARENT_SCOPE)
endfunction()
xspe_u1100_files(xspe_u1100_l "${XSPE_U1100_MODELS}")
list(APPEND XSPE_LISP ${xspe_u1100_l})
list(REMOVE_DUPLICATES XSPE_LISP)
