# SPDX-License-Identifier: GPL-3.0-or-later
string(TOUPPER ${LPS3_PREFIX} LPS3_ENV_PREFIX)

# Golden tests: what ctil prints against checked-in files (tests/goldcmp.cmake).
# -DLPS3_ACCEPT=ON makes them write the files instead (then
# ctest -L golden; see docs/tests.md). The golden files hold the output of
# the default build selection (src/files.cmake); a build that selects other
# models points LPS3_GOLDEN_DIR at its own directory and accepts there.
option(LPS3_ACCEPT "golden tests write their golden files instead of comparing" OFF)
set(LPS3_GOLDEN_DIR ${CMAKE_CURRENT_SOURCE_DIR}/golden CACHE PATH "the golden files of the lps3_eval_test / lps3_lower_test tests")
set(lps3_golden_args -DACCEPT=${LPS3_ACCEPT} -DSRC=${PROJECT_SOURCE_DIR} -DBIN=${PROJECT_BINARY_DIR})
file(MAKE_DIRECTORY ${PROJECT_BINARY_DIR}/tests/golden)

# The ECL oracle (off by default): every lps3_eval_test and lps3_lower_test
# also runs as <name>_ecl, the same files loaded in ECL, which must print the
# same; plus the tests that only exist in ECL (loader_disc, the autotests).
# ECL is the reference Common Lisp: where it and ctil differ, ctil is wrong.
option(LPS3_ECL_ORACLE "also cross-check ctil against ECL (*_ecl tests, loader_disc, auto_*)" OFF)
if(LPS3_ECL_ORACLE)
    find_program(LPS3_ECL ecl)
    if(NOT LPS3_ECL)
        message(FATAL_ERROR "LPS3_ECL_ORACLE=ON needs ecl (LPS3_ECL)")
    endif()
endif()

# ctil_golden(name mode expected input...): ctil MODE over the inputs, its
# output and exit status against EXPECTED (ctil's own reader, evaluator and
# rejection tests, whose golden files sit beside their inputs).
function(ctil_golden name mode expected)
    add_test(NAME ${name}
        COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> "-DMODE=${mode}" "-DINPUT=${ARGN}"
            -DEXPECTED=${expected} ${lps3_golden_args} -P ${lps3_tests}/golden.cmake)
    set_tests_properties(${name} PROPERTIES LABELS golden)
endfunction()
set(lps3_tests ${CMAKE_CURRENT_SOURCE_DIR})

# ctil's reader and evaluator: what they accept (small programs and their
# output) and what they reject (the error and exit status).
foreach(t basic)
    ctil_golden(reader_${t} --read ${lps3_tests}/reader/${t}.out ${lps3_tests}/reader/${t}.lisp)
endforeach()
file(GLOB reader_rejects RELATIVE ${lps3_tests}/reader ${lps3_tests}/reader/err_*.lisp)
foreach(f ${reader_rejects})
    get_filename_component(t ${f} NAME_WE)
    ctil_golden(reader_${t} --read ${lps3_tests}/reader/${t}.out ${lps3_tests}/reader/${f})
endforeach()
foreach(t basic package)
    ctil_golden(eval_${t} --eval ${lps3_tests}/eval/${t}.out ${lps3_tests}/eval/${t}.lisp)
    if(LPS3_ECL_ORACLE)
        add_test(NAME eval_${t}_ecl
            COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DECL=${LPS3_ECL}
                -DINPUT=${lps3_tests}/eval/${t}.lisp -P ${lps3_tests}/eclcmp.cmake)
        set_tests_properties(eval_${t}_ecl PROPERTIES LABELS oracle)
    endif()
endforeach()
file(GLOB eval_rejects RELATIVE ${lps3_tests}/eval ${lps3_tests}/eval/err_*.lisp)
foreach(f ${eval_rejects})
    get_filename_component(t ${f} NAME_WE)
    ctil_golden(eval_${t} --eval ${lps3_tests}/eval/${t}.out ${lps3_tests}/eval/${f})
endforeach()

