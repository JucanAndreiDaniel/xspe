# SPDX-License-Identifier: GPL-3.0-or-later
# Builds and verifies the zero-SDL native Linux Lisp menu release rows (linux_x11, linux_wayland) and xmbtools:
#   1. Emits C and .rsp files via tools/gui/src/release.cmake targets
#   2. Compiles xspe-x11, xspe-wayland, and xmbtools from the generated .rsp files
#   3. Verifies zero libSDL3, libfreetype, libwayland-client, and libX11 dynamic dependencies via ldd
#   4. Runs --headless offscreen renders on both xspe-x11 and xspe-wayland
#   5. Exercises xspe-wayland against a self-hosted Wayland socketpair server (wl_seat keyboard + pointer + commits)
#   6. Exercises xspe-x11 under headless Xvfb (window map + keyboard navigation + clean exit)
# cmake -DSRC=... -DBIN=... -DCC=... -DOUT=... -P linux_release.cmake
cmake_minimum_required(VERSION 3.28)
file(MAKE_DIRECTORY ${OUT})

execute_process(COMMAND ${CMAKE_COMMAND} --build ${BIN} --target xspe_xmb_release_linux_x11 xspe_xmb_release_linux_wayland
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xspe_xmb_release linux targets failed (${rc}):\n${out}${err}")
endif()

foreach(pair "x11|linux_x11|menu.rsp" "wayland|linux_wayland|menu.rsp" "tools|linux_x11|builder.rsp")
    string(REPLACE "|" ";" p "${pair}")
    list(GET p 0 tag)
    list(GET p 1 row)
    list(GET p 2 rsp)
    set(outbin ${OUT}/xspe-${tag})
    if(tag STREQUAL "tools")
        set(outbin ${OUT}/xmbtools)
    endif()
    execute_process(COMMAND ${CC} -O1 "@${BIN}/xmb-${row}/${rsp}" -o ${outbin}
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "compile ${outbin} from xmb-${row}/${rsp} failed (${rc}):\n${out}${err}")
    endif()
endforeach()

find_program(LDD ldd)
if(LDD)
    execute_process(COMMAND ${LDD} ${OUT}/xspe-x11 ${OUT}/xspe-wayland ${OUT}/xmbtools
        OUTPUT_VARIABLE ldd_out ERROR_VARIABLE ldd_err RESULT_VARIABLE ldd_rc)
    if(ldd_rc EQUAL 0)
        if(ldd_out MATCHES "libSDL3|libfreetype|libwayland-client|libX11")
            message(FATAL_ERROR "Linux release binaries must have zero SDL3/FreeType/libwayland-client/libX11 deps:\n${ldd_out}")
        endif()
    endif()
endif()

set(home ${OUT}/home)
file(REMOVE_RECURSE ${home})
file(MAKE_DIRECTORY ${home} ${home}/shot-x11 ${home}/shot-wl)
file(WRITE ${home}/xspe.conf "ui.bg=flat\nui.rscale=50\n")

foreach(tag x11 wayland)
    set(sdir ${home}/shot-x11)
    if(tag STREQUAL "wayland")
        set(sdir ${home}/shot-wl)
    endif()
    execute_process(COMMAND ${CMAKE_COMMAND} -E env HOME=${home} XDG_CONFIG_HOME=${home}
            --unset=DISPLAY --unset=WAYLAND_DISPLAY --unset=WAYLAND_SOCKET
            ${OUT}/xspe-${tag} --headless ${home} ${home}/xspe.conf ${sdir}
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 30)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "xspe-${tag} --headless failed (${rc}):\n${out}${err}")
    endif()
endforeach()

# Build automated Wayland + X11 navigation harness (zero Xlib/XCB/libwayland/SDL)
execute_process(COMMAND ${CC} -std=c99 -O1 -Wall -Wextra -Werror
        -I${SRC}/tools/ctil/resolute/window ${SRC}/tests/gui/linux_menu_test.c -o ${OUT}/linux_menu_test
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compile linux_menu_test failed (${rc}):\n${out}${err}")
endif()

# Self-hosted Wayland socketpair server (always runs, no desktop compositor needed)
execute_process(COMMAND ${OUT}/linux_menu_test --wayland ${OUT}/xspe-wayland ${home} ${home}/xspe.conf
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 30)
message("${out}${err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "xspe-wayland self-hosted Wayland test failed (${rc})")
endif()

# Headless X11 via Xvfb (skipped only if Xvfb/xauth is absent)
execute_process(COMMAND sh ${SRC}/tests/window/xvfb.sh ${OUT}/xvfb
        ${OUT}/linux_menu_test --x11 ${OUT}/xspe-x11 ${home} ${home}/xspe.conf
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 30)
message("${out}${err}")
if(rc EQUAL 77)
    message("x11 menu: skipped (no Xvfb/xauth)")
elseif(NOT rc EQUAL 0)
    message(FATAL_ERROR "xspe-x11 headless Xvfb test failed (${rc})")
endif()
