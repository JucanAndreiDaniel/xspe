# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's loader (src/sys/horizon): an NRO, and an ExeFS of an NPDM and two
# NSOs, made from this directory's assembly (mkfix.cmake: llvm-mc, ld.lld,
# nxpack.c), loaded, relocated and run by the A64 interpreter to their SVC.
# Without llvm-mc or ld.lld the tests are not added.
set(hz_t ${CMAKE_CURRENT_LIST_DIR})
find_program(XSPE_LLVM_MC llvm-mc)
find_program(XSPE_LD_LLD ld.lld)
if(XSPE_LLVM_MC AND XSPE_LD_LLD)
    set(hz_out ${CMAKE_CURRENT_BINARY_DIR}/horizon)
    add_test(NAME horizon_fixtures
        COMMAND ${CMAKE_COMMAND} -DMC=${XSPE_LLVM_MC} -DLD=${XSPE_LD_LLD} -DCC=${CMAKE_C_COMPILER}
            -DSRC=${hz_t} -DOUT=${hz_out} -P ${hz_t}/mkfix.cmake)
    set_tests_properties(horizon_fixtures PROPERTIES FIXTURES_SETUP horizon_fix)
    set(hz_files ${XSPE_CORE} ${XSPE_LIB} ${XSPE_A64})
    set(XSPE_LISP_SAVED ${XSPE_LISP})
    set(XSPE_LISP)
    include(${PROJECT_SOURCE_DIR}/src/sys/horizon/files.cmake)
    set(hz_area ${XSPE_LISP})
    set(XSPE_LISP ${XSPE_LISP_SAVED})
    xspe_eval_test(horizon_load ${hz_files} ${hz_area} ${hz_out}/paths.lisp ${hz_t}/load.lisp)
    set_tests_properties(horizon_load PROPERTIES FIXTURES_REQUIRED horizon_fix)
endif()
# In a build of the Switch (XSPE_MACHINE=nx): the emulator binary loads the
# NRO and the ExeFS, relocates them and runs them to their SVC
if(XSPE_LLVM_MC AND XSPE_LD_LLD AND TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "nx")
    foreach(p hello.nro exefs)
        string(REPLACE "." "_" pn ${p})
        add_test(NAME kit_nx_${pn} COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu ${hz_out}/${p})
        set_tests_properties(kit_nx_${pn} PROPERTIES FIXTURES_REQUIRED horizon_fix
            PASS_REGULAR_EXPRESSION "0 unresolved, 0 unknown\nnx: svc #07 ExitProcess at [0-9A-F]+: no kernel yet")
    endforeach()
endif()
# The SVC table the build generates from ScarletNX's hos.svc (cmake/horizon.cmake), when XSPE_SCARLETNX_DIR is set
if(XSPE_SVC_LISP)
    set(XSPE_LISP_SAVED ${XSPE_LISP})
    set(XSPE_LISP)
    include(${PROJECT_SOURCE_DIR}/src/sys/horizon/files.cmake)
    set(hz_area_svc ${XSPE_LISP})
    set(XSPE_LISP ${XSPE_LISP_SAVED})
    xspe_eval_test(horizon_svc ${XSPE_CORE} ${XSPE_LIB} ${XSPE_A64} ${hz_area_svc} ${hz_t}/svc.lisp)
endif()
