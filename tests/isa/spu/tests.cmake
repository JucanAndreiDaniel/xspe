# SPDX-License-Identifier: GPL-3.0-or-later
# SPU and MFC: short assembled programs (ctil --eval, golden output).
set(spu_t ${CMAKE_CURRENT_LIST_DIR})
set(spu_lisp ${PROJECT_SOURCE_DIR}/src/isa/spu)

xspe_eval_test(spu_isa ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/isa.lisp)
xspe_eval_test(spu_alu ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/alu.lisp)
xspe_eval_test(spu_branch ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/branch.lisp)
xspe_eval_test(spu_float ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/float.lisp)
# the float instructions on the IEEE primitives and the FPSCR flags
xspe_eval_test(spu_fpscr ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/fpscr.lisp)
xspe_eval_test(spu_dma ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/dma.lisp)
