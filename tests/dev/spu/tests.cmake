# SPDX-License-Identifier: GPL-3.0-or-later
# The sound chips' voices (src/dev/spu), in a build whose machine has them
# (the PS1, the PS2): a bank of the test's own, its blocks given by the test.
if(XSPE_DEV_SPU)
    xspe_eval_test(dev_spu ${XSPE_CORE} ${XSPE_DEV_SPU} ${CMAKE_CURRENT_LIST_DIR}/spu.lisp)
endif()
