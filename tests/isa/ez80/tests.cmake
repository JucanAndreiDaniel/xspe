# SPDX-License-Identifier: GPL-3.0-or-later
# Zilog eZ80 (src/isa/ez80): all 839 generated opcodes across main/CB/ED/DD/FD,
# 24-bit ADL & 16-bit Z80 semantics, .SIS/.LIS/.SIL/.LIL suffixes, LEA/PEA/MLT,
# TST/TSTIO, IN0/OUT0, block I/O, assembled program evaluated and lowered to C,
# Z80-mode model (ez80z80) and generic CPU cost model.
# gen/opcodes.lisp against tools/isagen/ez80.lisp is ez80_regen (tools/isagen/sources.cmake).
set(ez80_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(ez80_enc ${XSPE_CORE} ${XSPE_EZ80} ${ez80_t}/enc.lisp)
xspe_eval_test(ez80_sem ${XSPE_CORE} ${XSPE_EZ80} ${ez80_t}/sem.lisp)
xspe_eval_test(ez80_sys ${XSPE_CORE} ${XSPE_EZ80} ${ez80_t}/sys.lisp)
xspe_eval_test(ez80_prog ${XSPE_CORE} ${XSPE_EZ80} ${ez80_t}/prog.lisp ${ez80_t}/run.lisp)
xspe_lower_test(ez80 ${XSPE_CORE} ${XSPE_EZ80} ${ez80_t}/prog.lisp)
xspe_eval_test(ez80_cost ${XSPE_CORE} ${XSPE_EZ80} ${ez80_t}/cost.lisp)

# 16-bit Z80-reset model (ez80z80)
xspe_ez80_files(ez80z80_files ez80z80)
xspe_eval_test(ez80_z80 ${XSPE_CORE} ${ez80z80_files} ${ez80_t}/modelz80.lisp)
