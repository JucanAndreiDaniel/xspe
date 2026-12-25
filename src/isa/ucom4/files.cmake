#
# This file is part of the XSPE project.
# SPDX-License-Identifier: GPL-3.0-or-later
#

include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
function(xspe_ucom4_files var model)
  set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
  set(${var}
    ${XSPE_CORE_ISAFRAME}
    ${d}/package.lisp
    ${d}/model/${model}.lisp
    ${d}/state.lisp
    ${d}/defuc.lisp
    ${d}/alu.lisp
    ${d}/mem.lisp
    ${d}/flow.lisp
    ${d}/io.lisp
    ${d}/exec.lisp
    ${d}/asm.lisp
    ${d}/enc.lisp
    ${d}/cost.lisp
    PARENT_SCOPE
  )
endfunction()

set(XSPE_UCOM4_MODEL "ucom43" CACHE STRING "uCOM model to load")
xspe_ucom4_files(xspe_ucom4_model_files ${XSPE_UCOM4_MODEL})
list(APPEND XSPE_LISP ${xspe_ucom4_model_files})
list(REMOVE_DUPLICATES XSPE_LISP)
