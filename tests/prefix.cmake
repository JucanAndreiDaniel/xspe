# SPDX-License-Identifier: GPL-3.0-or-later
# The C prefix of the generated code (ctil --prefix): -DPREFIX=<name> (the
# XSPE_PREFIX setting), default kit. Included by the scripts that emit and
# compile C: ctil_prefix holds ctil's arguments, cc_prefix the compiler's
# (for the generated C and the resolutes compiled with it).
if(NOT PREFIX)
    set(PREFIX kit)
endif()
string(TOUPPER ${PREFIX} prefix_env)
set(ctil_prefix --prefix ${PREFIX})
set(cc_prefix -DCTIL_PREFIX=${PREFIX} "-DCTIL_ENV_PREFIX=\"${prefix_env}_\"")
