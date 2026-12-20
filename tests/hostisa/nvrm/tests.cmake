# SPDX-License-Identifier: GPL-3.0-or-later
set(nvrm_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(nvrm_kmd ${XSPE_CORE} ${XSPE_HOSTISA_NVRM} ${nvrm_t}/kmd.lisp)
add_test(NAME nvrm_kmd_layout
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches} -DCTIL_OPTS=@${xspe_ctil_optdir}/nvrm_kmd_layout.rsp ${XSPE_CC_ARG}
        "-DINPUT=${XSPE_CORE};${XSPE_HOSTISA_NVRM};${nvrm_t}/kmdlayout.lisp"
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/nvrm_kmd_layout -P ${nvrm_t}/kmdlayout.cmake)
add_test(NAME nvrm_probe
    COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches} -DCTIL_OPTS=@${xspe_ctil_optdir}/nvrm_probe.rsp ${XSPE_CC_ARG} -DPREFIX=${XSPE_PREFIX}
        -DRT=${PROJECT_SOURCE_DIR}/tools/ctil/resolute
        "-DINPUT=${XSPE_CORE};${XSPE_HOSTISA_NVRM};${nvrm_t}/probe.lisp"
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/nvrm_probe -P ${nvrm_t}/probe.cmake)
set_tests_properties(nvrm_probe PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " RUN_SERIAL TRUE)
