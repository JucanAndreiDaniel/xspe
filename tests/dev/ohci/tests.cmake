# SPDX-License-Identifier: GPL-3.0-or-later
# The OpenHCI controller's description (src/dev/ohci), in a build whose machine
# has one (the PS2): a controller of the test's own, its time and its memory
# the test's.
if(XSPE_OHCI)
    xspe_eval_test(dev_ohci ${XSPE_CORE} ${XSPE_LIB} ${XSPE_DEV} ${XSPE_OHCI} ${CMAKE_CURRENT_LIST_DIR}/ohci.lisp)
endif()
