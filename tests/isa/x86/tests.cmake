# SPDX-License-Identifier: GPL-3.0-or-later
# x86-64: semantics on sample values and the emitter's bytes (ctil --eval, golden output).
set(x86_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(x86_sem ${XSPE_CORE} ${XSPE_X86} ${x86_t}/sem.lisp)
xspe_eval_test(x86_vec ${XSPE_CORE} ${XSPE_X86} ${x86_t}/vec.lisp)
# known errors of external x86-64 models (#4068, [CRYPTONOTES-15]): vpshufb opmask refusal and VEX memory widths at a page edge
set(x86_errata_files ${XSPE_X86})
list(FIND x86_errata_files ${PROJECT_SOURCE_DIR}/src/isa/x86/state.lisp x86_errata_state_idx)
math(EXPR x86_errata_bus_idx "${x86_errata_state_idx} + 1")
list(INSERT x86_errata_files ${x86_errata_bus_idx} ${PROJECT_SOURCE_DIR}/src/isa/x86/bus.lisp)
xspe_eval_test(x86_errata ${XSPE_CORE} ${x86_errata_files} ${x86_t}/errata.lisp)
xspe_eval_test(x86_enc ${XSPE_CORE} ${XSPE_X86} ${x86_t}/enc.lisp)
# each DEFX86 form the same instruction of the ISA's DEFINSN registry: name, index, encoding word, bytes
xspe_eval_test(x86_definsn_same ${XSPE_CORE} ${XSPE_X86} ${x86_t}/definsn.lisp)
# a DEFINSN whose word is not the one its opcode column gives: refused, the two words said
xspe_eval_test(x86_definsn_word EXPECT_NONZERO ${XSPE_CORE} ${XSPE_X86} ${x86_t}/defword.lisp)
# values a form's encoding cannot hold: refused, said, the run stopped (encfit.lisp, X86-UNFIT-P)
xspe_eval_test(x86_encrefuse EXPECT_NONZERO ${XSPE_CORE} ${XSPE_X86} ${x86_t}/encrefuse.lisp)
xspe_eval_test(x86_semall ${XSPE_CORE} ${XSPE_X86} ${x86_t}/semall.lisp)

# the emitter and decoder lowered to C (as the recompiler uses them)
xspe_lower_test(x86 ${XSPE_CORE} ${XSPE_X86} ${x86_t}/lower.lisp)
# ... and given a register its form cannot encode, lowered and run: said as encrefuse's, the run stopped
add_test(NAME x86_encrefuse_lower
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches} -DCTIL_OPTS=@${xspe_ctil_optdir}/x86_encrefuse_lower.rsp -DPREFIX=${XSPE_PREFIX} ${XSPE_CC_ARG}
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/encrefuse
        "-DINPUT=${XSPE_CORE};${XSPE_X86};${x86_t}/encrefusel.lisp" -P ${x86_t}/encrefuse.cmake)
# forms whose temporaries are wider than 64 bits, lowered and run (lowerwide.lisp)
xspe_lower_test(x86wide ${XSPE_CORE} ${XSPE_X86} ${x86_t}/lowerwide.lisp)
# MOV r/m, Sreg and MOV Sreg, r/m16 with a machine's segment registers, lowered and run (sreg.lisp)
xspe_lower_test(x86sreg ${XSPE_CORE} ${XSPE_X86} ${x86_t}/sreg.lisp)
# CVTPD2DQ, whose stacked opcode table sdmgen read as plain rows (cvtpd.lisp)
xspe_lower_test(x86cvtpd ${XSPE_CORE} ${XSPE_X86} ${x86_t}/cvtpd.lisp)

# the generated Lisp against its generator (the SDM's PDF and pdftotext, -DXSPE_REGEN=ON)
if(XSPE_REGEN AND TARGET sdmgen)
    add_test(NAME x86_regen
        COMMAND ${CMAKE_COMMAND} -DSDMGEN=$<TARGET_FILE:sdmgen> -DPDFTOTEXT=${XSPE_PDFTOTEXT} -DPDF=${XSPE_SDM_PDF}
            -DSHA=${XSPE_SDM_SHA256} "-DOVERRIDES=${XSPE_SDM_OVERRIDES}" -DOUT=${CMAKE_CURRENT_BINARY_DIR}/x86_regen
            -DREF=${PROJECT_SOURCE_DIR}/src/isa/x86/gen -P ${x86_t}/regen.cmake)
