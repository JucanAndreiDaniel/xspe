# SPDX-License-Identifier: GPL-3.0-or-later
# VirtIO Entropy Source (virtio-rng, device ID 4).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/virtrng.lisp)
