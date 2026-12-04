# SPDX-License-Identifier: GPL-3.0-or-later
# A64 (docs/a64-from-sail.md): the instruction groups on words
# llvm-mc encoded, and a program evaluated and lowered to C.
set(a64_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(a64_sem ${XSPE_CORE} ${XSPE_A64} ${a64_t}/sem.lisp)
xspe_eval_test(a64_prog ${XSPE_CORE} ${XSPE_A64} ${a64_t}/prog.lisp ${a64_t}/run.lisp)
xspe_lower_test(a64 ${XSPE_CORE} ${XSPE_A64} ${a64_t}/prog.lisp)
# the loads and stores, the exclusives, the ordered accesses, SVC and BRK
xspe_eval_test(a64_ldst ${XSPE_CORE} ${XSPE_A64} ${a64_t}/ldst.lisp)
# the store-exclusives as host compare-and-swaps (the a64-cas switch,
# XSPE_THREADS_HOST): with one thread, the same results, evaluated and lowered
ctil_golden(a64_ldst_cas --eval ${XSPE_GOLDEN_DIR}/a64_ldst.out
    ${XSPE_CORE} ${xspe_tests}/core/casmode.lisp ${XSPE_A64} ${a64_t}/ldst.lisp)
add_test(NAME lower_a64_cas
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> -DPREFIX=${XSPE_PREFIX} ${XSPE_CC_ARG}
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute -DOUT=${CMAKE_CURRENT_BINARY_DIR}/lower
        "-DINPUT=${XSPE_CORE};${xspe_tests}/core/casmode.lisp;${XSPE_A64};${a64_t}/prog.lisp"
        -DNAME=a64_cas -DEXPECTED=${XSPE_GOLDEN_DIR}/lower_a64.out ${xspe_golden_args} -P ${xspe_tests}/lowcmp.cmake)
set_tests_properties(lower_a64_cas PROPERTIES LABELS golden)
# the system instructions at EL0: MRS, MSR, DC ZVA, hints and barriers
xspe_eval_test(a64_sys ${XSPE_CORE} ${XSPE_A64} ${a64_t}/sys.lisp)
# the groups against qemu-aarch64 -cpu cortex-a57 (qemu/qemu.cmake): skipped without qemu-aarch64
find_program(XSPE_QEMU_AARCH64 qemu-aarch64)
find_program(XSPE_LLVM_OBJCOPY llvm-objcopy)
find_program(XSPE_LLVM_MC llvm-mc)
find_program(XSPE_LD_LLD ld.lld)
if(XSPE_LLVM_MC AND XSPE_LD_LLD AND XSPE_LLVM_OBJCOPY)
    set(a64_qemu_lisp ${XSPE_CORE} ${XSPE_LIB} ${XSPE_A64})
    string(REPLACE ";" "\;" a64_qemu_lisp "${a64_qemu_lisp}")
    add_test(NAME a64_qemu
        COMMAND ${CMAKE_COMMAND} "-DQEMU=${XSPE_QEMU_AARCH64}" -DMC=${XSPE_LLVM_MC} -DLD=${XSPE_LD_LLD}
            -DOBJCOPY=${XSPE_LLVM_OBJCOPY} -DCTIL=$<TARGET_FILE:ctil> "-DLISP=${a64_qemu_lisp}"
            -DSRC=${a64_t}/qemu -DOUT=${CMAKE_CURRENT_BINARY_DIR}/a64_qemu -P ${a64_t}/qemu/qemu.cmake)
    set_tests_properties(a64_qemu PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: ")
endif()
