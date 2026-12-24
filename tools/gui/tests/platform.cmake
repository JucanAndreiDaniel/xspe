# SPDX-License-Identifier: GPL-3.0-or-later
# make check: the variables that say the system, in a script (tests/shlib.sh)
foreach(v UNIX APPLE CMAKE_HOST_UNIX CMAKE_HOST_APPLE CMAKE_HOST_SYSTEM_NAME)
    if(DEFINED ${v})
        message("${v}=${${v}}")
    endif()
endforeach()
