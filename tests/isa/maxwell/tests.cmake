# SPDX-License-Identifier: GPL-3.0-or-later
# The Switch's GPU as its host sees it (src/isa/maxwell): the channels' puller on
# hand-built pushbuffers, with the cases and values of ScarletNX's gpu_park.c,
# and the GPU's address space; the engines and the macro unit on hand-built
# pushbuffers, against the output of ScarletNX's own engines on the same words
# (ctil --eval, golden output).
set(maxwell_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(maxwell_puller ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/puller.lisp)
xspe_eval_test(maxwell_engines ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/engines.lisp)
# the block linear layout (src/isa/maxwell/gob.lisp): a GOB's offsets and random surfaces' bytes, against the lines
# blref.c prints from ScarletNX's block linear code (with XSPE_REGEN and a checkout, as the *_regen tests are)
xspe_eval_test(maxwell_blocklinear ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/blocklin.lisp)
# ... and lowered to C, with the same lines (its golden file maxwell_blocklinear's lines but the last)
xspe_lower_test(maxwell_gob ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/bllow.lisp)
if(XSPE_REGEN AND XSPE_SCARLETNX_DIR)
    add_test(NAME maxwell_blocklinear_scarletnx
        COMMAND ${CMAKE_COMMAND} ${XSPE_CC_ARG} -DSRC=${maxwell_t}/blref.c -DSCARLETNX=${XSPE_SCARLETNX_DIR}
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/blref -DGOLDEN=${XSPE_GOLDEN_DIR}/maxwell_blocklinear.out
            -P ${maxwell_t}/blref.cmake)
    set_tests_properties(maxwell_blocklinear_scarletnx PROPERTIES PASS_REGULAR_EXPRESSION "PASS")
endif()
# the formats (src/isa/maxwell/format.lisp, gen/formats.lisp): each format's block, against the sizes ScarletNX's
# renderer gives the same codes
xspe_eval_test(maxwell_formats ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/fmts.lisp)
# the colour and depth target formats as texel formats (format.lisp, DEFINE-MX-SURFACE-FORMATS): their words from the
# header's names, the Vulkan format of each under the specification's limits, and whether ScarletNX's renderer takes a
# Vulkan format with the same bytes for the same code
xspe_eval_test(maxwell_rtvk ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${XSPE_SPIRV} ${XSPE_VK_PINNED}
    ${maxwell_t}/rtvk.lisp)
# the registers a channel starts from (m3d.lisp, mx-3d-reset); rsref.c prints ScarletNX's reset_3d the same way
# (maxwell_reset_scarletnx.out, with a checkout): the two differ only in the colour write words
xspe_eval_test(maxwell_reset ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/reset.lisp)
if(XSPE_REGEN AND XSPE_SCARLETNX_DIR)
    add_test(NAME maxwell_reset_scarletnx
        COMMAND ${CMAKE_COMMAND} ${XSPE_CC_ARG} -DSRC=${maxwell_t}/rsref.c -DSCARLETNX=${XSPE_SCARLETNX_DIR}
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/rsref -DGOLDEN=${XSPE_GOLDEN_DIR}/maxwell_reset_scarletnx.out
            -P ${maxwell_t}/rsref.cmake)
    set_tests_properties(maxwell_reset_scarletnx PROPERTIES PASS_REGULAR_EXPRESSION "PASS")
endif()
# the 3D engine's draws and clears (draw.lisp): the abstract state of each event, from hand-built pushbuffers;
# dsref.c prints ScarletNX's draw state for the same register words (with a checkout), which must be the first
# state of maxwell_draw3d.out but its "x" lines
xspe_eval_test(maxwell_draw3d ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/draw3d.lisp)
if(XSPE_REGEN AND XSPE_SCARLETNX_DIR)
    add_test(NAME maxwell_draw3d_scarletnx
        COMMAND ${CMAKE_COMMAND} ${XSPE_CC_ARG} -DSRC=${maxwell_t}/dsref.c -DLISP=${maxwell_t}/draw3d.lisp
            -DSCARLETNX=${XSPE_SCARLETNX_DIR} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/dsref
            -DGOLDEN=${XSPE_GOLDEN_DIR}/maxwell_draw3d.out -P ${maxwell_t}/dsref.cmake)
    set_tests_properties(maxwell_draw3d_scarletnx PROPERTIES PASS_REGULAR_EXPRESSION "PASS")
endif()
# the 2D engine's blit (blit.lisp): seven blits (pitch and block linear, a 2D array's layer, a 3D slice, scaled with
# the corner origin and a cut rectangle, float conversions), then what is not done; f2ref.c runs ScarletNX's
# fermi2d.c with its CPU reference fermi2d_ref.c as the renderer on the same words (with a checkout), which must give
# the lines of maxwell_blit2d.out before "kit:"
xspe_eval_test(maxwell_blit2d ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/blit2d.lisp)
if(XSPE_REGEN AND XSPE_SCARLETNX_DIR)
    add_test(NAME maxwell_blit2d_scarletnx
        COMMAND ${CMAKE_COMMAND} ${XSPE_CC_ARG} -DSRC=${maxwell_t}/f2ref.c -DLISP=${maxwell_t}/blit2d.lisp
            -DSCARLETNX=${XSPE_SCARLETNX_DIR} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/f2ref
            -DGOLDEN=${XSPE_GOLDEN_DIR}/maxwell_blit2d.out -P ${maxwell_t}/f2ref.cmake)
    set_tests_properties(maxwell_blit2d_scarletnx PROPERTIES PASS_REGULAR_EXPRESSION "PASS")
endif()
# the compute launch (compute.lisp, gen/qmd.lisp): a QMD and the registers, the launch as an event; cxref.c runs
# ScarletNX's mx_dispatch_state on the same words (with a checkout), which must give the lines of maxwell_launch.out
# before "kit:"
xspe_eval_test(maxwell_launch ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/launch.lisp)
if(XSPE_REGEN AND XSPE_SCARLETNX_DIR)
    add_test(NAME maxwell_launch_scarletnx
        COMMAND ${CMAKE_COMMAND} ${XSPE_CC_ARG} -DSRC=${maxwell_t}/cxref.c -DLISP=${maxwell_t}/launch.lisp
            -DSCARLETNX=${XSPE_SCARLETNX_DIR} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/cxref
            -DGOLDEN=${XSPE_GOLDEN_DIR}/maxwell_launch.out -P ${maxwell_t}/cxref.cmake)
    set_tests_properties(maxwell_launch_scarletnx PROPERTIES PASS_REGULAR_EXPRESSION "PASS")
endif()
# block linear operands (upload.lisp, dma.lisp): an upload to a 2D array's slice, copies pitch to block linear and
# back with the remap, block linear to a 3D surface, one line through a block linear PTE kind and back; bxref.c runs
# ScarletNX's inline-to-memory engine (gpu.c) and the decode of a copy (dma.c) with its CPU reference dma_ref.c on
# the same words (with a checkout), which must give the lines of maxwell_blcopy.out before "kit:"
xspe_eval_test(maxwell_blcopy ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MME} ${XSPE_MAXWELL} ${maxwell_t}/blcopy.lisp)
if(XSPE_REGEN AND XSPE_SCARLETNX_DIR)
    add_test(NAME maxwell_blcopy_scarletnx
        COMMAND ${CMAKE_COMMAND} ${XSPE_CC_ARG} -DSRC=${maxwell_t}/bxref.c -DLISP=${maxwell_t}/blcopy.lisp
            -DSCARLETNX=${XSPE_SCARLETNX_DIR} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/bxref
            -DGOLDEN=${XSPE_GOLDEN_DIR}/maxwell_blcopy.out -P ${maxwell_t}/bxref.cmake)
    set_tests_properties(maxwell_blcopy_scarletnx PROPERTIES PASS_REGULAR_EXPRESSION "PASS")
