# SPDX-License-Identifier: GPL-3.0-or-later
# VirtIO Block Device (virtio-blk, device ID 2).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/virtblk.lisp)
