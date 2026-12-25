# SPDX-License-Identifier: GPL-3.0-or-later
# HP Saturn (src/isa/saturn/README.md, package ISA.SATURN): one description, instantiated for each
# model of XSPE_SATURN_MODELS (model/<name>.lisp: the instruction levels of [SASM]). The default is
# every model, lr2 (the HP 48) first.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(saturn ${CMAKE_CURRENT_LIST_DIR} lr2 lk7 lf2)
# its isel files are src/isel/hps.lisp (the host layer) and hps<host>.lisp
set(XSPE_PAIR_NAME_saturn hps)
set(XSPE_ISEL_FAMILY_saturn acc)
# xspe_saturn_files(<var> <models>): the files of a description of MODELS in load order
function(xspe_saturn_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files saturn ${d} "${models}")
    set(${var} ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/field.lisp
        ${d}/sem.lisp ${d}/gen/opcodes.lisp ${d}/exec.lisp ${d}/enc.lisp ${d}/cost.lisp PARENT_SCOPE)
endfunction()
xspe_saturn_files(xspe_saturn_l "${XSPE_SATURN_MODELS}")
list(APPEND XSPE_LISP ${xspe_saturn_l})
list(REMOVE_DUPLICATES XSPE_LISP)
