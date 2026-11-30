# SPDX-License-Identifier: GPL-3.0-or-later
# sailscaf: ScarletNX's Sail and decode files -> src/isa/<isa>/gen/enc.lisp (committed) and gen/stubs.lisp
# (the scaffold of the hand-written semantics). docs/a64-from-sail.md. Built only with -DLPS3_REGEN=ON.
# LPS3_SCARLETNX_DIR is a ScarletNX checkout; it is not pinned in cpmfile.json yet (an open question).
add_executable(sailscaf sailscaf.c parse.c support.c)
target_compile_definitions(sailscaf PRIVATE _DEFAULT_SOURCE)
target_compile_options(sailscaf PRIVATE -Wall -Wextra -Wno-unused-parameter)

set(LPS3_SCARLETNX_DIR "" CACHE PATH "a ScarletNX checkout, the input of sailscaf")
if(LPS3_SCARLETNX_DIR)
    set(sm53_dir ${LPS3_SCARLETNX_DIR}/src/nx/gpu/shader)
    set(sm53_sail gpu sm53 lut3 sm53_thread sm53_flow sm53_io sm53_memory sm53_int sm53_float sm53_texture)
    list(TRANSFORM sm53_sail PREPEND ${sm53_dir}/sail/)
    list(TRANSFORM sm53_sail APPEND .sail)
    add_custom_target(sm53-regen
        COMMAND sailscaf --isa sm53 --decode ${sm53_dir}/sm53.decode --roots ${sm53_dir}/sail/sm53.roots
            --enc ${PROJECT_SOURCE_DIR}/src/isa/sm53/gen/enc.lisp
            --stubs ${PROJECT_SOURCE_DIR}/src/isa/sm53/gen/stubs.lisp ${sm53_sail}
        COMMENT "Regenerating src/isa/sm53/gen from ScarletNX's Sail")
endif()
