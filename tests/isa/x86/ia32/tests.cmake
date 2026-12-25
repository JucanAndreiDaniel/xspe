# SPDX-License-Identifier: GPL-3.0-or-later
# IA-32 (src/isa/x86/ia32): its models, the emitter's bytes, the generated forms. The tests pin their model
# and features (model/<m>.lisp, feat0.lisp or featsse.lisp in place of the build's choice), so their
# output does not depend on XSPE_I386_MODELS.
set(i386_t ${CMAKE_CURRENT_LIST_DIR})
set(i386_src ${PROJECT_SOURCE_DIR}/src/isa/x86/ia32)
# XSPE_I386 with model M and the feature file F
function(i386_files out m f)
    set(l ${XSPE_I386})
    list(TRANSFORM l REPLACE "/model/[a-z0-9]+\\.lisp$" "/model/${m}.lisp")
    list(TRANSFORM l REPLACE "^.*/i386feat\\.lisp$" "${f}")
    set(${out} ${l} PARENT_SCOPE)
endfunction()
# A build with the system level (the i386-sys switch: XSPE_I386 has its forms, the step its real-address and
# protected modes) has other counts of forms and another step: these goldens are the flat guest's, run in
# the builds without it (the q35's system level has tests/sys/q35)
foreach(m i486 i586 i686)
    i386_files(files_${m} ${m} ${i386_t}/feat0.lisp)
    if(NOT XSPE_I386_SYSTEM)
        xspe_eval_test(i386_model_${m} ${XSPE_CORE} ${files_${m}} ${i386_t}/model.lisp)
    endif()
endforeach()
i386_files(files_p3 i686 ${i386_t}/featsse.lisp)
if(NOT XSPE_I386_SYSTEM)
    xspe_eval_test(i386_model_p3 ${XSPE_CORE} ${files_p3} ${i386_t}/model.lisp)
    # the emitter against LLVM and the decoder against the emitter, every form of the Pentium III's model
    xspe_eval_test(i386_enc ${XSPE_CORE} ${files_p3} ${i386_t}/enc.lisp)
    # each DEFX86 form of IA-32 the same instruction of the ISA i386's DEFINSN registry (tests/isa/x86/definsn.lisp)
    xspe_eval_test(i386_definsn_same ${XSPE_CORE} ${files_p3} ${PROJECT_SOURCE_DIR}/tests/isa/x86/definsn.lisp)
    # semantics of the misc IA-32 forms (ia32/misc.lisp) and zero :unread forms across the IA-32 table
    xspe_eval_test(i386_misc ${XSPE_CORE} ${files_p3} ${i386_t}/misc.lisp)
endif()
# code of the i486 that names a P6 form: refused
xspe_eval_test(i386_refuse EXPECT_NONZERO ${XSPE_CORE} ${files_i486} ${i386_t}/refuse.lisp)
# values a form's encoding cannot hold: refused, said, the run stopped (src/isa/x86/encfit.lisp, X86-UNFIT-P)
xspe_eval_test(i386_encrefuse EXPECT_NONZERO ${XSPE_CORE} ${files_p3} ${i386_t}/encrefuse.lisp)
# a recompiler's vvvv on IA-32, which no form has: said, the run stopped
xspe_eval_test(i386_novvvv EXPECT_NONZERO ${XSPE_CORE} ${files_p3} ${i386_t}/novvvv.lisp)

# the generated Lisp against its generator (the SDM's PDF and pdftotext, -DXSPE_REGEN=ON)
if(XSPE_REGEN AND TARGET sdmgen)
    add_test(NAME i386_regen
        COMMAND ${CMAKE_COMMAND} -DSDMGEN=$<TARGET_FILE:sdmgen> -DPDFTOTEXT=${XSPE_PDFTOTEXT} -DPDF=${XSPE_SDM_PDF}
            -DSHA=${XSPE_SDM_SHA256} "-DOVERRIDES=${XSPE_SDM_OVERRIDES};${XSPE_SDM32_OVERRIDES}" -DMODE=32
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/i386_regen -DREF=${PROJECT_SOURCE_DIR}/src/isa/x86/ia32/gen
            -P ${PROJECT_SOURCE_DIR}/tests/isa/x86/regen.cmake)
endif()

# the guest role's step (guest.lisp) on small programs: the i486 (CMOVcc raises #UD) and the i686
if(NOT XSPE_I386_SYSTEM)
foreach(m i486 i686)
    xspe_eval_test(i386_step_${m} ${XSPE_CORE} ${files_${m}} ${i386_src}/guest.lisp ${i386_t}/step.lisp)
