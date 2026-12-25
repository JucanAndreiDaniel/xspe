# SPDX-License-Identifier: GPL-3.0-or-later
# VirtIO block device tests (src/dev/storage/virtblk).
set(xspe_virtblk_saved ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/dev/dev/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/bus/pci/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/bus/virtio/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/storage/blk/files.cmake)
include(${PROJECT_SOURCE_DIR}/src/dev/storage/virtblk/files.cmake)
set(xspe_virtblk_files ${XSPE_LISP})
set(XSPE_LISP ${xspe_virtblk_saved})
xspe_eval_test(dev_virtblk ${XSPE_CORE} ${XSPE_LIB} ${xspe_virtblk_files} ${CMAKE_CURRENT_LIST_DIR}/virtblk.lisp)
