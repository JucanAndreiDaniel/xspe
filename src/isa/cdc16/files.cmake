# SPDX-License-Identifier: GPL-3.0-or-later
# CDC's 16-bit line (src/isa/cdc16/README.md): the 1700 and the Cyber 18 (its enhanced set), from
# one description instantiated for each model of XSPE_CDC16_MODELS
# (model/<name>.lisp). A machine sets XSPE_CDC16_IO OFF to define the equipment (io.lisp).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(cdc16 ${CMAKE_CURRENT_LIST_DIR} cdc1700 cy18)
set(XSPE_PAIR_NAME_cdc16 c16)
set(XSPE_ISEL_FAMILY_cdc16 cdc acc)
option(XSPE_CDC16_IO "src/isa/cdc16/io.lisp: no equipment (a machine sets it OFF and defines it)" ON)
function(xspe_cdc16_files var models io)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files cdc16 ${d} "${models}")
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/ops.lisp)
    if(io)
        list(APPEND l ${d}/io.lisp)
    endif()
    list(APPEND l ${d}/mmu.lisp ${d}/sys.lisp ${d}/sem.lisp ${d}/sem18.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_cdc16_files(xspe_cdc16_l "${XSPE_CDC16_MODELS}" "${XSPE_CDC16_IO}")
list(APPEND XSPE_LISP ${xspe_cdc16_l})
list(REMOVE_DUPLICATES XSPE_LISP)
