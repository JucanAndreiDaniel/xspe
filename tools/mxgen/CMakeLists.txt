# SPDX-License-Identifier: GPL-3.0-or-later
# mxgen: NVIDIA's class headers (open-gpu-doc) -> src/isa/maxwell/gen/methods.lisp, formats.lisp and qmd.lisp
# (committed). Built only with -DXSPE_REGEN=ON, where cmake/deps.cmake provides open-gpu-doc. The target maxwell_gen
# rewrites the files; the tests maxwell_regen, maxwell_formats_regen and maxwell_qmd_regen check them.
add_executable(mxgen mxgen.c)
target_compile_options(mxgen PRIVATE -std=c99 -Wall -Wextra)

file(READ ${PROJECT_SOURCE_DIR}/cpmfile.json xspe_cpm_json)
string(JSON XSPE_OPEN_GPU_DOC_VERSION GET "${xspe_cpm_json}" open-gpu-doc version)
# the classes of the Switch's GPU (GM20B) that a channel binds, as ENGINE=HEADER
set(XSPE_MXGEN_ARGS --root ${XSPE_OPEN_GPU_DOC_DIR} --version ${XSPE_OPEN_GPU_DOC_VERSION}
    3d=classes/3d/clb197.h compute=classes/compute/clb1c0.h i2m=classes/inline-to-memory/cla140.h
    2d=classes/twod/cl902d.h dma=classes/dma-copy/clb0b5.h CACHE INTERNAL "")
# the formats: a texture header's components, a colour target's and the depth target's formats, as
# KIND=HEADER:PREFIX
set(XSPE_MXGEN_FORMAT_ARGS --root ${XSPE_OPEN_GPU_DOC_DIR} --version ${XSPE_OPEN_GPU_DOC_VERSION}
    texture=classes/3d/clb197tex.h:NVB197_TEXHEAD_BL_COMPONENTS_SIZES_
    color=classes/3d/clb197.h:NVB197_SET_COLOR_TARGET_FORMAT_V_ zeta=classes/3d/clb197.h:NVB197_SET_ZT_FORMAT_V_
    CACHE INTERNAL "")
# the launch descriptor of the compute class (MAXWELL_COMPUTE_B launches QMD version 1.7, as ScarletNX's
# kepler_compute_regs.h reads it), as ENGINE=HEADER:PREFIX
set(XSPE_MXGEN_QMD_ARGS --root ${XSPE_OPEN_GPU_DOC_DIR} --version ${XSPE_OPEN_GPU_DOC_VERSION}
    compute=classes/compute/clb1c0qmd.h:NVB1C0_QMDV01_07_ CACHE INTERNAL "")
add_custom_target(maxwell_gen
    COMMAND mxgen -o ${PROJECT_SOURCE_DIR}/src/isa/maxwell/gen/methods.lisp ${XSPE_MXGEN_ARGS}
    COMMAND mxgen --formats -o ${PROJECT_SOURCE_DIR}/src/isa/maxwell/gen/formats.lisp ${XSPE_MXGEN_FORMAT_ARGS}
    COMMAND mxgen --qmd -o ${PROJECT_SOURCE_DIR}/src/isa/maxwell/gen/qmd.lisp ${XSPE_MXGEN_QMD_ARGS}
    COMMENT "Regenerating src/isa/maxwell/gen/*.lisp from open-gpu-doc ${XSPE_OPEN_GPU_DOC_VERSION}"
    VERBATIM)
