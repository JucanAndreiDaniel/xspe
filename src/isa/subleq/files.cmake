# SPDX-License-Identifier: GPL-3.0-or-later
# SUBLEQ, the one-instruction computer (src/isa/subleq/README.md, package
# ISA.SUBLEQ): one description, instantiated for each model of
# XSPE_SUBLEQ_MODELS (model/<name>.lisp: the word width, the I/O
# convention, the branch rule, the memory's size), all of them by default.
# the name of the ISA in isel's file names (src/isel/sq.lisp)
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
set(XSPE_PAIR_NAME_subleq sq)
# the build's models of the family (cmake/models.cmake)
xspe_isa_models(subleq ${CMAKE_CURRENT_LIST_DIR} sq32 sq8 sq16 sq64 eso32 sn32)
# xspe_subleq_files(<var> <models>): the files of a description of MODELS
# (a list of model names) in load order
function(xspe_subleq_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files subleq ${d} "${models}")
    set(${var} ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/sem.lisp
        ${d}/exec.lisp ${d}/idiom.lisp ${d}/asm.lisp PARENT_SCOPE)
endfunction()
xspe_subleq_files(xspe_subleq_l "${XSPE_SUBLEQ_MODELS}")
list(APPEND XSPE_LISP ${xspe_subleq_l})
list(REMOVE_DUPLICATES XSPE_LISP)
