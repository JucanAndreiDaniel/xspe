# SPDX-License-Identifier: GPL-3.0-or-later
# DragonFly BSD (src/os/dragonfly), in any build:
# - lower_os_dragonfly: a program of it serves calls with its numbers and words (dfly.lisp, tests/golden/os_dragonfly.out)
# os_unix_regen (tests/os/unix) checks its generated tables.
set(os_dragonfly_in ${XSPE_CORE} ${XSPE_LIB})
block(SCOPE_FOR VARIABLES PROPAGATE os_dragonfly_in)
    set(XSPE_LISP)
    include(${PROJECT_SOURCE_DIR}/src/os/dragonfly/files.cmake)
    list(APPEND os_dragonfly_in ${XSPE_LISP})
endblock()
xspe_lower_test(os_dragonfly ${os_dragonfly_in} ${CMAKE_CURRENT_LIST_DIR}/dfly.lisp)
