# SPDX-License-Identifier: GPL-3.0-or-later
# spvgen: the SPIR-V grammar (SPIRV-Headers JSON) -> src/isa/spirv/gen/*.lisp.
# Built only with -DXSPE_REGEN=ON, where cmake/deps.cmake provides the grammar.
add_executable(spvgen spvgen.c)
target_compile_options(spvgen PRIVATE -Wall -Wextra)

file(READ ${PROJECT_SOURCE_DIR}/cpmfile.json xspe_cpm_json)
string(JSON XSPE_SPIRV_HEADERS_VERSION GET "${xspe_cpm_json}" spirv-headers version)
get_filename_component(xspe_spirv_dir ${XSPE_SPIRV_GRAMMAR} DIRECTORY)
set(XSPE_SPIRV_GLSL ${xspe_spirv_dir}/extinst.glsl.std.450.grammar.json CACHE INTERNAL "GLSL.std.450 grammar")
set(XSPE_SPVGEN_ARGS -v ${XSPE_SPIRV_HEADERS_VERSION} CACHE INTERNAL "")

# rewrite the committed files (then review and commit them)
add_custom_target(spirv_gen
    COMMAND spvgen ${XSPE_SPVGEN_ARGS} -o ${PROJECT_SOURCE_DIR}/src/isa/spirv/gen
        ${XSPE_SPIRV_GRAMMAR} ${XSPE_SPIRV_GLSL}
    COMMENT "Regenerating src/isa/spirv/gen from SPIRV-Headers ${XSPE_SPIRV_HEADERS_VERSION}")
