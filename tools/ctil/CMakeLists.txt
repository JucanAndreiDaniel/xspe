# SPDX-License-Identifier: GPL-3.0-or-later
find_path(CTIL_VULKAN_INCLUDE vulkan/vulkan.h)
find_library(CTIL_VULKAN_LIB vulkan)
find_program(CTIL_GLSLANG glslangValidator)
find_program(CTIL_GLSLC glslc)

set(ctil_stoke_spv_deps)
if(CTIL_VULKAN_INCLUDE AND CTIL_VULKAN_LIB AND (CTIL_GLSLANG OR CTIL_GLSLC))
    set(CTIL_STOKE_SPV "${CMAKE_CURRENT_BINARY_DIR}/stoke.spv" CACHE INTERNAL "Compiled STOKE compute SPIR-V")
    set(CTIL_STOKE_SPV_H "${CMAKE_CURRENT_BINARY_DIR}/stoke_spv.h" CACHE INTERNAL "Compiled STOKE SPIR-V header")
    set(CTIL_STOKE_SPV_DIR "${CMAKE_CURRENT_BINARY_DIR}" CACHE INTERNAL "Directory of stoke_spv.h")
    set(CTIL_STOKE_HAVE_VULKAN ON CACHE INTERNAL "ctil STOKE Vulkan GPU backend enabled")
    add_custom_command(
        OUTPUT ${CTIL_STOKE_SPV} ${CTIL_STOKE_SPV_H}
        COMMAND ${CMAKE_COMMAND}
            -DGLSLANG=${CTIL_GLSLANG}
            -DGLSLC=${CTIL_GLSLC}
            -DIN_COMP=${CMAKE_CURRENT_SOURCE_DIR}/src/stoke.comp
            -DOUT_SPV=${CTIL_STOKE_SPV}
            -DOUT_H=${CTIL_STOKE_SPV_H}
            -P ${CMAKE_CURRENT_SOURCE_DIR}/stoke_spv.cmake
        DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/src/stoke.comp ${CMAKE_CURRENT_SOURCE_DIR}/stoke_spv.cmake
        COMMENT "ctil: compiling STOKE Vulkan compute shader (stoke.comp -> SPIR-V)"
        VERBATIM)
    add_custom_target(ctil_stoke_spv_gen DEPENDS ${CTIL_STOKE_SPV} ${CTIL_STOKE_SPV_H})
    set(ctil_stoke_spv_deps ${CTIL_STOKE_SPV_H})
    message(STATUS "ctil STOKE Vulkan backend: ON (headers=${CTIL_VULKAN_INCLUDE}, lib=${CTIL_VULKAN_LIB})")
else()
    set(CTIL_STOKE_HAVE_VULKAN OFF CACHE INTERNAL "ctil STOKE Vulkan GPU backend enabled")
    message(STATUS "ctil STOKE Vulkan backend: OFF (CTIL_VULKAN_INCLUDE=${CTIL_VULKAN_INCLUDE}, CTIL_VULKAN_LIB=${CTIL_VULKAN_LIB}, CTIL_GLSLANG=${CTIL_GLSLANG}, CTIL_GLSLC=${CTIL_GLSLC})")
endif()

add_executable(ctil
    src/main.c
    src/obj.c
    src/ival.c
    src/reader.c
    src/print.c
    src/eval.c
    src/builtin.c
    src/lower.c
    src/sat.c
    src/mca.c
    src/feg.c
    src/fuse.c
    src/rules.c
    src/poly.c
    src/holes.c
    src/stoke.c
    src/stoke_vk.c
    src/egraph.c
    src/synth.c src/blast.c
    src/worker.c
    ${ctil_stoke_spv_deps})
target_compile_options(ctil PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(ctil PRIVATE m)
if(CTIL_STOKE_HAVE_VULKAN)
    target_compile_definitions(ctil PRIVATE CTIL_HAVE_VULKAN=1)
    target_include_directories(ctil PRIVATE ${CTIL_VULKAN_INCLUDE} ${CTIL_STOKE_SPV_DIR})
    target_link_libraries(ctil PRIVATE ${CTIL_VULKAN_LIB})
    add_dependencies(ctil ctil_stoke_spv_gen)
endif()
target_compile_definitions(ctil PRIVATE CTIL_PRELUDE="${CMAKE_CURRENT_SOURCE_DIR}/lisp/prelude.lisp"
    CTIL_CLSYMS="${CMAKE_CURRENT_SOURCE_DIR}/lisp/clsyms.lisp")

# the value word's encoding (src/value.h, src/config.h): each range's ends and a stride both ways
add_executable(ctil_value_test tests/value_test.c)
add_test(NAME ctil_value COMMAND ctil_value_test)

# a frame's hand-over to the display's thread (resolute/vulkan/handover.h): a put never waits for the display,
# and the frames put while one is shown are one show
find_package(Threads)
if(Threads_FOUND)
    add_executable(present_handover_test ${PROJECT_SOURCE_DIR}/tests/present/handover_test.c)
    target_include_directories(present_handover_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/resolute/vulkan)
    target_link_libraries(present_handover_test PRIVATE Threads::Threads)
    add_test(NAME present_handover COMMAND present_handover_test)
endif()
