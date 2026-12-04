# SPDX-License-Identifier: GPL-3.0-or-later
# Compile tools/ctil/src/stoke.comp to both SPIR-V binary (OUT_SPV) and C99 header (OUT_H).
if(GLSLANG)
    execute_process(
        COMMAND ${GLSLANG} -V --target-env vulkan1.1 -o ${OUT_SPV} ${IN_COMP}
        RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "glslangValidator failed compiling ${IN_COMP} to ${OUT_SPV}")
    endif()
    execute_process(
        COMMAND ${GLSLANG} -V --target-env vulkan1.1 --vn ctil_stoke_spv -o ${OUT_H} ${IN_COMP}
        RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "glslangValidator failed generating ${OUT_H}")
    endif()
elseif(GLSLC)
    execute_process(
        COMMAND ${GLSLC} -fshader-stage=comp --target-env=vulkan1.1 -o ${OUT_SPV} ${IN_COMP}
        RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "glslc failed compiling ${IN_COMP} to ${OUT_SPV}")
    endif()
    execute_process(
        COMMAND ${GLSLC} -fshader-stage=comp --target-env=vulkan1.1 -mfmt=c -o ${OUT_H}.inc ${IN_COMP}
        RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "glslc failed generating ${OUT_H}.inc")
    endif()
    file(READ ${OUT_H}.inc spv_words)
    file(WRITE ${OUT_H} "/* generated from stoke.comp */\nstatic const uint32_t ctil_stoke_spv[] = ${spv_words};\n")
else()
    message(FATAL_ERROR "stoke_spv.cmake requires GLSLANG or GLSLC")
endif()
