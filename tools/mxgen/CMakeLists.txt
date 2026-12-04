# SPDX-License-Identifier: GPL-3.0-or-later
# mxgen: NVIDIA's class headers (open-gpu-doc) -> src/isa/maxwell/gen/methods.lisp (committed).
# Built only with -DXSPE_REGEN=ON, where cmake/deps.cmake provides open-gpu-doc. The target maxwell_gen rewrites
# the file; the test maxwell_regen checks it.
add_executable(mxgen mxgen.c)
target_compile_options(mxgen PRIVATE -std=c99 -Wall -Wextra)

file(READ ${PROJECT_SOURCE_DIR}/cpmfile.json xspe_cpm_json)
string(JSON XSPE_OPEN_GPU_DOC_VERSION GET "${xspe_cpm_json}" open-gpu-doc version)
# the classes of the Switch's GPU (GM20B) that a channel binds, as ENGINE=HEADER
set(XSPE_MXGEN_ARGS --root ${XSPE_OPEN_GPU_DOC_DIR} --version ${XSPE_OPEN_GPU_DOC_VERSION}
    3d=classes/3d/clb197.h compute=classes/compute/clb1c0.h i2m=classes/inline-to-memory/cla140.h
    2d=classes/twod/cl902d.h dma=classes/dma-copy/clb0b5.h CACHE INTERNAL "")
add_custom_target(maxwell_gen
    COMMAND mxgen -o ${PROJECT_SOURCE_DIR}/src/isa/maxwell/gen/methods.lisp ${XSPE_MXGEN_ARGS}
    COMMENT "Regenerating src/isa/maxwell/gen/methods.lisp from open-gpu-doc ${XSPE_OPEN_GPU_DOC_VERSION}"
    VERBATIM)