endforeach()
endif()
# a machine's own memory map under the guest (the i386-bus switch, src/isa/i386/bus.lisp): the fetch,
# the loads and stores, the x87's, through the machine's functions
set(files_i686_bus ${files_i686})
list(FIND files_i686_bus ${i386_src}/state.lisp i386_state_at)
math(EXPR i386_state_at "${i386_state_at} + 1")
list(INSERT files_i686_bus ${i386_state_at} ${i386_src}/bus.lisp)
xspe_eval_test(i386_busmachine ${XSPE_CORE} ${files_i686_bus} ${i386_src}/guest.lisp ${i386_t}/busmachine.lisp)
# the emitter, the decoder and the step lowered to C (the i686)
xspe_lower_test(i386 ${XSPE_CORE} ${files_i686} ${i386_src}/guest.lisp ${i386_t}/lower.lisp)
# the cost models of the host role (cost.lisp, cost/<model>.lisp)
if(NOT XSPE_I386_SYSTEM)
xspe_eval_test(i386_cost ${XSPE_CORE} ${files_i686} ${i386_src}/cost/i486.lisp ${i386_src}/cost/p5.lisp
    ${i386_src}/cost/p6.lisp ${i386_src}/cost/pentm.lisp ${i386_src}/cost/netburst.lisp ${i386_src}/cost/prescott.lisp
    ${i386_src}/cost/merom.lisp ${i386_src}/cost.lisp ${i386_t}/cost.lisp)
endif()

# the x87 forms (src/isa/x86/x87forms.lisp) against this machine's own x87 (an x86 host only): x87diff.c
# runs each instruction on random states and writes the cases, tests/isa/x86/x87case.lisp's runner runs them
# through the step (x86_x87diff the same cases through x86-64's)
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(amd64|AMD64|x86_64)$")
    set(x87_cases ${CMAKE_CURRENT_BINARY_DIR}/isa/i386/x87cases.lisp)
    add_test(NAME i386_x87diff_cases
        COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} -DSRC=${i386_t}/x87diff.c "-DARGS=12;7"
            -DOUT=${x87_cases} -P ${PROJECT_SOURCE_DIR}/tests/core/fltcases.cmake)
    set_tests_properties(i386_x87diff_cases PROPERTIES FIXTURES_SETUP x87_cases)
    xspe_eval_test(i386_x87diff ${XSPE_CORE} ${files_p3} ${i386_src}/guest.lisp ${x87_cases}
        ${PROJECT_SOURCE_DIR}/tests/isa/x86/x87case.lisp ${i386_t}/x87diff.lisp)
    set_tests_properties(i386_x87diff PROPERTIES FIXTURES_REQUIRED x87_cases)
endif()

# the transcendental instructions' results (src/isa/x86/x87.lisp) against GNU MPFR: x87trans.c writes the
# correctly rounded results of the x87's own reduction, checked evaluated and lowered (their :ext144
# values of the 256-bit class, in C); and, where the pages leave a result undefined, against what an
# Intel core gave (x87edge.lisp)
xspe_eval_test(i386_x87edge ${XSPE_CORE} ${files_p3} ${i386_t}/x87edge.lisp)
# MPFR as tests/CMakeLists.txt finds it for core_extdiff (its areas' files come before that)
find_path(XSPE_MPFR_INCLUDE mpfr.h)
find_library(XSPE_MPFR_LIB mpfr)
find_library(XSPE_GMP_LIB gmp)
if(XSPE_MPFR_INCLUDE AND XSPE_MPFR_LIB AND XSPE_GMP_LIB)
    set(x87t_cases ${CMAKE_CURRENT_BINARY_DIR}/isa/i386/x87tcases.lisp)
    add_test(NAME i386_x87trans_cases
        COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} -DFLAGS=-I${XSPE_MPFR_INCLUDE}
            "-DLIBS=${XSPE_MPFR_LIB};${XSPE_GMP_LIB}" -DSRC=${i386_t}/x87trans.c "-DARGS=30;1"
            -DOUT=${x87t_cases} -P ${PROJECT_SOURCE_DIR}/tests/core/fltcases.cmake)
    set_tests_properties(i386_x87trans_cases PROPERTIES FIXTURES_SETUP x87t_cases)
    xspe_eval_test(i386_x87trans ${XSPE_CORE} ${files_p3} ${x87t_cases} ${i386_t}/x87trans.lisp
        ${i386_t}/run.lisp)
    xspe_lower_test(i386_x87trans ${XSPE_CORE} ${files_p3} ${x87t_cases} ${i386_t}/x87trans.lisp)
    set_tests_properties(i386_x87trans lower_i386_x87trans PROPERTIES FIXTURES_REQUIRED x87t_cases)
endif()
