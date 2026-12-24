# SPDX-License-Identifier: GPL-3.0-or-later
# The ISA bus of a PC (package.lisp): the 8237 DMA pair with its page registers (dma.lisp) and a card's place on the
# bus (bus.lisp). A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/dma.lisp
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp)
