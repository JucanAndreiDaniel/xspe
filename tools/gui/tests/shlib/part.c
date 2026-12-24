/* SPDX-License-Identifier: GPL-3.0-or-later
   tests/shlib.sh: the shared library; CMake defines <target>_EXPORTS for one */
#ifndef the_part_EXPORTS
#error the_part_EXPORTS is not defined
#endif
int part(void) { return PART; }
