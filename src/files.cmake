# SPDX-License-Identifier: GPL-3.0-or-later
# The kit's files in load order, for one build: a machine (its guest ISAs
# and its system), a CPU host and a GPU host (docs/design.md, "Guests,
# hosts and machines"). Each area lists its own files in <area>/files.cmake
# (appending to LPS3_LISP); core comes first.
set(LPS3_MACHINE ps3 CACHE STRING "the machine: src/sys/<machine>")
set(LPS3_HOST x86 CACHE STRING "the CPU host ISA: src/isa/<host>")
set(LPS3_GPU vk CACHE STRING "the GPU host: vk (Vulkan, shaders in SPIR-V)")
if(NOT EXISTS ${CMAKE_CURRENT_LIST_DIR}/sys/${LPS3_MACHINE}/machine.cmake)
    message(FATAL_ERROR "LPS3_MACHINE=${LPS3_MACHINE}: no src/sys/${LPS3_MACHINE}/machine.cmake")
endif()
if(NOT EXISTS ${CMAKE_CURRENT_LIST_DIR}/isa/${LPS3_HOST}/files.cmake)
    message(FATAL_ERROR "LPS3_HOST=${LPS3_HOST}: no src/isa/${LPS3_HOST}")
endif()
if(NOT LPS3_GPU STREQUAL "vk")
    message(FATAL_ERROR "LPS3_GPU=${LPS3_GPU}: only vk is described")
endif()
set(LPS3_GPU_ISAS spirv vk)

set(LPS3_LISP
    ${CMAKE_CURRENT_LIST_DIR}/core/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/types.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/bits.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/float.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/vec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/host.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/native.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/console.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/isa.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/gfx.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/texfmt.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/shade.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core/cost.lisp)
set(LPS3_CORE ${LPS3_LISP})

# the machine: LPS3_GUESTS (its guest ISAs, src/isa/<isa>) and
# LPS3_MACHINE_AREAS (its system, src/sys/<machine>/...)
include(${CMAKE_CURRENT_LIST_DIR}/sys/${LPS3_MACHINE}/machine.cmake)

# LPS3_<ISA>: every ISA's own files (src/isa/<isa>/files.cmake), whether or
# not the build gives it a role: tests load an ISA outside the build's roles
# (the x86 tests in a build for another host, a new ISA's tests in every
# build). LPS3_ISAS lists them. Only the ISAs with a role go into LPS3_LISP.
file(GLOB lps3_isa_dirs RELATIVE ${CMAKE_CURRENT_LIST_DIR}/isa ${CMAKE_CURRENT_LIST_DIR}/isa/*/files.cmake)
set(LPS3_ISAS)
set(lps3_lisp_saved ${LPS3_LISP})
foreach(f ${lps3_isa_dirs})
    get_filename_component(isa ${f} DIRECTORY)
    list(APPEND LPS3_ISAS ${isa})
    set(LPS3_LISP)
    include(${CMAKE_CURRENT_LIST_DIR}/isa/${isa}/files.cmake)
    string(TOUPPER ${isa} ISA)
    set(LPS3_${ISA} ${LPS3_LISP})
endforeach()
set(LPS3_LISP ${lps3_lisp_saved})

# LPS3_<AREA>: the files one area adds (tests load core + their area + its
# dependencies only, see tests/<area>/tests.cmake). Guests and hosts are
# roles of a build: every ISA lives in src/isa/<isa>, whichever it plays.
set(lps3_areas lib)
foreach(isa ${LPS3_GUESTS} ${LPS3_HOST} ${LPS3_GPU_ISAS})
    list(APPEND lps3_areas isa/${isa})
endforeach()
list(REMOVE_DUPLICATES lps3_areas)
# isel before the presenter: the presenter runs the shader translator (isel/rsxspvt.lisp).
# src/present presents the RSX; a machine whose GPU it does not present sets
# LPS3_MACHINE_PRESENTER OFF in its machine.cmake and shows its frames with
# its own glue (the PS1: src/sys/ps1/present.lisp)
if(NOT DEFINED LPS3_MACHINE_PRESENTER OR LPS3_MACHINE_PRESENTER)
    set(lps3_presenter present)
else()
    set(lps3_presenter)
endif()
list(APPEND lps3_areas isel ${lps3_presenter} sys/${LPS3_MACHINE} ${LPS3_MACHINE_AREAS} rec run)
foreach(area ${lps3_areas})
    get_filename_component(name ${area} NAME)
    string(TOUPPER ${name} AREA)
    if(area MATCHES "^isa/")
        list(APPEND LPS3_LISP ${LPS3_${AREA}})
    elseif(EXISTS ${CMAKE_CURRENT_LIST_DIR}/${area}/files.cmake)
        set(before ${LPS3_LISP})
        include(${CMAKE_CURRENT_LIST_DIR}/${area}/files.cmake)
        set(added ${LPS3_LISP})
        list(REMOVE_ITEM added ${before})
        set(LPS3_${AREA} ${added})
    endif()
endforeach()

# What the CPU host lacks of what a build needs from it (docs/isa.md, "As
# a host"): a host ISA may be described before it is complete. The build
# then still configures, the description and its tests still run, but the
# parts that need what is missing (the emulator binary) are left out, with
# this list as the reason.
set(LPS3_HOST_MISSING)
file(GLOB lps3_host_costs ${CMAKE_CURRENT_LIST_DIR}/isa/${LPS3_HOST}/cost/*.lisp)
if(NOT lps3_host_costs)
    list(APPEND LPS3_HOST_MISSING "a cost model (src/isa/${LPS3_HOST}/cost/<model>.lisp, docs/cost.md)")
endif()
# A machine whose guests the build runs in their interpreters only sets
# LPS3_MACHINE_INTERP in its machine.cmake (a new machine, before its pairs
# and recompiler exist: the PS1, the PS2): its binary needs no isel pair and
# no recompiler onto the CPU host.
if(NOT lps3_isel_host_pairs AND NOT LPS3_MACHINE_INTERP)
    string(REPLACE ";" " " lps3_guest_names "${LPS3_GUESTS}")
    list(APPEND LPS3_HOST_MISSING
        "an isel pair for a guest of ${LPS3_MACHINE} (src/isel/<guest>${LPS3_HOST}.lisp, guests: ${lps3_guest_names}, docs/isel.md)")
endif()
if(NOT LPS3_REC AND NOT LPS3_MACHINE_INTERP)
    list(APPEND LPS3_HOST_MISSING
        "a recompiler (its host layer, and src/rec/<guest>${LPS3_HOST}m.lisp and <guest>${LPS3_HOST}.lisp, docs/rec.md)")
endif()
get_property(lps3_host_reported GLOBAL PROPERTY LPS3_HOST_REPORTED)
if(LPS3_HOST_MISSING AND NOT lps3_host_reported)
    set_property(GLOBAL PROPERTY LPS3_HOST_REPORTED TRUE)
    list(JOIN LPS3_HOST_MISSING "\n  - " lps3_missing_text)
    message(WARNING "LPS3_HOST=${LPS3_HOST} is not a complete CPU host yet; it lacks\n  - ${lps3_missing_text}\n"
        "The emulator binary is not built; the descriptions and their tests are. See docs/isa.md.")
endif()

# the machine's entry for the emulator binary (src/CMakeLists.txt): loaded
# after everything else, and only by the binary
set(LPS3_MAIN ${LPS3_MACHINE_MAIN})
