#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# A `cmake -LH` listing (or `gui --options`) without its values and without what
# only some hosts have: CMAKE_INSTALL_PREFIX and CMAKE_OSX_* (CMake's own, from project()), XSPE_X11_DISPLAY (an X11
# window host), XSPE_WAYLAND_CLIENT_LIB (Linux) and XSPE_PCICONF (FreeBSD): "// doc" and "NAME:TYPE" lines (tests/options/golden.sh)
awk '/^\/\/ / { doc = $0; next }
     /^[A-Za-z_0-9]+:[A-Z]+=/ { split($0, p, "="); if (p[1] != "CMAKE_INSTALL_PREFIX:PATH" && p[1] !~ /^(CMAKE_OSX_|XSPE_X11_DISPLAY:|XSPE_WAYLAND_CLIENT_LIB:|XSPE_PCICONF:)/) print doc "\n" p[1]; doc = "" }'
