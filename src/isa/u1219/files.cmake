# SPDX-License-Identifier: GPL-3.0-or-later
# The UNIVAC 1219 (src/isa/u1219/README.md, package ISA.U1219): one model, u1219 (model/u1219.lisp), its own
# ISA on the state U1219. The guest role (exec, the teletype of io), the host role (enc, cost) and the
# assembler of the tests (asm).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(u1219 ${CMAKE_CURRENT_LIST_DIR} u1219)
# xspe_u1219_files(<var> <models>): the files of a description of MODELS in load order
function(xspe_u1219_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files u1219 ${d} "${models}")
    set(${var} ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/ops.lisp
        ${d}/sys.lisp ${d}/io.lisp ${d}/sem.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp ${d}/cost.lisp PARENT_SCOPE)
endfunction()
xspe_u1219_files(xspe_u1219_l "${XSPE_U1219_MODELS}")
list(APPEND XSPE_LISP ${xspe_u1219_l})
list(REMOVE_DUPLICATES XSPE_LISP)
