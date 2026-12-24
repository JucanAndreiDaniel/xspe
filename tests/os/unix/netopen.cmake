# SPDX-License-Identifier: GPL-3.0-or-later
# NetBSD and OpenBSD (src/os/netbsd, openbsd), in any build:
# - lower_os_netopen: their numbers, constants and differences, and calls served (netopen.lisp)
block()
    set(XSPE_LISP)
    include(${PROJECT_SOURCE_DIR}/src/os/netbsd/files.cmake)
    include(${PROJECT_SOURCE_DIR}/src/os/openbsd/files.cmake)
    list(REMOVE_DUPLICATES XSPE_LISP)
    xspe_lower_test(os_netopen ${XSPE_CORE} ${XSPE_LIB} ${XSPE_LISP} ${CMAKE_CURRENT_LIST_DIR}/netopen.lisp)
endblock()
