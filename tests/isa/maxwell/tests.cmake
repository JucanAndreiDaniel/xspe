# SPDX-License-Identifier: GPL-3.0-or-later
# The Switch's GPU as its host sees it (src/isa/maxwell): the channels' puller on
# hand-built pushbuffers, with the cases and values of ScarletNX's gpu_park.c,
# and the GPU's address space; the engines and the macro unit on hand-built
# pushbuffers, against the output of ScarletNX's own engines on the same words
# (ctil --eval, golden output).
set(maxwell_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(maxwell_puller ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/puller.lisp)
xspe_eval_test(maxwell_engines ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/engines.lisp)
# the committed class tables (src/isa/maxwell/gen/methods.lisp) against a fresh run of tools/mxgen on the pinned
# open-gpu-doc (XSPE_REGEN)
if(XSPE_REGEN AND TARGET mxgen)
    add_test(NAME maxwell_regen
        COMMAND ${CMAKE_COMMAND} "-DCMD=$<TARGET_FILE:mxgen>;-o;@OUT@;${XSPE_MXGEN_ARGS}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/mxgen/methods.lisp
            -DREF=${PROJECT_SOURCE_DIR}/src/isa/maxwell/gen/methods.lisp
            -P ${PROJECT_SOURCE_DIR}/tests/regenfile.cmake)
endif()
