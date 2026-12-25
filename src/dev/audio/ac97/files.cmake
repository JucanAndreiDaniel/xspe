# SPDX-License-Identifier: GPL-3.0-or-later
# Intel ICH AC'97 Audio Controller (src/dev/audio/ac97/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/ac97.lisp)
