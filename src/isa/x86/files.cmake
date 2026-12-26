# SPDX-License-Identifier: GPL-3.0-or-later
# Unified x86 architecture (x86-64 and IA-32, src/isa/x86).
#
# ---- IA-32 mode (ia32/, package ISA.I386) ----
# XSPE_I386_MODELS: the IA-32 build model (cmake/models.cmake; ia32/model/<name>.lisp:
# i486, i586, i686, pentium2, qemu64), one only.
# XSPE_I386_FEATURES: optional features the model allows, written to <build>/gen/i386feat.lisp.
xspe_isa_old_model(i386 XSPE_I386_MODEL)
xspe_isa_models(i386 ${CMAKE_CURRENT_LIST_DIR}/ia32 i686)
list(LENGTH XSPE_I386_MODELS xspe_i386_n)
if(NOT xspe_i386_n EQUAL 1)
    message(FATAL_ERROR "XSPE_I386_MODELS=${XSPE_I386_MODELS}: one model only (the IA-32 description is defined "
        "under one ISA, i386; two models of the family in one build are not described)")
endif()
list(GET XSPE_I386_MODELS 0 xspe_i386_model)
set(XSPE_I386_FEATURES "" CACHE STRING "IA-32 optional features of the model (a list: mmx, sep, fxsr, sse)")
set(xspe_i386_feat ":${XSPE_I386_FEATURES}")
string(REPLACE ";" " :" xspe_i386_feat "${xspe_i386_feat}")
if(xspe_i386_feat STREQUAL ":")
    set(xspe_i386_feat "")
