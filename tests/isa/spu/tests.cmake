# SPDX-License-Identifier: GPL-3.0-or-later
# SPU and MFC: short assembled programs (ctil --eval, golden output).
set(spu_t ${CMAKE_CURRENT_LIST_DIR})
set(spu_lisp ${PROJECT_SOURCE_DIR}/src/isa/spu)

# the float engine alone
xspe_eval_test(spu_soft ${XSPE_CORE} ${spu_lisp}/package.lisp ${spu_lisp}/state.lisp ${spu_lisp}/soft.lisp ${spu_t}/soft.lisp)

xspe_eval_test(spu_isa ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/isa.lisp)
xspe_eval_test(spu_alu ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/alu.lisp)
xspe_eval_test(spu_branch ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/branch.lisp)
xspe_eval_test(spu_float ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/float.lisp)
xspe_eval_test(spu_dma ${XSPE_CORE} ${XSPE_SPU} ${spu_t}/util.lisp ${spu_t}/dma.lisp)
