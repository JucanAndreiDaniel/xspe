# SPDX-License-Identifier: GPL-3.0-or-later
# The Zilog Z80 (src/isa/z80): hand-made instruction and interrupt tests.
set(z80_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(z80_sem ${XSPE_CORE} ${XSPE_Z80} ${z80_t}/sem.lisp)
xspe_eval_test(z80_sys ${XSPE_CORE} ${XSPE_Z80} ${z80_t}/sys.lisp)
