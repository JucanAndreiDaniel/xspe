# SPDX-License-Identifier: GPL-3.0-or-later
# The Game Boy Color's own files (src/sys/gbc/README.md), after the Game Boy's (src/sys/gb, its machine.cmake's
# XSPE_MACHINE_BASE): its registers, banks, palettes, HDMA, speed switch and line (color.lisp), which define again
# the hooks the Game Boy's files leave for it.
list(APPEND XSPE_LISP
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/color.lisp)
