# SPDX-License-Identifier: GPL-3.0-or-later
# The GS (src/isa/gs): local memory layouts against the manual's tables,
# GIF packets, transfers, primitives through the reference rasterizer, the
# CLUT, the tests, the picture.
xspe_eval_test(gs_gs ${XSPE_CORE} ${XSPE_GS} ${CMAKE_CURRENT_LIST_DIR}/gs.lisp)
