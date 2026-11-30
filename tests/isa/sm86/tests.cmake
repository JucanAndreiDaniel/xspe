# SPDX-License-Identifier: GPL-3.0-or-later
# SM86 (docs/a64-from-sail.md): the scaffold loads, and its encodings decode.
set(sm86_t ${CMAKE_CURRENT_LIST_DIR})
lps3_eval_test(sm86_enc ${LPS3_CORE} ${LPS3_SM86} ${sm86_t}/enc.lisp)
