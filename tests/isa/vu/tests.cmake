# SPDX-License-Identifier: GPL-3.0-or-later
# The vector units (src/isa/vu): the micro decoders against PCSX2's table
# positions, a micro program on hand-worked values, the VIF's codes. The
# arithmetic is ISA.MIPS's (eefloat.lisp), loaded first.
xspe_eval_test(vu_vu ${XSPE_CORE} ${XSPE_MIPS} ${XSPE_VU} ${CMAKE_CURRENT_LIST_DIR}/vu.lisp)
