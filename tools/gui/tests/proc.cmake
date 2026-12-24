# SPDX-License-Identifier: GPL-3.0-or-later
# make check: execute_process through proc.c (its pipes, its status, a folder, the null device), against what
# cmake prints (proc.txt). sh is the command, so it runs on POSIX systems.
execute_process(COMMAND sh -c "echo out; echo err 1>&2; exit 3" OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE r)
message("[${o}] [${e}] ${r}")
execute_process(COMMAND sh -c "pwd" WORKING_DIRECTORY / OUTPUT_VARIABLE o RESULT_VARIABLE r)
message("[${o}] ${r}")
execute_process(COMMAND sh -c "cat; echo end" OUTPUT_VARIABLE o)
message("[${o}]")
# the folders that -E make_directory makes, parents too, take their mode from the umask alone
execute_process(COMMAND sh -c "umask 022; t=$(mktemp -d) && cd \"$t\" && \"$0\" -E make_directory d/e && ls -ld d d/e | cut -c1-10; rm -r \"$t\""
	${CMAKE_COMMAND} OUTPUT_VARIABLE o)
message("[${o}]")