endif()
set(xspe_i386_feat_lisp ";;;; i386feat.lisp - the IA-32 model's optional features (XSPE_I386_FEATURES). GENERATED at configure time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.i386)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setq *i386-extra-features* '(${xspe_i386_feat})))
")
set(XSPE_I386_FEAT_LISP ${XSPE_GEN_DIR}/i386feat.lisp)
set(xspe_i386_old "")
if(EXISTS ${XSPE_I386_FEAT_LISP})
    file(READ ${XSPE_I386_FEAT_LISP} xspe_i386_old)
endif()
if(NOT "${xspe_i386_old}" STREQUAL "${xspe_i386_feat_lisp}")
    file(WRITE ${XSPE_I386_FEAT_LISP} "${xspe_i386_feat_lisp}")
endif()
# default compiler -march for the IA-32 model (used by cmake/i386host.cmake unless XSPE_I386_HOST_MARCH is set)
set(xspe_i386_march_i486 i486)
set(xspe_i386_march_i586 pentium)
set(xspe_i386_march_i686 pentiumpro)
set(xspe_i386_march_qemu64 k8-sse3)
set(xspe_i386_march_pentium2 pentium2)
if("mmx" IN_LIST XSPE_I386_FEATURES)
    set(xspe_i386_march_i586 pentium-mmx)
    set(xspe_i386_march_i686 pentium2)
endif()
if("sse" IN_LIST XSPE_I386_FEATURES)
    set(xspe_i386_march_i686 pentium3)
endif()
set(XSPE_I386_MARCH ${xspe_i386_march_${xspe_i386_model}})
# the host layer's family (src/isel/files.cmake): IA-32 shares x86-64's form reading (src/isel/host-x86.lisp)
set(XSPE_ISEL_FAMILY_i386 x86)

# Shared x86 machinery used by both IA-32 and x86-64 modes
set(xspe_x86_shared
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/flags.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fpmode.lisp
    ${CMAKE_CURRENT_LIST_DIR}/aes.lisp
    ${CMAKE_CURRENT_LIST_DIR}/x87.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defx86.lisp
    ${CMAKE_CURRENT_LIST_DIR}/x87stack.lisp
    ${CMAKE_CURRENT_LIST_DIR}/x87forms.lisp
    ${CMAKE_CURRENT_LIST_DIR}/encfit.lisp)

# IA-32 file list (XSPE_I386: used by XSPE_HOST=i386, IA-32 guests, and IA-32 / isel / rec tests)
set(XSPE_I386
    ${XSPE_CORE_ERRATA}
    ${xspe_x86_shared}
    ${CMAKE_CURRENT_LIST_DIR}/ia32/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/model.lisp
    ${XSPE_I386_FEAT_LISP}
    ${XSPE_I386_MODEL_FILES}
    ${CMAKE_CURRENT_LIST_DIR}/ia32/errata.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/state.lisp)
if(XSPE_I386_BUS)
    list(APPEND XSPE_I386 ${CMAKE_CURRENT_LIST_DIR}/ia32/bus.lisp)
endif()
if(XSPE_I386_SYSTEM)
    if(NOT XSPE_I386_BUS)
        message(FATAL_ERROR "XSPE_I386_SYSTEM=ON needs XSPE_I386_BUS=ON: the system level's linear addresses go "
            "through the machine's memory map (src/isa/x86/ia32/bus.lisp)")
    endif()
    list(APPEND XSPE_I386
        ${CMAKE_CURRENT_LIST_DIR}/ia32/sys.lisp
        ${CMAKE_CURRENT_LIST_DIR}/ia32/paging.lisp)
endif()
list(APPEND XSPE_I386
    ${CMAKE_CURRENT_LIST_DIR}/ia32/defi386.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/gen/gp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/gen/sse.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/gen/unread.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/x87.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/x87f.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/mmx.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/misc.lisp)
if(XSPE_I386_SYSTEM)
    list(APPEND XSPE_I386 ${CMAKE_CURRENT_LIST_DIR}/ia32/sysforms.lisp)
endif()
list(APPEND XSPE_I386
    ${CMAKE_CURRENT_LIST_DIR}/ia32/enc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ia32/tables.lisp)
if("x86" IN_LIST XSPE_GUESTS AND (XSPE_I386_BUS OR XSPE_I386_SYSTEM))
    list(APPEND XSPE_I386 ${CMAKE_CURRENT_LIST_DIR}/ia32/guest.lisp)
endif()
set(xspe_i386_cost_i486 i486)
set(xspe_i386_cost_i586 p5)
set(xspe_i386_cost_i686 p6)
# XSPE_I386_COST: the IA-32 host's cost model, a file of ia32/cost/ (i486, p5, p6, pentm, netburst, prescott,
# merom); empty: the build model's, above
set(XSPE_I386_COST "" CACHE STRING "IA-32 host cost model: ia32/cost/<name>.lisp, or empty for the build model's")
if(XSPE_I386_COST)
    if(NOT EXISTS ${CMAKE_CURRENT_LIST_DIR}/ia32/cost/${XSPE_I386_COST}.lisp)
        file(GLOB xspe_i386_costs RELATIVE ${CMAKE_CURRENT_LIST_DIR}/ia32/cost ${CMAKE_CURRENT_LIST_DIR}/ia32/cost/*.lisp)
        list(TRANSFORM xspe_i386_costs REPLACE "\\.lisp$" "")
        message(FATAL_ERROR "XSPE_I386_COST=${XSPE_I386_COST}: no such model (${xspe_i386_costs})")
    endif()
    set(xspe_i386_cost_${xspe_i386_model} ${XSPE_I386_COST})
endif()
if(XSPE_HOST STREQUAL "i386")
    list(APPEND XSPE_I386
        ${CMAKE_CURRENT_LIST_DIR}/ia32/cost/${xspe_i386_cost_${xspe_i386_model}}.lisp
        ${CMAKE_CURRENT_LIST_DIR}/ia32/cost.lisp)
endif()

# ---- x86-64 mode (package ISA.X86) ----
# XSPE_COST_CPU: the x86-64 cost model the build loads (cost/<model>.lisp,
# docs/cost.md) when x86 is the build's CPU host, or generic (core's
# generic-cpu, src/core/cost/generic.lisp, which core always loads: no file
# here); loaded for its tests only (another host), x86 takes its default model
file(GLOB xspe_cpu_models RELATIVE ${CMAKE_CURRENT_LIST_DIR}/cost ${CMAKE_CURRENT_LIST_DIR}/cost/*.lisp)
list(REMOVE_ITEM xspe_cpu_models xclass.lisp)
list(TRANSFORM xspe_cpu_models REPLACE "\\.lisp$" "")
list(APPEND xspe_cpu_models generic)
set(xspe_x86_cost znver4)
# without x86 as the CPU host: every feature (no code runs on it)
set(xspe_x86_hostcpu ${CMAKE_CURRENT_LIST_DIR}/hostall.lisp)
if(XSPE_HOST STREQUAL "x86")
    # auto: the model of the building CPU's core (cmake/hostcpu.cmake), generic when none matches
    set(XSPE_COST_CPU auto CACHE STRING "x86-64 cost model: src/isa/x86/cost/<model>.lisp, generic, or auto")
    set_property(CACHE XSPE_COST_CPU PROPERTY STRINGS auto ${xspe_cpu_models})
    set(xspe_x86_cost ${XSPE_COST_CPU})
    if(xspe_x86_cost STREQUAL "auto")
        set(xspe_x86_cost ${XSPE_HOST_COST_CPU})
    endif()
    if(NOT xspe_x86_cost IN_LIST xspe_cpu_models)
        message(FATAL_ERROR "XSPE_COST_CPU=${xspe_x86_cost}: no such model (${xspe_cpu_models})")
    endif()
    # the build CPU's features (cmake/hostcpu.cmake); tests pin their own
    if(NOT XSPE_HOST_CPU_LISP)
        message(FATAL_ERROR "src/isa/x86/files.cmake: no XSPE_HOST_CPU_LISP (cmake/hostcpu.cmake)")
    endif()
    set(xspe_x86_hostcpu ${XSPE_HOST_CPU_LISP})
endif()

# When an IA-32 guest is active (e.g. Xbox or Q35), load IA-32 mode first; skip x86-64 forms
# when neither x86-64 host nor IA-32e system mode is needed (e.g. Xbox on a non-x86-64 host).
set(xspe_x86_need_ia32 OFF)
if(XSPE_I386_BUS OR XSPE_I386_SYSTEM)
    set(xspe_x86_need_ia32 ON)
endif()
if(xspe_x86_need_ia32)
    list(APPEND XSPE_LISP ${XSPE_I386})
endif()
if(NOT xspe_x86_need_ia32 OR XSPE_HOST STREQUAL "x86" OR XSPE_X86_SYSTEM)
    # the build CPU's model (HOST) before the state: its vector registers are the model's (state.lisp)
    if(NOT xspe_x86_need_ia32)
        list(APPEND XSPE_LISP
            ${CMAKE_CURRENT_LIST_DIR}/package.lisp
            ${CMAKE_CURRENT_LIST_DIR}/hostcpu.lisp
            ${xspe_x86_hostcpu}
            ${CMAKE_CURRENT_LIST_DIR}/state.lisp)
        if(XSPE_X86_BUS)
            list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/bus.lisp)
        endif()
        list(APPEND XSPE_LISP
            ${CMAKE_CURRENT_LIST_DIR}/flags.lisp
            ${CMAKE_CURRENT_LIST_DIR}/fp.lisp
            ${CMAKE_CURRENT_LIST_DIR}/fpmode.lisp
            ${CMAKE_CURRENT_LIST_DIR}/aes.lisp
            ${CMAKE_CURRENT_LIST_DIR}/pcmpstr-ops.lisp
            ${CMAKE_CURRENT_LIST_DIR}/defx86.lisp)
    else()
        list(APPEND XSPE_LISP
            ${CMAKE_CURRENT_LIST_DIR}/hostcpu.lisp
            ${xspe_x86_hostcpu}
            ${CMAKE_CURRENT_LIST_DIR}/state.lisp)
        if(XSPE_X86_BUS)
            list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/bus.lisp)
        endif()
        list(APPEND XSPE_LISP
            ${CMAKE_CURRENT_LIST_DIR}/pcmpstr-ops.lisp)
    endif()
    list(APPEND XSPE_LISP
        ${CMAKE_CURRENT_LIST_DIR}/gen/gp.lisp
        ${CMAKE_CURRENT_LIST_DIR}/gen/sse.lisp
        ${CMAKE_CURRENT_LIST_DIR}/gen/avx.lisp
        ${CMAKE_CURRENT_LIST_DIR}/gen/avx512.lisp
        ${CMAKE_CURRENT_LIST_DIR}/avx512mask.lisp
        ${CMAKE_CURRENT_LIST_DIR}/avx512zmm.lisp
        ${CMAKE_CURRENT_LIST_DIR}/gfni.lisp
        ${CMAKE_CURRENT_LIST_DIR}/sse4a.lisp
        ${CMAKE_CURRENT_LIST_DIR}/pcmpstr.lisp
        ${CMAKE_CURRENT_LIST_DIR}/gen/unread.lisp)
    if(NOT xspe_x86_need_ia32)
        list(APPEND XSPE_LISP
            ${CMAKE_CURRENT_LIST_DIR}/x87.lisp
            ${CMAKE_CURRENT_LIST_DIR}/x87stack.lisp
            ${CMAKE_CURRENT_LIST_DIR}/x87forms.lisp)
    endif()
    list(APPEND XSPE_LISP
        ${CMAKE_CURRENT_LIST_DIR}/x87x64.lisp
        ${CMAKE_CURRENT_LIST_DIR}/misc.lisp
        ${CMAKE_CURRENT_LIST_DIR}/atomic.lisp)
    # the system level's forms of 64-bit mode (the x86-sys switch, the Q35 PC), after the generated ones
    if(XSPE_X86_SYSTEM)
        if(NOT XSPE_X86_BUS OR NOT XSPE_I386_SYSTEM)
            message(FATAL_ERROR "XSPE_X86_SYSTEM=ON needs XSPE_X86_BUS=ON and XSPE_I386_SYSTEM=ON: 64-bit mode runs on "
                "the IA-32 system level (src/isa/x86/ia32/long.lisp) through the machine's memory map (src/isa/x86/bus.lisp)")
        endif()
        list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/sysforms.lisp)
    endif()
    if(NOT xspe_x86_need_ia32)
        list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/encfit.lisp)
    endif()
    list(APPEND XSPE_LISP
        ${CMAKE_CURRENT_LIST_DIR}/enc.lisp
        ${CMAKE_CURRENT_LIST_DIR}/tables.lisp
        ${CMAKE_CURRENT_LIST_DIR}/cost/xclass.lisp
        ${CMAKE_CURRENT_LIST_DIR}/costk.lisp)
    if(NOT xspe_x86_cost STREQUAL "generic")
        list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/cost/${xspe_x86_cost}.lisp)
    endif()
    list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/cost.lisp)
    # the disassembler of the kit's --explore (dis.lisp): its tables only in a build with the explore switch
    if(XSPE_WITH_EXPLORE)
        list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/dis.lisp)
    endif()
    # the 64-bit guest role (a machine whose guests include x86-64: PS4, PS5, Q35): decoding guest code,
    # the executor, the step (guest.lisp); skipped for pure 32-bit IA-32 guests (e.g. Xbox)
    if("x86" IN_LIST XSPE_GUESTS AND (NOT xspe_x86_need_ia32 OR XSPE_X86_SYSTEM))
        list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/guest.lisp)
    endif()
    # IA-32e mode on the one system level of the IA-32 and x86-64 modes (ia32/long.lisp): after both, as it
    # reads both states
    if(XSPE_X86_SYSTEM)
        list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/ia32/long.lisp)
    endif()
endif()
