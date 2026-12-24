# SPDX-License-Identifier: GPL-3.0-or-later
# Apple Metal IR (AIR 2.9): semantics, cost models, binary emitter, and GPU hardware checks.
set(air_dir ${CMAKE_CURRENT_LIST_DIR})

# Behavioral semantics against src/core/float.lisp and shade.lisp
xspe_eval_test(air_sem ${XSPE_CORE} ${XSPE_AIR} ${air_dir}/sem.lisp)

# Generic and Apple M5 cost models
xspe_eval_test(air_cost ${XSPE_CORE} ${XSPE_AIR}
    ${PROJECT_SOURCE_DIR}/src/isa/air/cost/apple-m5.lisp
    ${air_dir}/cost.lisp)

# Binary AIR 2.9 + MTLB emitter for vertex (invariant pos), fragment ([[color(0)]]), and compute
xspe_eval_test(air_emit ${XSPE_CORE} ${PROJECT_SOURCE_DIR}/src/isel/package.lisp
    ${PROJECT_SOURCE_DIR}/tests/isel/fileout.lisp ${XSPE_AIR} ${air_dir}/emit.lisp)

xspe_eval_test(air_private ${XSPE_CORE} ${XSPE_AIR} ${air_dir}/private.lisp)

xspe_eval_test(air_sample ${XSPE_CORE} ${XSPE_AIR} ${air_dir}/sample.lisp)

# Bidirectional generic matching (SPIR-V -> AIR and AIR -> SPIR-V) via src/isel
xspe_eval_test(air_bidir ${XSPE_CORE} ${XSPE_SPIRV} ${XSPE_AIR} ${XSPE_ISEL_CORE} ${XSPE_ISEL_SPV} ${air_dir}/bidir.lisp)

set(air_val_live OFF)
if(APPLE)
    if(XSPE_WITH_METAL)
        set(air_val_live ON)
    endif()
endif()
add_test(NAME air_val
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches} -DCTIL_OPTS=@${xspe_ctil_optdir}/air_val.rsp ${XSPE_CC_ARG}
        "-DLISP=${XSPE_CORE};${PROJECT_SOURCE_DIR}/src/isel/package.lisp;${XSPE_AIR}" -DGEN=${air_dir}/emit.lisp
        "-DMODULES=vs=vs_main=vertex;fs=fs_main=fragment;cs=cs_main=kernel;tw=cs_main=kernel;pv=cs_main=kernel"
        -DTESTSRC=${air_dir}/val_test.m -DOUT=${CMAKE_CURRENT_BINARY_DIR}/airval
        -DLIVE=${air_val_live} -DRUN_SPECS=OFF "-DRUN_OK=air_val ok"
        "-DEXPECT=vs=air\\.invariant,fs=air\\.compile\\.framebuffer_fetch_enable,pv=alloca i32"
        -P ${air_dir}/val.cmake)
set_tests_properties(air_val PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: ")
if(air_val_live)
    set_tests_properties(air_val PROPERTIES RUN_SERIAL TRUE)
endif()

if(APPLE)
    add_test(NAME air_math_strict
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches} -DCTIL_OPTS=@${xspe_ctil_optdir}/air_math_strict.rsp ${XSPE_CC_ARG}
            "-DLISP=${XSPE_CORE};${XSPE_AIR}" -DGEN=${air_dir}/math_strict.lisp
            -DTESTSRC=${air_dir}/math_strict.m -DOUT=${CMAKE_CURRENT_BINARY_DIR}/airmath
            -P ${air_dir}/math_strict.cmake)
    set_tests_properties(air_math_strict PROPERTIES RUN_SERIAL TRUE)
endif()
