# SPDX-License-Identifier: GPL-3.0-or-later
# CDC's 48-bit line (src/isa/cdc48/README.md): the 1604 now, the 3600 and the 24-bit
# 3200/3300 to come, one description instantiated for each model of XSPE_CDC48_MODELS
# (model/<name>.lisp). A machine sets XSPE_CDC48_IO OFF to define the equipment (io.lisp).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(cdc48 ${CMAKE_CURRENT_LIST_DIR} cdc1604)
set(XSPE_PAIR_NAME_cdc48 c48)
set(XSPE_ISEL_FAMILY_cdc48 cdc acc)
option(XSPE_CDC48_IO "src/isa/cdc48/io.lisp: no equipment (a machine sets it OFF and defines it)" ON)
function(xspe_cdc48_files var models io)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files cdc48 ${d} "${models}")
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/ops.lisp)
    if(io)
        list(APPEND l ${d}/io.lisp)
    endif()
    list(APPEND l ${d}/mmu.lisp ${d}/sys.lisp ${d}/sem.lisp ${d}/sem24.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_cdc48_files(xspe_cdc48_l "${XSPE_CDC48_MODELS}" "${XSPE_CDC48_IO}")
list(APPEND XSPE_LISP ${xspe_cdc48_l})
list(REMOVE_DUPLICATES XSPE_LISP)
