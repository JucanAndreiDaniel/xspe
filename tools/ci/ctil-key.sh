#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# ctil-key.sh: what the ctil of the xspe tree in this folder is made from, as one hash: btil's C, ctil's CMake/Lisp/resolute headers,
# the cmake files that affect ctil's build, and each src/ file named by ctil's CMakeLists/host.cmake/grv scripts
C=$(git grep -hE 'cmake/[A-Za-z0-9_/.-]+\.(cmake|lisp|c)' HEAD -- tools/ctil/CMakeLists.txt tools/ctil/host.cmake 2>/dev/null \
  | sed 's/#.*//' | grep -oE 'cmake/[A-Za-z0-9_/.-]+\.(cmake|lisp|c)' | sort -u || true)
G=$(printf '%s\n' $C | grep '\.lisp$' || true)
P=$(git grep -hoE 'src/[A-Za-z0-9_/.-]+\.(lisp|c|h)' HEAD -- tools/ctil/CMakeLists.txt tools/ctil/host.cmake $G 2>/dev/null | sort -u || true)
H=$(git grep -hoE '#include[[:space:]]+"[A-Za-z0-9_.-]+"' HEAD -- tools/btil/src tools/ctil/resolute/common/ctilrt.h 2>/dev/null \
  | sed -E 's/.*"([^"]+)"/\1/' | sort -u || true)
R=$({
  git grep -hE 'resolute/[A-Za-z0-9_/.-]+\.(h|c|inc)' HEAD -- tools/ctil/CMakeLists.txt 2>/dev/null \
    | sed 's/#.*//' | grep -oE 'resolute/[A-Za-z0-9_/.-]+\.(h|c|inc)' | sed 's#^#tools/ctil/#'
  for h in $H; do
    printf 'tools/ctil/resolute/common/%s\ntools/ctil/resolute/vulkan/%s\n' "$h" "$h"
  done
} | sort -u || true)
git ls-tree -r HEAD -- \
  tools/btil \
  tools/ctil/CMakeLists.txt tools/ctil/host.cmake tools/ctil/host tools/ctil/lisp tools/ctil/src \
  CMakeLists.txt \
  cmake/buildmodel.cmake cmake/compilercheck.cmake cmake/costauto.cmake cmake/ctilcache.cmake \
  cmake/hostcpu.c cmake/hostcpu.cmake cmake/hostisa.cmake cmake/xccid.cmake \
  $C $R $P | sha256sum | cut -c1-32
