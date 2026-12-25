# SPDX-License-Identifier: GPL-3.0-or-later
# CDC's 60-bit central processor (src/isa/cdc60/README.md): the 6600, the
# 7600 and the Cyber 170s, one description instantiated for each model of
# XSPE_CDC60_MODELS (model/<name>.lisp), each its own ISA on one state. A
# machine narrows the list and sets XSPE_CDC60_IO OFF to define extended
# memory (io.lisp) itself.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(cdc60 ${CMAKE_CURRENT_LIST_DIR} cdc6600 cdc7600 cyber173 cyber175 cyber865)
set(XSPE_PAIR_NAME_cdc60 c60)
set(XSPE_ISEL_FAMILY_cdc60 cdc)
option(XSPE_CDC60_IO "src/isa/cdc60/io.lisp: no extended memory (a machine sets it OFF and defines it)" ON)
function(xspe_cdc60_files var models io)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files cdc60 ${d} "${models}")
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/ops.lisp ${d}/float.lisp)
    if(io)
        list(APPEND l ${d}/io.lisp)
    endif()
    list(APPEND l ${d}/mmu.lisp ${d}/sys.lisp ${d}/sem.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_cdc60_files(xspe_cdc60_l "${XSPE_CDC60_MODELS}" "${XSPE_CDC60_IO}")
list(APPEND XSPE_LISP ${xspe_cdc60_l})
list(REMOVE_DUPLICATES XSPE_LISP)
