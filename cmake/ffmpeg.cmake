# SPDX-License-Identifier: GPL-3.0-or-later
# FFmpeg's libavcodec, libswscale and libavutil as static libraries (targets FFmpeg::avcodec, FFmpeg::swscale and
# FFmpeg::avutil) for the media layer (src/lib/media.lisp, tools/ctil/resolute/unix/media.c), built from the release
# cpmfile.json pins with FFmpeg's own configure and make, after ScarletNX's cmake/ffmpeg.cmake. Only the decoders the
# consoles' libraries use are in: MP3 (the fixed-point decoder: 16-bit samples), ATRAC3 and ATRAC3plus for audio,
# JPEG (mjpeg) and PNG for pictures, with libswscale for the pixel formats they are asked in; PNG needs zlib, the
# build's own static one (cmake/zlib.cmake). A decoder joins when a console's HLE uses one. No programs, formats,
# filters, devices, network or autodetected system libraries, so it needs nothing but libc and zlib and builds the
# same everywhere; all of it is LGPL. It
# needs a POSIX shell and make (gmake on the BSDs), and NASM for the x86-64 assembly. A build is for the machine it is
# made on: a cross build is refused. Built once for every tree that builds it the same way when XSPE_DEPS_CACHE names
# a folder (cmake/deps_cache.cmake).
include("${CMAKE_CURRENT_LIST_DIR}/deps_cache.cmake")
if(CMAKE_CROSSCOMPILING)
    message(FATAL_ERROR "XSPE_WITH_FFMPEG on a cross build: FFmpeg is only built for the machine the build runs on. "
                        "Configure with -DXSPE_WITH_FFMPEG=OFF (the consoles' audio codecs then decode nothing).")
endif()
set(xspe_ffmpeg_src "${FFmpeg_SOURCE_DIR}")
set(xspe_ffmpeg_prefix "${PROJECT_BINARY_DIR}/ffmpeg")
# FFmpeg's configure stops on a source path with a space in it, which would only show at build time
if(xspe_ffmpeg_src MATCHES "[ \t]")
    message(FATAL_ERROR "FFmpeg can't be built from a path with spaces in it (${xspe_ffmpeg_src}). Use a package "
                        "cache (CPM_SOURCE_CACHE) whose path has none, or -DXSPE_WITH_FFMPEG=OFF.")
endif()
find_program(XSPE_FFMPEG_SH NAMES sh bash)
find_program(XSPE_FFMPEG_MAKE NAMES gmake make)
if(NOT XSPE_FFMPEG_SH OR NOT XSPE_FFMPEG_MAKE)
    message(FATAL_ERROR "Building FFmpeg needs a POSIX shell (sh) and GNU make (gmake on the BSDs) on the PATH, or "
                        "-DXSPE_WITH_FFMPEG=OFF.")
endif()
# the build's compiler launcher (ccache) wraps make's compiles only: configure's checks are one-off compiles
list(JOIN CMAKE_C_COMPILER_LAUNCHER " " xspe_ffmpeg_launcher)
set(xspe_ffmpeg_make_cc "")
if(xspe_ffmpeg_launcher)
    set(xspe_ffmpeg_make_cc "CC=${xspe_ffmpeg_launcher} ${CMAKE_C_COMPILER}")
endif()
set(xspe_ffmpeg_args
    --enable-static
    --disable-shared
    --enable-pic
    --disable-autodetect
    --disable-everything
    --disable-programs
    --disable-doc
    --disable-network
    --disable-avdevice
    --disable-avfilter
    --disable-avformat
    --disable-swresample
    --disable-iconv
    --enable-decoder=mp3,atrac3,atrac3p,mjpeg,png
    --enable-zlib
    "--extra-cflags=-I${zlib_SOURCE_DIR}"
    "--extra-ldflags=-L${xspe_zlib_lib_dir}"
    --cc=${CMAKE_C_COMPILER}
    --ar=${CMAKE_AR}
    --ranlib=${CMAKE_RANLIB}
    --nm=${CMAKE_NM}
    # FFmpeg's own warnings stay out of the build output
    --extra-cflags=-w)
set(xspe_ffmpeg_nasm "")
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64|amd64)$")
    option(XSPE_FFMPEG_ASM "Build FFmpeg's x86-64 assembly (needs NASM)" ON)
    if(XSPE_FFMPEG_ASM)
        find_program(XSPE_NASM nasm)
        if(NOT XSPE_NASM)
            message(FATAL_ERROR "NASM was not found: FFmpeg needs it for its x86-64 assembly. Install nasm, or "
                                "configure with -DXSPE_FFMPEG_ASM=OFF to build FFmpeg without it.")
        endif()
        list(APPEND xspe_ffmpeg_args --x86asmexe=${XSPE_NASM})
        execute_process(COMMAND "${XSPE_NASM}" -v OUTPUT_VARIABLE xspe_ffmpeg_nasm OUTPUT_STRIP_TRAILING_WHITESPACE)
    else()
        list(APPEND xspe_ffmpeg_args --disable-x86asm)
    endif()