endif()

# the cost model the build selected (XSPE_COST_CPU), and every committed one
xspe_eval_test(x86_cost ${XSPE_CORE} ${XSPE_X86} ${x86_t}/cost.lisp)
file(GLOB x86_cost_models ${PROJECT_SOURCE_DIR}/src/isa/x86/cost/*.lisp)
list(REMOVE_ITEM x86_cost_models ${PROJECT_SOURCE_DIR}/src/isa/x86/cost/xclass.lisp)
list(SORT x86_cost_models)
xspe_eval_test(x86_costall ${XSPE_CORE} ${XSPE_X86} ${x86_cost_models} ${x86_t}/costall.lisp)
# the forms under core's generic CPU model (XSPE_COST_CPU=generic, or auto on an unknown core)
xspe_eval_test(x86_costgeneric ${XSPE_CORE} ${XSPE_X86} ${x86_t}/costgeneric.lisp)
# the costs the search remembers are dropped when a table or the model changes under them
xspe_eval_test(x86_costmemo ${XSPE_CORE} ${XSPE_X86} ${x86_t}/costmemo.lisp)

# the cost models against their generator (ucas's sources, -DXSPE_REGEN=ON -DXSPE_UCAS_DIR=...)
if(XSPE_REGEN AND TARGET costgen)
    add_test(NAME cost_regen
        COMMAND ${CMAKE_COMMAND} -DCOSTGEN=$<TARGET_FILE:costgen> "-DARGS=${XSPE_COSTGEN_ARGS}"
            "-DRDNA_ARGS=${XSPE_COSTGEN_RDNA_ARGS}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/cost_regen -DX86=${PROJECT_SOURCE_DIR}/src/isa/x86/cost
            -DSPIRV=${PROJECT_SOURCE_DIR}/src/isa/spirv/cost -DCORE=${PROJECT_SOURCE_DIR}/src/core/cost
            -DRDNA=${PROJECT_SOURCE_DIR}/src/isa/rdna/cost
            -P ${x86_t}/costgen.cmake)
endif()

# tools/isameas on this machine's CPU (an x86-64 Linux host only): the forms of each class from the
# description that the running CPU has (-DBASE=host: the first of znver4, x86-64-v4, v3, v2 and nocona whose
# features it has), timed in one run on one thread, and a model of them that loads. The figures are this
# machine's, so the test checks that every form runs, that they are plausible (the class alu's latencies 1
# cycle) and that the model loads, not the figures. The target isameas (tools/isameas/CMakeLists.txt) writes
# src/isa/x86/cost/${XSPE_ISAMEAS_NAME}.lisp the same way. The doc has a ; as Zen 5's has.
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(amd64|AMD64|x86_64)$" AND CMAKE_SYSTEM_NAME STREQUAL "Linux")
    # the files joined with |: a ; would split the argument
    string(REPLACE ";" "|" isameas_input "${XSPE_CORE};${XSPE_X86}")
    set(isameas_bases)
    foreach(b znver4=znver4 x86v4=level_4 x86v3=level_3 x86v2=level_2)
        string(REGEX REPLACE "^.*=" "" set "${b}")
        string(REGEX REPLACE "=.*$" "" model "${b}")
        string(REPLACE ";" "," features "${xspe_x86_${set}}")
        list(APPEND isameas_bases "${model}=${features}")
    endforeach()
    list(APPEND isameas_bases "nocona=sse2,sse3") # x86-64 as its first cores had it
    string(REPLACE ";" "|" isameas_bases "${isameas_bases}")
    add_test(NAME isameas_x86
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DRUN_CACHE=OFF -DCC=${CMAKE_C_COMPILER} -DISA=x86 -DINPUT=${isameas_input}
            -DCC_ID=${CMAKE_C_COMPILER_ID} -DBASE=host "-DHOST_BASES=${isameas_bases}" -DNAME=isameastest "-DDOC=the test isameas_x86; a doc with a semicolon, as Zen 5's"
            -DWORK=${CMAKE_CURRENT_BINARY_DIR}/isameas -DOUT=${CMAKE_CURRENT_BINARY_DIR}/isameas/isameastest.lisp
            -DRUNS=1 -DCHECK=ON -P ${PROJECT_SOURCE_DIR}/tools/isameas/isameas.cmake)
    set_tests_properties(isameas_x86 PROPERTIES TIMEOUT 60
        PASS_REGULAR_EXPRESSION "forms, 0 refused.*rows measured.*plausible.*model isameastest loads, [0-9]+ classes")
endif()

# The float forms against this machine's CPU (an x86-64 host only): fpdiff.c
# runs each through its C intrinsic on random operands under a random MXCSR
# (rounding control, DAZ, FTZ) and writes the results and MXCSR after;
# fpdiff.lisp runs the generated semantics on them (docs/float.md).
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(amd64|AMD64|x86_64)$")
    set(x86_fp_cases ${CMAKE_CURRENT_BINARY_DIR}/x86/fpcases.lisp)
    add_test(NAME x86_fpdiff_cases
        COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} "-DFLAGS=${XSPE_NATIVE_CFLAGS};${xspe_strict_fp}"
            -DSRC=${x86_t}/fpdiff.c "-DARGS=200;1" -DOUT=${x86_fp_cases} -P ${PROJECT_SOURCE_DIR}/tests/core/fltcases.cmake)
    set_tests_properties(x86_fpdiff_cases PROPERTIES FIXTURES_SETUP x86_fp_cases)
    xspe_eval_test(x86_fpdiff ${XSPE_CORE} ${XSPE_X86} ${x86_fp_cases} ${x86_t}/fpdiff.lisp)
    set_tests_properties(x86_fpdiff PROPERTIES FIXTURES_REQUIRED x86_fp_cases)
    # Unlike a golden, this result depends on the executing CPU's CPUID and XCR0.
    add_test(NAME x86_hostdiff
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DCC=${CMAKE_C_COMPILER} ${xspe_test_caches}
            -DPROBE=${PROJECT_SOURCE_DIR}/cmake/hostcpu.c
            -DCTIL_OPTS=@${xspe_ctil_optdir}/x86_hostdiff.rsp
            "-DINPUT=${XSPE_CORE};${XSPE_X86}" -DOUT=${CMAKE_CURRENT_BINARY_DIR}/x86/hostdiff
            -DCASES=16 -P ${x86_t}/hostdiff.cmake)
    set_tests_properties(x86_hostdiff PROPERTIES TIMEOUT 300)
    # the EVEX forms with embedded rounding (gen/avx512.lisp) the same way (fpdiff.c -DFPDIFF_EVEX), where
    # -march=native has AVX-512F: a CPU without it cannot run them, and the configure says the test is not there
    include(CheckCSourceCompiles)
    list(JOIN XSPE_NATIVE_CFLAGS " " CMAKE_REQUIRED_FLAGS)
    check_c_source_compiles("#ifndef __AVX512F__\n#error no AVX-512F\n#endif\nint main(void) { return 0; }"
        XSPE_NATIVE_AVX512F)
    unset(CMAKE_REQUIRED_FLAGS)
    if(XSPE_NATIVE_AVX512F)
        set(x86_fp_evex_cases ${CMAKE_CURRENT_BINARY_DIR}/x86/fpcases-evex.lisp)
        add_test(NAME x86_fpdiff_evex_cases
            COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} "-DFLAGS=${XSPE_NATIVE_CFLAGS};${xspe_strict_fp};-DFPDIFF_EVEX"
                -DSRC=${x86_t}/fpdiff.c "-DARGS=200;1" -DOUT=${x86_fp_evex_cases} -P ${PROJECT_SOURCE_DIR}/tests/core/fltcases.cmake)
        set_tests_properties(x86_fpdiff_evex_cases PROPERTIES FIXTURES_SETUP x86_fp_evex_cases)
        xspe_eval_test(x86_fpdiff_evex ${XSPE_CORE} ${XSPE_X86} ${x86_fp_evex_cases} ${x86_t}/fpdiff.lisp)
        set_tests_properties(x86_fpdiff_evex PROPERTIES FIXTURES_REQUIRED x86_fp_evex_cases)
    else()
        message(STATUS "x86_fpdiff_evex not registered: XSPE_NATIVE_CFLAGS (${XSPE_NATIVE_CFLAGS}) give no AVX-512F "
            "on this CPU, which the EVEX forms need")
    endif()
endif()

# the guest role's step (src/isa/x86/guest.lisp), only where x86-64 is a guest
if("x86" IN_LIST XSPE_GUESTS AND (NOT XSPE_I386_BUS OR XSPE_X86_SYSTEM))
    xspe_eval_test(x86_step ${XSPE_CORE} ${XSPE_X86} ${x86_t}/sem.lisp ${x86_t}/step.lisp)
    # an x86-64 function's frame from its CFI (src/lib/cfi.lisp, src/isa/x86/frame.lisp) on our module frame.s:
    # the rows, the private leaves and what in them has no net effect, the cold code of a landing pad; evaluated
    # and lowered (lower_x86_frame, whose binary also measures an ELF named by an argument)
    set(x86_frame_in ${XSPE_CORE} ${XSPE_LIB} ${XSPE_CFI} ${XSPE_X86} ${XSPE_X86_FRAME} ${x86_t}/framet.lisp)
    xspe_eval_test(x86_frame ${x86_frame_in})
    xspe_lower_run(lower_x86_frame x86_frame NO_ECL ${x86_frame_in})
    # the private leaves of that module run in the interpreter: nothing the caller sees depends on their frame
    xspe_eval_test(x86_framerun ${x86_frame_in} ${x86_t}/framerun.lisp)
        # the x87 forms (x87forms.lisp) against this machine's own x87 (an x86 host only): i386_x87diff's cases
        # (tests/isa/x86/ia32/x87diff.c, the same seed), written in this package, through x86-step
        if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(amd64|AMD64|x86_64)$")
            set(x86_x87_cases ${CMAKE_CURRENT_BINARY_DIR}/x86/x87cases.lisp)
            add_test(NAME x86_x87diff_cases
                COMMAND ${CMAKE_COMMAND} -DCC=${CMAKE_C_COMPILER} -DSRC=${x86_t}/ia32/x87diff.c
                    "-DARGS=12;7;isa.x86" -DOUT=${x86_x87_cases} -P ${PROJECT_SOURCE_DIR}/tests/core/fltcases.cmake)
        set_tests_properties(x86_x87diff_cases PROPERTIES FIXTURES_SETUP x86_x87_cases)
        xspe_eval_test(x86_x87diff ${XSPE_CORE} ${XSPE_X86} ${x86_x87_cases} ${x86_t}/x87case.lisp ${x86_t}/x87diff.lisp)
        set_tests_properties(x86_x87diff PROPERTIES FIXTURES_REQUIRED x86_x87_cases)
    endif()
endif()

# the host maps of a 32-bit CPU host (src/core/mem.lisp, HOST-EA) on an x86-64 guest's stores and
# loads: flat, the generic {4:28}, an XOR, {4:28} with mem-alias-check (stops at the alias), and a
# machine's own map (DEFMEM-HOST-MAP) over {4:28}
foreach(m flat r4o28 xor hook)
    # the ISA's package first: a machine's map names its state type
    xspe_eval_test(x86_hostmap_${m} ${XSPE_CORE} ${PROJECT_SOURCE_DIR}/src/isa/x86/package.lisp ${x86_t}/map-${m}.lisp
        ${XSPE_X86} ${x86_t}/hostmap.lisp)
endforeach()
xspe_eval_test(x86_hostmap_alias EXPECT_NONZERO ${XSPE_CORE} ${PROJECT_SOURCE_DIR}/src/isa/x86/package.lisp ${x86_t}/map-alias.lisp
    ${XSPE_X86} ${x86_t}/hostmap.lisp)

# the masked loads and stores (VMASKMOV.sdm, VPMASKMOV.sdm) on a memory whose page at #x30000 is not mapped
# (map-pages.lisp): an element whose mask bit is 0 touches no memory; the last load reaches the page and stops
xspe_eval_test(x86_maskmov EXPECT_NONZERO ${XSPE_CORE} ${PROJECT_SOURCE_DIR}/src/isa/x86/package.lisp ${x86_t}/map-pages.lisp
    ${XSPE_X86} ${x86_t}/maskmov.lisp)

# IA-32 (32-bit mode of src/isa/x86, ia32/)
include(${x86_t}/ia32/tests.cmake)
