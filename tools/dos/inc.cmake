# SPDX-License-Identifier: GPL-3.0-or-later
# inc.cmake: dosgen.lisp's assembler include, for a build (tools/dosload) and for a release (tools/dist/dist.sh).
# cmake -DCTIL=<ctil> -DOUT=<file> -P inc.cmake
cmake_minimum_required(VERSION 3.28)
get_filename_component(root ${CMAKE_CURRENT_LIST_DIR}/../.. ABSOLUTE)
include(${root}/src/os/dos/decls.cmake)
# the declarations need the packages they name, and no more
set(INPUT ${root}/src/core/package.lisp ${root}/src/lib/package.lisp ${XSPE_DOS_DECLS} ${CMAKE_CURRENT_LIST_DIR}/dosgen.lisp)
include(${root}/tools/isagen/buildgen.cmake)
