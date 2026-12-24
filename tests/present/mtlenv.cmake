# SPDX-License-Identifier: GPL-3.0-or-later
# How a live Metal test runs: Metal's API and shader validation on, and what they write to stderr is a failure
# (mtlgpu.cmake). A shader fault that the validation finds ends neither the program nor its command buffer with an
# error: the text on stderr is all there is (mtloob.cmake makes one).
set(mtl_validation_env
    MTL_DEBUG_LAYER=1
    MTL_DEBUG_LAYER_ERROR_MODE=assert
    MTL_DEBUG_LAYER_WARNING_MODE=assert
    MTL_DEBUG_LAYER_VALIDATE_LOAD_ACTIONS=1
    MTL_DEBUG_LAYER_VALIDATE_STORE_ACTIONS=1
    MTL_DEBUG_LAYER_VALIDATE_UNRETAINED_RESOURCES=4
    MTL_SHADER_VALIDATION=1
    MTL_SHADER_VALIDATION_REPORT_TO_STDERR=1)

# VAR: whether TEXT, a program's stderr, holds a finding of the validation. "validation" in lower case only: each run
# says "Metal API Validation Enabled" and "Metal GPU Validation Enabled"
function(mtl_validation_found var text)
    if(text MATCHES "Invalid Metal usage|Invalid device load|Error detected in dispatchThreadgroups|GPUDebug|MTLDebug|error:|warning:|validation")
        set(${var} TRUE PARENT_SCOPE)
    else()
        set(${var} FALSE PARENT_SCOPE)
    endif()
endfunction()
