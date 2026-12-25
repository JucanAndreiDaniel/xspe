# SPDX-License-Identifier: GPL-3.0-or-later
# XSPE_XMB_RELEASE=windows or linux_x11;linux_wayland: the Lisp menu as C for another system than this build's, for the
# compilers of the releases (tools/dist/dist.sh): the C is one for every CPU of the system, so a release needs its
# compiler and no CMake of its own.
#   cmake -S . -B BUILD -DXSPE_MACHINE=cbc -DXSPE_XMB_RELEASE="linux_x11;linux_wayland" && cmake --build BUILD --target xspe_xmb_release
#   cc -O2 @BUILD/xmb-linux_x11/menu.rsp -o xspe-x11
#   cc -O2 @BUILD/xmb-linux_wayland/menu.rsp -o xspe-wayland
#   cc -O2 @BUILD/xmb-linux_x11/builder.rsp -o xmbtools
#   cmake -S . -B BUILD -DXSPE_MACHINE=cbc -DXSPE_XMB_RELEASE=windows && cmake --build BUILD --target xspe_xmb_release
#   x86_64-w64-mingw32-clang -O2 @BUILD/xmb-windows/menu.rsp -o xspe.exe
#   x86_64-w64-mingw32-clang -O2 @BUILD/xmb-windows/builder.rsp -o xmbtools.exe
# Each .rsp has the C files, their flags and the system's libraries. The builder has no libgit2 in it: the caller adds
# -DXSPE_HAVE_LIBGIT2 and what its own one needs.
include(${CMAKE_CURRENT_LIST_DIR}/files.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/builder.cmake)

include(${PROJECT_SOURCE_DIR}/cmake/inputhost.cmake)

# a system: ctil's resolute, its window host, its input host, its files under tools/ctil/resolute, their switches beside
# the input host's own (those that cmake/kit.cmake and cmake/window.cmake give for the same hosts), what the linker takes
set(xmb_windows win32 win_raw rawinput_xinput_dll
    "win32/win32.c|unix/media.c|screen/screen.c|window/winwin.c|win32/hidraw.c|win32/hidxinput.c"
    "CTIL_WINDOW_WIN|CTIL_WINDOW_WIN_RAW|CTIL_XINPUT|CTIL_XINPUT_DLL"
    "-static|-mwindows|-luser32|-lgdi32|-lwinmm|-lws2_32")
set(xmb_windows_builder "win/winport.c" "-static|-lws2_32")

set(xmb_linux_x11 unix x11_raw x11_raw_hidraw
    "unix/unix.c|unix/media.c|screen/screen.c|window/winxraw.c|hid/hidxraw.c|unix/hidraw.c"
    "CTIL_WINDOW_X11|CTIL_WINDOW_X11_RAW|KIT_MODEL_WINDOW_DYNAMIC=1|CTIL_XRAW_INPUT|CTIL_XRAW_XI2|CTIL_HIDRAW_PADS_ONLY"
    "-lm|-pthread")
set(xmb_linux_x11_builder "" "-lm|-pthread")

set(xmb_linux_x11_evdev unix x11_raw x11_raw_evdev
    "unix/unix.c|unix/media.c|screen/screen.c|window/winxraw.c|hid/hidxraw.c|unix/evdev.c"
    "CTIL_WINDOW_X11|CTIL_WINDOW_X11_RAW|KIT_MODEL_WINDOW_DYNAMIC=1|CTIL_XRAW_INPUT|CTIL_XRAW_XI2|CTIL_EVDEV_PADS_ONLY"
    "-lm|-pthread")
set(xmb_linux_x11_evdev_builder "" "-lm|-pthread")

set(xmb_linux_wayland unix wayland_raw wayland_raw_hidraw
    "unix/unix.c|unix/media.c|screen/screen.c|window/winwlraw.c|hid/hidwlraw.c|unix/hidraw.c"
    "CTIL_WINDOW_WAYLAND|CTIL_WINDOW_WAYLAND_RAW|CTIL_WLRAW_INPUT|CTIL_HIDRAW_PADS_ONLY"
    "-lm|-pthread")
set(xmb_linux_wayland_builder "" "-lm|-pthread")

set(xmb_linux_wayland_evdev unix wayland_raw wayland_raw_evdev
    "unix/unix.c|unix/media.c|screen/screen.c|window/winwlraw.c|hid/hidwlraw.c|unix/evdev.c"
    "CTIL_WINDOW_WAYLAND|CTIL_WINDOW_WAYLAND_RAW|CTIL_WLRAW_INPUT|CTIL_EVDEV_PADS_ONLY"
    "-lm|-pthread")
set(xmb_linux_wayland_evdev_builder "" "-lm|-pthread")

if(NOT TARGET xspe_xmb_release)
    add_custom_target(xspe_xmb_release)
endif()

