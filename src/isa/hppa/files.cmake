# SPDX-License-Identifier: GPL-3.0-or-later
# The PA-RISC (HPPA) family (src/isa/hppa/README.md, package ISA.HPPA):
# one description, instantiated for each CPU model of XSPE_HPPA_MODELS
# (hppa32 for PA-RISC 1.1, hppa64 for PA-RISC 2.0). Encodings generated
# from QEMU's target/hppa/insns.decode (gen/, tools/isagen/hppa.lisp).
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
xspe_isa_models(hppa ${CMAKE_CURRENT_LIST_DIR} hppa32 hppa64)

function(xspe_hppa_files var models)
    set(d ${CMAKE_CURRENT_FUNCTION_LIST_DIR})
    xspe_isa_model_files(model_files hppa ${d} "${models}")
    set(l ${XSPE_CORE_ISAFRAME} ${d}/package.lisp ${d}/model.lisp ${model_files})
    list(APPEND l ${d}/state.lisp ${d}/defhppa.lisp ${d}/gen/opcodes.lisp
        ${d}/alu.lisp ${d}/shift.lisp ${d}/mem.lisp ${d}/flow.lisp
        ${d}/fpu.lisp ${d}/sys.lisp ${d}/exec.lisp ${d}/asm.lisp ${d}/enc.lisp)
    set(${var} ${l} PARENT_SCOPE)
endfunction()

xspe_hppa_files(xspe_hppa_l "${XSPE_HPPA_MODELS}")
list(APPEND XSPE_LISP ${xspe_hppa_l})
list(REMOVE_DUPLICATES XSPE_LISP)
