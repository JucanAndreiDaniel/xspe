# SPDX-License-Identifier: GPL-3.0-or-later
# The Switch's GPU as its host sees it (src/isa/maxwell): the channels' puller on
# hand-built pushbuffers, with the cases and values of ScarletNX's gpu_park.c,
# and the GPU's address space (ctil --eval, golden output).
set(maxwell_t ${CMAKE_CURRENT_LIST_DIR})
xspe_eval_test(maxwell_puller ${XSPE_CORE} ${XSPE_LIB} ${XSPE_MAXWELL} ${maxwell_t}/puller.lisp)
