# SPDX-License-Identifier: GPL-3.0-or-later
# zlib (zlib license) as the static library xspe_zlib, from the release source cpmfile.json pins (zlib_SOURCE_DIR),
# after ScarletNX's cmake/zlib.cmake: FFmpeg's PNG decoder calls its inflate. Static, as libz.a in a folder of its own
# that FFmpeg's configure finds with -lz (cmake/ffmpeg.cmake).
add_library(xspe_zlib STATIC
    "${zlib_SOURCE_DIR}/adler32.c" "${zlib_SOURCE_DIR}/compress.c" "${zlib_SOURCE_DIR}/crc32.c"
    "${zlib_SOURCE_DIR}/deflate.c" "${zlib_SOURCE_DIR}/infback.c" "${zlib_SOURCE_DIR}/inffast.c"
    "${zlib_SOURCE_DIR}/inflate.c" "${zlib_SOURCE_DIR}/inftrees.c" "${zlib_SOURCE_DIR}/trees.c"
    "${zlib_SOURCE_DIR}/uncompr.c" "${zlib_SOURCE_DIR}/zutil.c" "${zlib_SOURCE_DIR}/gzclose.c"
    "${zlib_SOURCE_DIR}/gzlib.c" "${zlib_SOURCE_DIR}/gzread.c" "${zlib_SOURCE_DIR}/gzwrite.c")
target_include_directories(xspe_zlib SYSTEM PUBLIC "${zlib_SOURCE_DIR}")
# what zlib's own configure finds: gz*.c's read, write and close
target_compile_definitions(xspe_zlib PRIVATE Z_HAVE_UNISTD_H)
target_compile_options(xspe_zlib PRIVATE -w)
# position independent: FFmpeg is built with --enable-pic
set(xspe_zlib_lib_dir "${PROJECT_BINARY_DIR}/zlib/lib")
set_target_properties(xspe_zlib PROPERTIES OUTPUT_NAME z POSITION_INDEPENDENT_CODE ON
                                           ARCHIVE_OUTPUT_DIRECTORY "$<1:${xspe_zlib_lib_dir}>")
