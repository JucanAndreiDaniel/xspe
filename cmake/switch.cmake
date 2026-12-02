# SPDX-License-Identifier: GPL-3.0-or-later
# switch.cmake: the build's switches, functionality decided at build time
# (docs/design.md, "Build switches"). Included by src/files.cmake right after
# the machine's machine.cmake.
#
# A switch is declared once, here, with xspe_switch:
#
#   xspe_switch(<name> VAR <cmake variable> DOC <text>
#               [DEFAULT ON|OFF] [HLE ON|OFF] [LLE ON|OFF])
#
# and its value is, first match wins:
#
#   1. the user's: -D<variable>=ON|OFF (the cache);
#   2. the machine's: set(<variable> ON|OFF) in its machine.cmake;
#   3. the mode's preset: HLE or LLE, by XSPE_MODE;
#   4. DEFAULT (OFF when not given).
#
# The mode, XSPE_MODE, is hle or lle: in hle the machine's firmware and system
# software are high-level emulated (XSPE_MACHINE_HLE_AREAS are in the build) and
# the transpiler may skip guarantees that cost speed or skew timing while
# keeping guest-visible results correct; in lle the machine is modelled in full
# and runs its own software ("raw", as system emulation). A machine lists the
# modes it supports in XSPE_MACHINE_MODES (the first is its default; hle when
# it lists none).
#
# The result, for CMake, is each switch's variable set to ON or OFF; for the
# Lisp, <build>/gen/build.lisp: the build as a model,
#
#   (defmodel build :family build :role :build :machine :ps1 :mode :hle :threads :sched
#     :features (:hle :interp :mips-bus))
#
# whose features are the switches that are on, read at transpile time with
# build-has, build-case and build-value (src/core/model.lisp). Nothing is
# decided at run time.

set(XSPE_SWITCHES)

if(NOT XSPE_MACHINE_MODES)
    set(XSPE_MACHINE_MODES hle)
endif()
list(GET XSPE_MACHINE_MODES 0 xspe_default_mode)
set(XSPE_MODE ${xspe_default_mode} CACHE STRING
    "hle (firmware high-level emulated, relaxations allowed) or lle (full modelling, raw)")
set_property(CACHE XSPE_MODE PROPERTY STRINGS hle lle)
if(NOT XSPE_MODE MATCHES "^(hle|lle)$")
    message(FATAL_ERROR "XSPE_MODE=${XSPE_MODE}: hle or lle")
endif()
if(NOT XSPE_MODE IN_LIST XSPE_MACHINE_MODES)
    message(FATAL_ERROR "XSPE_MODE=${XSPE_MODE}: the machine ${XSPE_MACHINE} supports ${XSPE_MACHINE_MODES} "
        "(XSPE_MACHINE_MODES in src/sys/${XSPE_MACHINE}/machine.cmake); -DXSPE_MODE=${xspe_default_mode}")
endif()

# a macro, so that the switch's variable is set in the including scope
macro(xspe_switch name)
    cmake_parse_arguments(xs "" "VAR;DOC;DEFAULT;HLE;LLE" "" ${ARGN})
    if(NOT xs_VAR OR NOT xs_DOC)
        message(FATAL_ERROR "xspe_switch(${name}): VAR and DOC are required")
    endif()
    if(DEFINED CACHE{${xs_VAR}})
        # 1. the user's
        set(xs_value $CACHE{${xs_VAR}})
        set(xs_from "-D${xs_VAR}")
    elseif(DEFINED ${xs_VAR})
        # 2. the machine's
        set(xs_value ${${xs_VAR}})
        set(xs_from "src/sys/${XSPE_MACHINE}/machine.cmake")
    elseif(XSPE_MODE STREQUAL "hle" AND DEFINED xs_HLE)
        set(xs_value ${xs_HLE})
        set(xs_from "the hle preset")
    elseif(XSPE_MODE STREQUAL "lle" AND DEFINED xs_LLE)
        set(xs_value ${xs_LLE})
        set(xs_from "the lle preset")
    elseif(DEFINED xs_DEFAULT)
        set(xs_value ${xs_DEFAULT})
        set(xs_from "the default")
    else()
        set(xs_value OFF)
        set(xs_from "the default")
    endif()
    if(xs_value)
        set(${xs_VAR} ON)
    else()
        set(${xs_VAR} OFF)
    endif()
    list(APPEND XSPE_SWITCHES ${name})
    set(XSPE_SWITCH_VAR_${name} ${xs_VAR})
    set(XSPE_SWITCH_FROM_${name} "${xs_from}")
    set(XSPE_SWITCH_DOC_${name} "${xs_DOC}")
endmacro()

