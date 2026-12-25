# SPDX-License-Identifier: GPL-3.0-or-later
# tools/xcc on what ctil's C for a kit (kit.c) asks of it: its size (the
# preprocessor and the parser stay linear in the file), and the GNU C it is
# written in, each piece against a golden file.
if(XSPE_BUILD_XCC AND TARGET xcc)
    # __LINE__ and __FILE__, written, out of a macro, and after #line and a line marker
    xspe_cc_test(xcc_line --tree line.c)
    xspe_cc_test(xcc_line_bad --tree line_bad.c EXPECT_NONZERO)
    add_test(NAME xcc_lines
        COMMAND ${CMAKE_COMMAND} -DXCC=$<TARGET_FILE:xcc> -DOUT=${CMAKE_CURRENT_BINARY_DIR} -DN=200000
            -DLIMIT=30 -P ${cc_t}/lines.cmake)
    set_tests_properties(xcc_lines PROPERTIES TIMEOUT 60)
    # 200,000 names with linkage and a function of 4,000 short lives: the
    # parser's names and types, the definitions and the registers stay near
    # linear (many.c), under a time limit
    add_test(NAME xcc_many
        COMMAND ${CMAKE_COMMAND} -DXCC=$<TARGET_FILE:xcc> -DKITC=${cc_t}/many.c -DINC= -DLIMIT=30
            -P ${cc_t}/kitc_check.cmake)
    set_tests_properties(xcc_many PROPERTIES TIMEOUT 60)
    # attributes: kept, constructor, or refused with the name
    xspe_cc_test(xcc_attr_bad --tree attr_bad.c EXPECT_NONZERO)
    # the atomic built-ins and thread-local objects, a word a line, and what
    # they refuse
    xspe_cc_test(xcc_atomic --bitcode atomic.c)
    xspe_cc_test(xcc_atomic_bad "-k --bitcode" atomic_bad.c EXPECT_NONZERO)
    # --exe's header: the flags (0 unless --native) and the thread-local block
    add_test(NAME xcc_exehead
        COMMAND ${CMAKE_COMMAND} -DXCC=$<TARGET_FILE:xcc> -DSRC=${PROJECT_SOURCE_DIR}
            -DOUT=${CMAKE_CURRENT_BINARY_DIR} -P ${cc_t}/exehead.cmake)
    # programs as tests.cmake's xcc_program runs them, with images of their own
    set(cc_images)
    # the quiet comparisons and the byte swaps
    xcc_program(gnu gnu.c)
    # the constructors' table, in the order a start calls them
    xcc_program(ctor ctor.c XCC_ONLY)
    # a struct of more than 256 members
    xcc_program(wide wide.c)
    # frames above 32752 bytes
    xcc_program(bigframe bigframe.c)
    # initialisers with braces left out
    xcc_program(elide elide.c)
    add_custom_target(xcc_kitc_images ALL DEPENDS ${cc_images})
    # this tree's kit.c, every function lowered, as the bitcode's program and
    # as an ahead-of-time kit's (kitc_check.cmake), with the kit's own
    # definitions and include directories
    if(TARGET ${XSPE_PREFIX} AND XSPE_PLATFORM STREQUAL "unix")
        add_test(NAME xcc_kitc
            COMMAND ${CMAKE_COMMAND} -DXCC=$<TARGET_FILE:xcc> -DKITC=${PROJECT_BINARY_DIR}/${XSPE_PREFIX}.c
                "-DINC=$<JOIN:$<TARGET_PROPERTY:${XSPE_PREFIX},INCLUDE_DIRECTORIES>,|>"
                "-DDEFS=$<JOIN:$<TARGET_PROPERTY:${XSPE_PREFIX},COMPILE_DEFINITIONS>,|>" -DLIMIT=600
                -P ${cc_t}/kitc_check.cmake)
        set_tests_properties(xcc_kitc PROPERTIES TIMEOUT 1500)
    endif()
    # the kit's twin (kit.c by xcc and cbcaot, cmake/kit.cmake) answers as the kit does (kittwin.cmake)
    if(TARGET ${XSPE_PREFIX}_xcc)
        add_test(NAME xcc_kit_twin
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DTWIN=$<TARGET_FILE:${XSPE_PREFIX}_xcc>
                -DCASES=${PROJECT_SOURCE_DIR}/tests/sys/${XSPE_MACHINE}/kitopts.txt -P ${cc_t}/kittwin.cmake)
        set_tests_properties(xcc_kit_twin PROPERTIES TIMEOUT 900)
        # the twin's save states, and each kit's loaded by the other (tests/run/state.cmake), where kit_state is
        if(TEST kit_state)
            add_test(NAME xcc_kit_state
                COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DTWIN=$<TARGET_FILE:${XSPE_PREFIX}_xcc>
                    -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches} -DCTIL_OPTS=@${xspe_ctil_optdir}/xcc_kit_state.rsp "-DINPUT=${kit_state_input}" -DPYTHON=${XSPE_PYTHON3}
                    -DOUT=${CMAKE_CURRENT_BINARY_DIR}/xcc_kit_state -P ${PROJECT_SOURCE_DIR}/tests/run/state.cmake)
            set_tests_properties(xcc_kit_state PROPERTIES TIMEOUT 900)
        endif()
    endif()
endif()
