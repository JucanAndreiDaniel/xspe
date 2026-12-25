# SPDX-License-Identifier: GPL-3.0-or-later
# The MOS 6502 family (src/isa/m6502/README.md, docs/isa.md): one
# description, instantiated for each CPU model of XSPE_M6502_MODELS
# (model/<name>.lisp), each its own ISA on one state. A machine narrows the
# list (the C64: mos6510) and sets XSPE_M6502_BUS for its memory map
# (bus.lisp). The guest role (exec, asm) and the host role (enc, cost).
# the build's models of the family (cmake/models.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(m6502 ${CMAKE_CURRENT_LIST_DIR} mos6502)
# its isel files are src/isel/m65.lisp (the host layer) and m65<host>.lisp,
# <guest>m65.lisp (pairs): the name "m6502" would be cut by the 8-char rule
set(XSPE_PAIR_NAME_m6502 m65)
set(XSPE_ISEL_FAMILY_m6502 acc)
# xspe_m6502_files(<var> <models> <bus>): the files of a description of
# MODELS (a list of model names) in load order, with a machine's bus
# (bus.lisp) when BUS is true. A test of some models calls it for them.
function(xspe_m6502_files var models bus)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files m6502 ${d} "${models}")
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files})
    list(APPEND l ${d}/state.lisp)
    if(bus)
        list(APPEND l ${d}/bus.lisp)
    endif()
    list(APPEND l ${d}/cycle.lisp ${d}/defop.lisp ${d}/alu.lisp ${d}/insns.lisp ${d}/undoc.lisp ${d}/cmos.lisp
        ${d}/huc6280.lisp ${d}/c816.lisp ${d}/exec.lisp ${d}/sys.lisp ${d}/asm.lisp ${d}/enc.lisp ${d}/cost.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()
xspe_m6502_files(xspe_m6502_l "${XSPE_M6502_MODELS}" "${XSPE_M6502_BUS}")
list(APPEND XSPE_LISP ${xspe_m6502_l})
list(REMOVE_DUPLICATES XSPE_LISP)
