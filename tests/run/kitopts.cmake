# SPDX-License-Identifier: GPL-3.0-or-later
# The build's own binary, whatever its machine: a misspelt option, a value
# that is not a number and a command line with no IMAGE are each refused in
# one line on stderr, with nothing on stdout (no usage text over the error)
# and exit status 2, and so are the values and combinations the machine's
# own options do not take (PS1, N64, PS3); --help names the build's machine, its mode and the
# machine's modes; a run's first line says the machine, the mode, the time
# and the scheduler (before the image is read: none is needed).
# cmake -DKIT=<kit> -DMACHINE=ps3 -DMODE=hle "-DMODES=hle;mle;lle" -P kitopts.cmake
set(failed "")
set(tail "; kit --help lists the options\n")
# CASE: the arguments | the line wanted, a regex after "kit: "
foreach(case
        "--bioses;x;no-such-image|unknown option --bioses( [(]did you mean --bios[0-9a-z-]*[?][)])?"
        "--headles;no-such-image|unknown option --headles [(]did you mean --headless[?][)]"
        "--frames;abc;no-such-image|--frames needs a number, and was given 'abc'"
        "--frames|--frames needs a number, and the command line ends after it"
        "--no-gpu|no IMAGE given [(]kit [[]options[]] IMAGE[)]"
        "one-image;another-image|a second IMAGE, 'another-image', after 'one-image': one IMAGE is taken, and an option's value goes right after the option")
    string(REPLACE "|" ";" parts "${case}")
    list(GET parts -1 want)
    list(REMOVE_AT parts -1)
    execute_process(COMMAND ${KIT} ${parts} OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    if(NOT rc EQUAL 2 OR NOT out STREQUAL "" OR NOT err MATCHES "^kit: ${want}${tail}$")
        string(APPEND failed "\n  ${parts}: exit ${rc} (wanted 2), stdout [${out}] (wanted none), stderr [${err}], wanted [kit: ${want}${tail}]")
    endif()
    message("${parts}: ${err}")
endforeach()

# the machine's own: a number outside its option's values, options given for nothing
# (CASE: the arguments, a space between them | the line wanted after "kit: ")
set(own "")
if(MACHINE STREQUAL "ps1")
    set(own
        "--cpi 0 no-such-image|--cpi takes 1 to 64, and was given 0"
        "--cpi 65 no-such-image|--cpi takes 1 to 64, and was given 65"
        "--present-every 0 no-such-image|--present-every takes 1 or more, and was given 0"
        "--raster 2 no-such-image|--raster takes 0 to 1, and was given 2"
        "--raster-check 5 no-such-image|--raster-check compares the VRAM --raster 1 draws, and --raster is 0: nothing would be compared"
        "--no-gpu --raster 1 no-such-image|--raster 1 draws the GPU's primitives on the presenter, and --no-gpu opens none"
        "--exe --bios no-such-bios no-such-image|--exe side-loads IMAGE with the HLE BIOS, and --bios puts a BIOS image in the ROM: give one")
elseif(MACHINE STREQUAL "n64")
    set(own
        "--cpi 0 no-such-image|--cpi takes 1 to 64, and was given 0"
        "--present-every 0 no-such-image|--present-every takes 1 or more, and was given 0"
        "--rdram 5 no-such-image|--rdram takes 4 or 8, and was given 5"
        "--cic 0 no-such-image|--cic takes 1 to 7, and was given 0"
        "--cic 8 no-such-image|--cic takes 1 to 7, and was given 8"
        "--tv 4 no-such-image|--tv takes 1 to 3, and was given 4")
elseif(MACHINE STREQUAL "ps3")
    set(own
        "--quantum 0 no-such-image|--quantum takes 1 or more, and was given 0"
        "--spu-lockstep --interp no-such-image|--spu-lockstep checks the recompiled SPU blocks, and --interp leaves none: not run")
endif()
foreach(case IN LISTS own)
    string(FIND "${case}" "|" at)
    string(SUBSTRING "${case}" 0 ${at} args)
    math(EXPR at "${at} + 1")
    string(SUBSTRING "${case}" ${at} -1 want)
    string(REPLACE " " ";" args "${args}")
    execute_process(COMMAND ${KIT} ${args} OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    if(NOT rc EQUAL 2 OR NOT out STREQUAL "" OR NOT err STREQUAL "kit: ${want}${tail}")
        string(APPEND failed "\n  ${args}: exit ${rc} (wanted 2), stdout [${out}] (wanted none), stderr [${err}], wanted [kit: ${want}${tail}]")
    endif()
    message("${args}: ${err}")
endforeach()

string(REPLACE ";" ", " modes "${MODES}")
execute_process(COMMAND ${KIT} --help OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
set(want "usage: kit [options] IMAGE\nthis build: machine ${MACHINE}, mode ${MODE} (the build's, -DXSPE_MODE; the machine's modes: ${modes})\n")
string(FIND "${out}" "${want}" at)
if(NOT rc EQUAL 0 OR NOT at EQUAL 0 OR NOT err STREQUAL "")
    string(APPEND failed "\n  --help: exit ${rc} (wanted 0), stderr [${err}]; its start is not [${want}]:\n${out}")
endif()
foreach(group "\noptions of every machine:\n" "\nsettings with no option (environment variables; an option's is named in [ ]):\n")
    string(FIND "${out}" "${group}" at)
    if(at EQUAL -1)
        string(APPEND failed "\n  --help has no [${group}]")
    endif()
endforeach()

execute_process(COMMAND ${KIT} --no-gpu --deterministic --frames 1 no-such-image
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
set(want "run: machine ${MACHINE}, mode ${MODE}; time deterministic; guest threads on the deterministic scheduler\n")
string(FIND "${out}" "${want}" at)
if(NOT at EQUAL 0)
    string(APPEND failed "\n  a run (exit ${rc}) does not start with [${want}]:\n${out}${err}")
endif()
message("a run's first line: ${want}")
if(failed)
    message(FATAL_ERROR "the ${MACHINE} binary's command line:${failed}")
endif()
