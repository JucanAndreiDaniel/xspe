# SPDX-License-Identifier: GPL-3.0-or-later
# Read the ban table -DT=<file> (bans.cmake: a malformed one must fail with its line and value).
include(${SRC}/cmake/vkbans.cmake)
xspe_vk_bans_read(${T} x)
