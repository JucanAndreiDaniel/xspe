# SPDX-License-Identifier: GPL-3.0-or-later
# CDC's 12-bit line (src/isa/cdc12/README.md): the 160, the 160-A and the
# peripheral processors of the 6000 series and the Cyber 170, one
# description instantiated for each model of XSPE_CDC12_MODELS
# (model/<name>.lisp), each its own ISA on one state. A machine narrows the
# list (the 6600: pp6000) and sets XSPE_CDC12_IO OFF to define the devices
# (io.lisp) itself. The guest role (exec, asm) and the host role (enc, cost).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(cdc12 ${CMAKE_CURRENT_LIST_DIR} cdc160 cdc160a pp6000 pp170)
# its isel files are src/isel/c12.lisp (the host layer) and c12<host>.lisp
set(XSPE_PAIR_NAME_cdc12 c12)
set(XSPE_ISEL_FAMILY_cdc12 cdc acc)
option(XSPE_CDC12_IO "src/isa/cdc12/io.lisp: no devices on the channels (a machine sets it OFF and defines them)" ON)
# xspe_cdc12_files(<var> <models> <io>): the files of a description of MODELS
# in load order, with io.lisp when IO is true
function(xspe_cdc12_files var models io)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files cdc12 ${d} "${models}")
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files} ${d}/state.lisp ${d}/ops.lisp)
    if(io)
        list(APPEND l ${d}/io.lisp)
    endif()
    list(APPEND l ${d}/sys.lisp ${d}/sem.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_cdc12_files(xspe_cdc12_l "${XSPE_CDC12_MODELS}" "${XSPE_CDC12_IO}")
list(APPEND XSPE_LISP ${xspe_cdc12_l})
list(REMOVE_DUPLICATES XSPE_LISP)
