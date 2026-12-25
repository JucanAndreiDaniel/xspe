# SPDX-License-Identifier: GPL-3.0-or-later
# Ensoniq AudioPCI ES1370 sound card (src/dev/audio/es1370/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/es1370.lisp)
