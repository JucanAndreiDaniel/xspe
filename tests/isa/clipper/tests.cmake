# SPDX-License-Identifier: GPL-3.0-or-later
# The CLIPPER C100/C300 (src/isa/clipper): encodings and instructions with the manuals' examples
# (clipper_sem); our program evaluated and lowered to C (clipper_prog, lower_clipper); the host role: the
# tiles, each instruction covered and checked, and our program covered and run (clipper_host).
set(clipper_isa_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(clipper_sem ${XSPE_CORE} ${XSPE_CLIPPER} ${clipper_isa_t}/sem.lisp)
xspe_eval_test(clipper_sys ${XSPE_CORE} ${XSPE_CLIPPER} ${clipper_isa_t}/sys.lisp)
xspe_eval_test(clipper_host ${XSPE_CORE} ${XSPE_CLIPPER} ${XSPE_ISEL_CORE} ${XSPE_ISEL_CLIPPER} ${clipper_isa_t}/host.lisp)
xspe_eval_test(clipper_prog ${XSPE_CORE} ${XSPE_CLIPPER} ${clipper_isa_t}/prog.lisp ${clipper_isa_t}/run.lisp)
xspe_lower_test(clipper ${XSPE_CORE} ${XSPE_CLIPPER} ${clipper_isa_t}/prog.lisp)