function(xspe_xmb_release_add system)
    if(TARGET xspe_xmb_release_${system})
        return()
    endif()
    if(NOT DEFINED xmb_${system})
        message(FATAL_ERROR "XSPE_XMB_RELEASE=${XSPE_XMB_RELEASE}: ${system} is not described in tools/gui/src/release.cmake (windows, linux_x11, linux_x11_evdev, linux_wayland, linux_wayland_evdev are)")
    endif()
    list(GET xmb_${system} 0 resolute)
    list(GET xmb_${system} 1 window)
    list(GET xmb_${system} 2 input)
    foreach(k 3 4 5)
        list(GET xmb_${system} ${k} v)
        string(REPLACE "|" ";" xmb_${k} "${v}")
    endforeach()
    if(resolute STREQUAL "win32")
        set(gui_system windows)
    else()
        set(gui_system unix)
    endif()
    set(dir ${CMAKE_BINARY_DIR}/xmb-${system})
    file(MAKE_DIRECTORY ${dir})
    xspe_gui_program(program SYSTEM ${gui_system} WINDOW ${window} PRESENTER sw DIR ${dir} TARGET xspe_xmb_program_${system})
    set(lisp ${XSPE_CORE} ${XSPE_LIB} ${PROJECT_SOURCE_DIR}/src/run/package.lisp ${PROJECT_SOURCE_DIR}/src/run/hosts.lisp
        ${XSPE_PRESENT_SW} ${XSPE_GUI} ${program} ${PROJECT_SOURCE_DIR}/tools/gui/src/present.lisp)
    xspe_write_rsp(${dir}/lisp.rsp ${lisp})
    add_custom_command(OUTPUT ${dir}/xmb.c
        COMMAND $<TARGET_FILE:ctil> @${xspe_ctilw_rsp} --emit ${dir}/xmb.c ${xspe_ctil_cache_args} -R ${resolute},screen --prefix xmb
            @${dir}/lisp.rsp
        DEPENDS ctil ${dir}/lisp.rsp ${xspe_ctilw_rsp} ${lisp} VERBATIM)
    set(rt ${PROJECT_SOURCE_DIR}/tools/ctil/resolute)
    xspe_input_defs(defs ${input})
    list(APPEND xmb_4 ${defs})
    list(TRANSFORM xmb_3 PREPEND ${rt}/)
    list(TRANSFORM xmb_4 PREPEND -D)
    set(menu -std=gnu99 -ffp-contract=off -DCTIL_PREFIX=xmb -DCTIL_AUDIO_NONE -DCTIL_WINDOW_NO_VULKAN "-DCTIL_WINDOW_HOST=\\\"${window}\\\"" ${xmb_4}
        -I${rt}/common -I${rt}/unix -I${rt}/${resolute} -I${rt}/screen -I${rt}/window -I${rt}/android ${dir}/xmb.c ${xmb_3} ${xmb_5})
    list(JOIN menu "\n" menu)
    file(CONFIGURE OUTPUT ${dir}/menu.rsp CONTENT "${menu}\n")
    # what makes emulators from the menu
    xspe_gui_builder_files(files ${dir})
    list(GET xmb_${system}_builder 0 more)
    list(GET xmb_${system}_builder 1 libs)
    string(REPLACE "|" ";" libs "${libs}")
    get_filename_component(gui ${PROJECT_SOURCE_DIR}/tools/gui ABSOLUTE)
    set(builder_own_inc)
    set(builder_more_src)
    if(more)
        get_filename_component(own ${gui}/${more} DIRECTORY)
        set(builder_own_inc -I${own})
        set(builder_more_src ${gui}/${more})
    endif()
    set(builder_rc)
    if(system STREQUAL "windows")
        if(XSPE_XMB_WINDRES)
            set(_rel_windres "${XSPE_XMB_WINDRES}")
        else()
            find_program(_rel_windres NAMES x86_64-w64-mingw32-windres llvm-windres windres)
        endif()
        if(_rel_windres)
            set(builder_rc ${dir}/utf8-rc.obj)
            set(_rel_rc_flags -I ${gui}/win -O coff -i ${gui}/win/utf8.rc -o ${builder_rc})
            get_filename_component(_rel_windres_name "${_rel_windres}" NAME)
            if(_rel_windres_name MATCHES "^llvm-windres")
                list(PREPEND _rel_rc_flags --target=x86_64-w64-mingw32)
            endif()
            add_custom_command(OUTPUT ${builder_rc}
                COMMAND ${_rel_windres} ${_rel_rc_flags}
                DEPENDS ${gui}/win/utf8.rc ${gui}/win/utf8.manifest
                VERBATIM)
        endif()
    endif()
    set(builder -std=c99 "-DGUI_SRC=\\\"\\\"" -DGUI_VERSION=\\\"release\\\" ${builder_own_inc} -I${gui} -I${rt}/common ${files} ${builder_more_src} ${builder_rc} ${libs})
    list(JOIN builder "\n" builder)
    file(CONFIGURE OUTPUT ${dir}/builder.rsp CONTENT "${builder}\n")
    add_custom_target(xspe_xmb_release_${system} DEPENDS ${dir}/xmb.c ${dir}/builder-ui.c ${builder_rc})
    add_dependencies(xspe_xmb_release_${system} xspe_xmb_program_${system})
    add_dependencies(xspe_xmb_release xspe_xmb_release_${system})
endfunction()

foreach(system IN LISTS XSPE_XMB_RELEASE)
    xspe_xmb_release_add(${system})
endforeach()