endif()
# the install prefix stays out of the key: FFmpeg only quotes it in its configuration string
file(READ "${PROJECT_SOURCE_DIR}/cpmfile.json" xspe_ffmpeg_json)
string(JSON xspe_ffmpeg_hash GET "${xspe_ffmpeg_json}" ffmpeg hash)
string(JSON xspe_zlib_hash GET "${xspe_ffmpeg_json}" zlib hash)
xspe_deps_cached(ffmpeg xspe_ffmpeg_cache "source: ${xspe_ffmpeg_hash}" "zlib: ${xspe_zlib_hash}"
                 "configure: ${xspe_ffmpeg_args}"
                 "nasm: ${xspe_ffmpeg_nasm}")
if(xspe_ffmpeg_cache_FOUND)
    set(xspe_ffmpeg_prefix "${xspe_ffmpeg_cache_DIR}")
else()
    # FFmpeg's make does not see the build's -j
    cmake_host_system_information(RESULT xspe_ffmpeg_jobs QUERY NUMBER_OF_LOGICAL_CORES)
    if("$ENV{CMAKE_BUILD_PARALLEL_LEVEL}" MATCHES "^[1-9][0-9]*$")
        set(xspe_ffmpeg_jobs "$ENV{CMAKE_BUILD_PARALLEL_LEVEL}")
    endif()
    include(ExternalProject)
    # configure leaves a src link to its source there, which it does not change for another source
    xspe_deps_binary_dir("${PROJECT_BINARY_DIR}/ffmpeg-build" "${xspe_ffmpeg_src}")
    ExternalProject_Add(ffmpeg_build
        SOURCE_DIR "${xspe_ffmpeg_src}"
        BINARY_DIR "${PROJECT_BINARY_DIR}/ffmpeg-build"
        INSTALL_DIR "${xspe_ffmpeg_prefix}"
        CONFIGURE_COMMAND "${XSPE_FFMPEG_SH}" "${xspe_ffmpeg_src}/configure" --prefix=${xspe_ffmpeg_prefix}
                          ${xspe_ffmpeg_args}
        # make install is part of the build step: the libraries below are its byproducts, which Ninja checks as soon
        # as the step ends
        BUILD_COMMAND "${XSPE_FFMPEG_MAKE}" -j${xspe_ffmpeg_jobs} ${xspe_ffmpeg_make_cc}
        COMMAND "${XSPE_FFMPEG_MAKE}" install
        INSTALL_COMMAND ""
        BUILD_BYPRODUCTS "${xspe_ffmpeg_prefix}/lib/libavcodec.a" "${xspe_ffmpeg_prefix}/lib/libswscale.a"
                         "${xspe_ffmpeg_prefix}/lib/libavutil.a"
        # configure checks for zlib with a link of -lz: the library has to be there before it runs
        DEPENDS xspe_zlib
        # configure and make print a lot: kept in log files, shown when a step fails
        LOG_CONFIGURE ON
        LOG_BUILD ON
        LOG_INSTALL ON
        LOG_OUTPUT_ON_FAILURE ON)
    xspe_deps_publish(ffmpeg_build ffmpeg "${xspe_ffmpeg_prefix}" "${xspe_ffmpeg_cache_DIR}")
endif()
# The include folder is filled by the install step, but has to exist for the imported targets at configure time
file(MAKE_DIRECTORY "${xspe_ffmpeg_prefix}/include")
find_package(Threads REQUIRED)
add_library(FFmpeg::avutil STATIC IMPORTED GLOBAL)
set_target_properties(FFmpeg::avutil PROPERTIES IMPORTED_LOCATION "${xspe_ffmpeg_prefix}/lib/libavutil.a"
                                                INTERFACE_INCLUDE_DIRECTORIES "${xspe_ffmpeg_prefix}/include"
                                                SYSTEM OFF)
target_link_libraries(FFmpeg::avutil INTERFACE Threads::Threads m ${CMAKE_DL_LIBS})
add_library(FFmpeg::swscale STATIC IMPORTED GLOBAL)
set_target_properties(FFmpeg::swscale PROPERTIES IMPORTED_LOCATION "${xspe_ffmpeg_prefix}/lib/libswscale.a" SYSTEM OFF)
target_link_libraries(FFmpeg::swscale INTERFACE FFmpeg::avutil)
add_library(FFmpeg::avcodec STATIC IMPORTED GLOBAL)
set_target_properties(FFmpeg::avcodec PROPERTIES IMPORTED_LOCATION "${xspe_ffmpeg_prefix}/lib/libavcodec.a" SYSTEM OFF)
# the PNG decoder inflates with zlib
target_link_libraries(FFmpeg::avcodec INTERFACE FFmpeg::avutil xspe_zlib)
if(TARGET ffmpeg_build)
    add_dependencies(FFmpeg::avutil ffmpeg_build)
    add_dependencies(FFmpeg::swscale ffmpeg_build)
    add_dependencies(FFmpeg::avcodec ffmpeg_build)
endif()