# Machine-description files: ctil --eval against tests/golden/<name>.out,
# and against ECL under LPS3_ECL_ORACLE (<name>_ecl).
#
# Tests that run the recompiler's machine code (rec_diff, rec_bench,
# rec_disc) take the build's own x86 selection, LPS3_X86_BUILD: its cost
# model and the building CPU's features, so they run the code the kit runs.
# Every other test pins the selection the golden files were made with: the
# znver4 cost model and a CPU with every feature (src/isa/x86/hostall.lisp),
# so that printed plans and costs do not change with the machine.
include(${PROJECT_SOURCE_DIR}/src/files.cmake)
set(LPS3_X86_BUILD ${LPS3_X86})
set(LPS3_COST_CPU znver4)
set(LPS3_HOST_CPU_LISP ${PROJECT_SOURCE_DIR}/src/isa/x86/hostall.lisp)
include(${PROJECT_SOURCE_DIR}/src/files.cmake)
function(lps3_eval_test name)
    ctil_golden(${name} --eval ${LPS3_GOLDEN_DIR}/${name}.out ${ARGN})
    if(LPS3_ECL_ORACLE)
        add_test(NAME ${name}_ecl
            COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DECL=${LPS3_ECL}
                "-DINPUT=${ARGN}" -P ${lps3_tests}/eclcmp.cmake)
        set_tests_properties(${name}_ecl PROPERTIES LABELS oracle)
    endif()
endfunction()
lps3_eval_test(core_isa ${LPS3_CORE} ${lps3_tests}/core/isa.lisp)
lps3_eval_test(core_vecmem ${LPS3_CORE} ${lps3_tests}/core/vecmem.lisp)

# Lowering: ctil --emit, compiled and run with the unix resolute, against
# tests/golden/lower_<name>.out, and against ECL under LPS3_ECL_ORACLE
# (lower_<name>_ecl). lps3_lower_run(test golden-name files...) is the
# general form, for tests named otherwise.
function(lps3_lower_run test name)
    set(args -DCTIL=$<TARGET_FILE:ctil> -DPREFIX=${LPS3_PREFIX} "${LPS3_CC_ARG}"
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/lower)
    add_test(NAME ${test}
        COMMAND ${CMAKE_COMMAND} ${args} "-DINPUT=${ARGN}" -DNAME=${name} -DEXPECTED=${LPS3_GOLDEN_DIR}/${test}.out
            ${lps3_golden_args} -P ${lps3_tests}/lowcmp.cmake)
    set_tests_properties(${test} PROPERTIES LABELS golden)
    if(LPS3_ECL_ORACLE)
        add_test(NAME ${test}_ecl
            COMMAND ${CMAKE_COMMAND} ${args} "-DINPUT=${ARGN}" -DNAME=${name}_ecl -DECL=${LPS3_ECL} -P ${lps3_tests}/lowcmp.cmake)
        set_tests_properties(${test}_ecl PROPERTIES LABELS oracle)
    endif()
endfunction()
function(lps3_lower_test name)
    lps3_lower_run(lower_${name} ${name} ${ARGN})
endfunction()