endif()
# the committed class tables (src/isa/maxwell/gen/methods.lisp), formats (gen/formats.lisp) and QMD fields
# (gen/qmd.lisp) against a fresh
# run of tools/mxgen on the pinned open-gpu-doc (XSPE_REGEN)
if(XSPE_REGEN AND TARGET mxgen)
    add_test(NAME maxwell_regen
        COMMAND ${CMAKE_COMMAND} "-DCMD=$<TARGET_FILE:mxgen>;-o;@OUT@;${XSPE_MXGEN_ARGS}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/mxgen/methods.lisp
            -DREF=${PROJECT_SOURCE_DIR}/src/isa/maxwell/gen/methods.lisp
            -P ${PROJECT_SOURCE_DIR}/tests/regenfile.cmake)
    add_test(NAME maxwell_formats_regen
        COMMAND ${CMAKE_COMMAND} "-DCMD=$<TARGET_FILE:mxgen>;--formats;-o;@OUT@;${XSPE_MXGEN_FORMAT_ARGS}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/mxgen-formats/formats.lisp
            -DREF=${PROJECT_SOURCE_DIR}/src/isa/maxwell/gen/formats.lisp
            -P ${PROJECT_SOURCE_DIR}/tests/regenfile.cmake)
    add_test(NAME maxwell_qmd_regen
        COMMAND ${CMAKE_COMMAND} "-DCMD=$<TARGET_FILE:mxgen>;--qmd;-o;@OUT@;${XSPE_MXGEN_QMD_ARGS}"
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/mxgen-qmd/qmd.lisp
            -DREF=${PROJECT_SOURCE_DIR}/src/isa/maxwell/gen/qmd.lisp
            -P ${PROJECT_SOURCE_DIR}/tests/regenfile.cmake)
endif()
