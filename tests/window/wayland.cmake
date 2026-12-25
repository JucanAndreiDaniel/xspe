# SPDX-License-Identifier: GPL-3.0-or-later
# The wayland_raw window back end (wayland.c) against a Wayland server of the test's own, a child on a socketpair
# (WAYLAND_SOCKET): never the session's compositor, no socket path, WAYLAND_DISPLAY unset for the run.
# WINS: the windows (CTIL_WIN_N): 1, or 2 for the multiplexer's case as well.
# WAYS: the ways of src/hostisa/window/wayland_raw.lisp: run (the run chooses, as a dynamic build), floor (a build
# of the floor's ways, as the solver gives with no facts) or baked (a build that baked dma-buf pictures, as the
# solver gives a native build on a compositor with linux-dmabuf and /dev/udmabuf), or probe (tools/wlprobe's facts of
# the test's server, cmake/wlprobe.cmake's probe). lease, leasebaked, leasefloor: the wayland_lease back end (winlease.c)
# instead, against servers with a lease device and none: the run's `display' way, a build of `lease', a build of
# `toplevel' (src/hostisa/window/wayland_lease.lisp).
# cmake -DCC=... -DRT=<resolute dir> -DT=<tests/window> -DOUT=dir [-DHOST=wayland_raw|wayland_raw_iouring]
#       [-DWINS=1|2] [-DWAYS=run|floor|baked|probe|lease|leasebaked|leasefloor] -P wayland.cmake
cmake_minimum_required(VERSION 3.28)
if(NOT HOST)
    set(HOST wayland_raw)
endif()
if(NOT WINS)
    set(WINS 1)
endif()
if(NOT WAYS)
    set(WAYS run)
endif()
if(WAYS STREQUAL "floor")
    set(ways -DWL_TEST_MODE=1 -DHOSTISA_WAYLAND_RAW_PICTURE=2 -DHOSTISA_WAYLAND_RAW_LATCH=3
        -DHOSTISA_WAYLAND_RAW_FIFO=2 -DHOSTISA_WAYLAND_RAW_TEARING=2 -DHOSTISA_WAYLAND_RAW_TIMING=2
        -DHOSTISA_WAYLAND_RAW_RELEASE=2)
elseif(WAYS STREQUAL "probe")
    set(ways -DWL_TEST_MODE=3)
elseif(WAYS STREQUAL "baked")
    set(ways -DWL_TEST_MODE=2 -DHOSTISA_WAYLAND_RAW_PICTURE=1)
elseif(WAYS STREQUAL "lease")
    set(ways -DWL_TEST_MODE=5 -DCTIL_WINDOW_WAYLAND_LEASE)
elseif(WAYS STREQUAL "leasebaked")
    set(ways -DWL_TEST_MODE=5 -DCTIL_WINDOW_WAYLAND_LEASE -DHOSTISA_WAYLAND_LEASE_DISPLAY=1)
elseif(WAYS STREQUAL "leasefloor")
    set(ways -DWL_TEST_MODE=5 -DCTIL_WINDOW_WAYLAND_LEASE -DHOSTISA_WAYLAND_LEASE_DISPLAY=2)
elseif(WAYS STREQUAL "seat")
    set(ways -DWL_TEST_MODE=6 -DCTIL_WLRAW_INPUT -DCTIL_INPUT_EXTERN)
else()
    set(ways -DWL_TEST_MODE=0)
endif()
set(hdefs)
if(HOST STREQUAL "wayland_raw_iouring")
    list(APPEND hdefs -DCTIL_WINDOW_WAYLAND_RAW_IOURING)
endif()
set(dir ${OUT}/${HOST}_${WINS}_${WAYS})
set(backend winwlraw.c)
if(WAYS MATCHES "^lease")
    set(backend winlease.c)
endif()
set(extra_srcs)
set(extra_inc)
if(WAYS STREQUAL "seat")
    list(APPEND extra_srcs ${RT}/hid/hidwlraw.c)
    list(APPEND extra_inc -I${RT}/hid)
endif()
file(MAKE_DIRECTORY ${dir})
execute_process(COMMAND ${CC} -std=c99 -O1 -Wall -Wextra -Werror -DCTIL_PREFIX=t_ -DCTIL_WINDOW_WAYLAND ${hdefs}
        -DCTIL_WIN_N=${WINS} ${ways} -DCTIL_WINDOW_NO_VULKAN -I${RT}/common -I${RT}/window ${extra_inc}
        ${T}/wayland.c ${RT}/window/window.c ${RT}/window/${backend} ${extra_srcs} -o ${dir}/wayland
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "wayland.c (${HOST}): ${err}")
endif()
set(args)
if(WAYS STREQUAL "probe")
    execute_process(COMMAND ${CC} -std=c99 -O1 -Wall -Wextra -Werror -I${RT}/window ${T}/../../tools/wlprobe/wlprobe.c
            -o ${dir}/wlprobe
        ERROR_VARIABLE err RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "wlprobe.c: ${err}")
    endif()
    set(args ${dir}/wlprobe)
endif()
execute_process(COMMAND ${CMAKE_COMMAND} -E env --unset=WAYLAND_DISPLAY --unset=WAYLAND_SOCKET
        ${dir}/wayland ${args}
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
message("${out}${err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "the ${HOST} back end: exit ${rc}")
endif()
