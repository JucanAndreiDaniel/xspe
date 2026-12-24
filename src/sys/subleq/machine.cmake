# SPDX-License-Identifier: GPL-3.0-or-later
# SUBLEQ as a machine (src/sys/subleq/README.md): the first model of
# XSPE_SUBLEQ_MODELS runs a program of number files ([SQRUN]'s form), its
# output the binary's standard output, its input a file. No GPU, no display,
# no HLE, no recompiler: the interpreter runs it.
# the machine's short name, its maker and its kind, for the front ends (docs/machines.md, "The names")
set(XSPE_MACHINE_NAME "SUBLEQ")
set(XSPE_MACHINE_KIND program)
set(XSPE_GUESTS subleq)
set(XSPE_MACHINE_MODES lle)
set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/main.lisp)
# for a host that gives guest memory a window of addresses: the cells start at 256 MiB (+sq-base+), 128 MiB of them at
# most (sq64), and staging is the window's top sixteenth (src/lib/util.lisp)
set(XSPE_MACHINE_MEM_WINDOW 536870912)