# Lowering rejections: programs ctil must refuse to lower, each with the
# error and exit status it gives (tests/reject/<name>.out).
file(GLOB lower_rejects RELATIVE ${lps3_tests}/reject ${lps3_tests}/reject/*.lisp)
file(MAKE_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/reject)
foreach(f ${lower_rejects})
    get_filename_component(t ${f} NAME_WE)
    ctil_golden(reject_${t} "--emit ${CMAKE_CURRENT_BINARY_DIR}/reject/${t}.c"
        ${lps3_tests}/reject/${t}.out ${LPS3_CORE} ${lps3_tests}/reject/${f})
endforeach()

# Each description area adds its own tests in tests/<area>/tests.cmake, using
# lps3_eval_test(name files...) with ${LPS3_CORE} or ${LPS3_LISP} first.
# Every ISA's tests run, whatever role the build gives it (LPS3_ISAS).
set(lps3_test_areas)
foreach(isa ${LPS3_ISAS})
    list(APPEND lps3_test_areas isa/${isa})
endforeach()
# the presenter's tests where the build has it (src/files.cmake,
# LPS3_MACHINE_PRESENTER); a machine's own tests (tests/sys/<machine>/...)
# check LPS3_MACHINE themselves
if(LPS3_PRESENT)
    set(lps3_present_tests present)
else()
    set(lps3_present_tests)
endif()
# the PS3's own (its areas are in the build only when it is the machine)
if(LPS3_MACHINE STREQUAL "ps3")
    set(lps3_ps3_tests sys/ps3/lv2 sys/ps3/loader)
    set(lps3_ps3_late_tests sys/ps3/auto)
else()
    set(lps3_ps3_tests)
    set(lps3_ps3_late_tests)
endif()
foreach(area ${lps3_test_areas} ${lps3_present_tests} ${lps3_ps3_tests} isel rec ${lps3_ps3_late_tests} sys/ps1 sys/ps2)
    if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/${area}/tests.cmake)
        include(${CMAKE_CURRENT_SOURCE_DIR}/${area}/tests.cmake)
    endif()
endforeach()

lps3_lower_test(basic ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/basic.lisp)
lps3_lower_test(toy ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/toy.lisp)
lps3_lower_test(vec ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/vec.lisp)

# Everything at once (the packages keep the areas apart).
if(LPS3_MACHINE STREQUAL "ps3")       # all.lisp names the PS3's packages
    lps3_eval_test(all_areas ${LPS3_LISP} ${CMAKE_CURRENT_SOURCE_DIR}/all.lisp)
endif()
lps3_lower_test(spu ${LPS3_CORE} ${LPS3_SPU} ${CMAKE_CURRENT_SOURCE_DIR}/lower/spu.lisp)
lps3_lower_test(ppu ${LPS3_CORE} ${LPS3_PPC} ${CMAKE_CURRENT_SOURCE_DIR}/lower/ppu.lisp)
lps3_lower_test(rsx ${LPS3_CORE} ${LPS3_RSX} ${CMAKE_CURRENT_SOURCE_DIR}/lower/rsx.lisp)
lps3_lower_test(texfmt ${LPS3_CORE} ${LPS3_RSX} ${LPS3_VK} ${CMAKE_CURRENT_SOURCE_DIR}/lower/texfmt.lisp)
lps3_lower_test(bytes ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/bytes.lisp)
lps3_lower_test(case ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/case.lisp)
lps3_lower_test(recurse ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/recurse.lisp)
lps3_lower_test(condmod ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/condmod.lisp)
lps3_lower_test(wideconst ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/wideconst.lisp)
# ASH of negative values by run-time counts; one whose result needs more
# than 128 bits must still trap
lps3_lower_test(ashneg ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/ashneg.lisp)
lps3_lower_run(lower_ashovf ashovf ${LPS3_CORE} ${CMAKE_CURRENT_SOURCE_DIR}/lower/ashovf.lisp)
set_tests_properties(lower_ashovf PROPERTIES PASS_REGULAR_EXPRESSION "integer overflow")
# the PS3 machine's lowered tests (its areas are in the build only when it is the machine)
if(LPS3_MACHINE STREQUAL "ps3")
lps3_lower_test(loader ${LPS3_CORE} ${LPS3_LIB} ${LPS3_PPC} ${LPS3_RSX} ${LPS3_LV2} ${LPS3_LOADER} ${CMAKE_CURRENT_SOURCE_DIR}/lower/loader.lisp)
# the HLE's host interfaces in the unix resolute: real files below a sandbox root
lps3_lower_test(hle ${LPS3_CORE} ${LPS3_LIB} ${LPS3_PPC} ${LPS3_RSX} ${LPS3_LV2} ${CMAKE_CURRENT_SOURCE_DIR}/lower/hle.lisp)
set_tests_properties(lower_hle PROPERTIES ENVIRONMENT "${LPS3_ENV_PREFIX}_FS_ROOT=${CMAKE_CURRENT_BINARY_DIR}/lower/hlefs")
if(LPS3_ECL_ORACLE)
    set_tests_properties(lower_hle_ecl PROPERTIES ENVIRONMENT "${LPS3_ENV_PREFIX}_FS_ROOT=${CMAKE_CURRENT_BINARY_DIR}/lower/hlefs_ecl")
endif()
lps3_lower_test(sched ${LPS3_CORE} ${LPS3_LIB} ${LPS3_PPC} ${LPS3_RSX} ${LPS3_LV2} ${CMAKE_CURRENT_SOURCE_DIR}/sys/ps3/lv2/schedprg.lisp
    ${CMAKE_CURRENT_SOURCE_DIR}/lower/sched.lisp)
lps3_lower_test(gcm ${LPS3_CORE} ${LPS3_LIB} ${LPS3_PPC} ${LPS3_RSX} ${LPS3_LV2} ${CMAKE_CURRENT_SOURCE_DIR}/lower/gcm.lisp)
endif()