# The guest threads (src/sched/README.md): sched, the deterministic scheduler
# on one host thread, or host, a host thread for each guest thread. A value,
# not a switch: the threads-host switch below follows it.
set(XSPE_THREADS sched CACHE STRING
    "the guest threads: sched (deterministic, on one host thread) or host (a host thread each, src/sched)")
set_property(CACHE XSPE_THREADS PROPERTY STRINGS sched host)
if(NOT XSPE_THREADS MATCHES "^(sched|host)$")
    message(FATAL_ERROR "XSPE_THREADS=${XSPE_THREADS}: sched or host")
endif()
if(XSPE_THREADS STREQUAL "host")
    set(xspe_threads_host ON)
else()
    set(xspe_threads_host OFF)
endif()

# ---- the switches ----

xspe_switch(hle VAR XSPE_HLE HLE ON LLE OFF
    DOC "the machine's firmware and system software high-level emulated: XSPE_MACHINE_HLE_AREAS are in the build")
xspe_switch(interp VAR XSPE_MACHINE_INTERP
    DOC "the guests run in their interpreters only: the binary needs no isel pair and no recompiler onto the CPU host")
xspe_switch(mips-bus VAR XSPE_MIPS_BUS
    DOC "the MIPS models' loads, stores and fetches go through the machine's memory map (src/isa/mips/bus.lisp)")
xspe_switch(threads-host VAR XSPE_THREADS_HOST DEFAULT ${xspe_threads_host}
    DOC "each guest thread on a host thread, one machine lock for the HLE (XSPE_THREADS=host, src/sched/host.lisp)")
xspe_switch(a64-cas VAR XSPE_A64_CAS DEFAULT ${xspe_threads_host}
    DOC "A64's store-exclusives are host compare-and-swaps (src/isa/a64/ldst.lisp): on with XSPE_THREADS=host")
xspe_switch(ppc-cas VAR XSPE_PPC_CAS DEFAULT ${xspe_threads_host}
    DOC "the PowerPC's store-conditionals are host compare-and-swaps (src/isa/ppc/ldst.lisp): on with XSPE_THREADS=host")
xspe_switch(spu-cas VAR XSPE_SPU_CAS DEFAULT ${xspe_threads_host}
    DOC "the SPU's getllar, putllc and putlluc take their line's stripe (src/isa/spu/mfc.lisp): on with XSPE_THREADS=host")
xspe_switch(ps4-write-back VAR XSPE_PS4_WRITE_BACK
    DOC "the PS4's flipped GPU-drawn buffers are copied back to guest memory (re-tiled) at every flip: waits for the device")

# ---- <build>/gen/build.lisp ----

if(NOT XSPE_GEN_DIR)
    set(XSPE_GEN_DIR ${CMAKE_BINARY_DIR}/gen)
endif()
set(XSPE_BUILD_LISP ${XSPE_GEN_DIR}/build.lisp)
set(xspe_on)
set(xspe_doc)
foreach(s ${XSPE_SWITCHES})
    if(${XSPE_SWITCH_VAR_${s}})
        list(APPEND xspe_on ":${s}")
        set(state on)
    else()
        set(state off)
    endif()
    string(APPEND xspe_doc ";;;;   ${s} (${XSPE_SWITCH_VAR_${s}}) ${state}, from ${XSPE_SWITCH_FROM_${s}}: ${XSPE_SWITCH_DOC_${s}}\n")
endforeach()
list(JOIN xspe_on " " xspe_on)
string(CONCAT xspe_build_text
    ";;;; build.lisp - this build's switches (generated by cmake/switch.cmake, do not edit).\n"
    ";;;; SPDX-License-Identifier: GPL-3.0-or-later\n"
    ";;;;\n"
    ";;;; docs/design.md, \"Build switches\". Machine ${XSPE_MACHINE}, mode ${XSPE_MODE}:\n"
    "${xspe_doc}"
    "\n(in-package :core)\n\n"
    "(defmodel build :family build :role :build :machine :${XSPE_MACHINE} :mode :${XSPE_MODE} :threads :${XSPE_THREADS}\n"
    "  :features (${xspe_on}))\n")
# rewritten only when it changes, so that a reconfigure does not retranspile
file(WRITE ${XSPE_BUILD_LISP}.new "${xspe_build_text}")
configure_file(${XSPE_BUILD_LISP}.new ${XSPE_BUILD_LISP} COPYONLY)
get_property(xspe_switches_reported GLOBAL PROPERTY XSPE_SWITCHES_REPORTED)
if(NOT xspe_switches_reported)
    set_property(GLOBAL PROPERTY XSPE_SWITCHES_REPORTED TRUE)
    message(STATUS "Build switches: machine ${XSPE_MACHINE}, mode ${XSPE_MODE}, on: ${xspe_on}")
endif()
