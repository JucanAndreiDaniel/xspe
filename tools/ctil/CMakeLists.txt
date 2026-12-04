# SPDX-License-Identifier: GPL-3.0-or-later
add_executable(ctil
    src/main.c
    src/obj.c
    src/ival.c
    src/reader.c
    src/print.c
    src/eval.c
    src/builtin.c
    src/lower.c
    src/sat.c
    src/egraph.c
    src/synth.c src/blast.c)
target_compile_options(ctil PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(ctil PRIVATE m)
target_compile_definitions(ctil PRIVATE CTIL_PRELUDE="${CMAKE_CURRENT_SOURCE_DIR}/lisp/prelude.lisp"
    CTIL_CLSYMS="${CMAKE_CURRENT_SOURCE_DIR}/lisp/clsyms.lisp")

# the value word's encoding (src/value.h, src/config.h): each range's ends and a stride both ways
add_executable(ctil_value_test tests/value_test.c)
add_test(NAME ctil_value COMMAND ctil_value_test)
