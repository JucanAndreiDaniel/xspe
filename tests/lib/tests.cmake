# SPDX-License-Identifier: GPL-3.0-or-later
# The media layer (src/lib/media.lisp, tools/ctil/resolute/unix/media.c) against FFmpeg's own decoder and a known
# picture, in a build
# with FFmpeg (XSPE_WITH_FFMPEG, cmake/ffmpeg.cmake).
if(TARGET FFmpeg::avcodec)
    add_executable(media_ffmpeg ${CMAKE_CURRENT_LIST_DIR}/media_ffmpeg.c
        ${PROJECT_SOURCE_DIR}/tools/ctil/resolute/unix/media.c)
    target_compile_definitions(media_ffmpeg PRIVATE CTIL_PREFIX=${XSPE_PREFIX} CTIL_HAVE_FFMPEG
        "CTIL_ENV_PREFIX=\"KIT_\"")
    target_include_directories(media_ffmpeg PRIVATE ${PROJECT_SOURCE_DIR}/tools/ctil/resolute/common
        ${PROJECT_SOURCE_DIR}/tools/ctil/resolute/unix)
    target_link_libraries(media_ffmpeg PRIVATE FFmpeg::avcodec FFmpeg::swscale)
    add_test(NAME media_ffmpeg COMMAND media_ffmpeg)
endif()
