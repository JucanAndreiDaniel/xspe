# SPDX-License-Identifier: GPL-3.0-or-later
# The command line refuses what it does not take, and says what it runs
# (src/run/cli.lisp, machine.lisp; options.lisp is the machine): an option
# nobody declared (with the declared one it is near), a value that is
# missing, not a number or outside the option's values, a second IMAGE, no
# IMAGE, an option the machine refuses without another, --dump-frames with
# --no-gpu and --control-log without --control; and a setting's file that
# does not open is said (the unix resolute). Each refusal is one line on
# stderr, the only thing the binary writes (no usage text over it), and the
# exit status is 2. --help lists the options in their groups with the
# build's machine and mode; a run's first line says its mode, time and
# scheduler, and --log 0 leaves it out.
# cmake -DCTIL=... -DCC=... -DRT=<resolute dir> -DVKINC=... -DVKLIB=... -DINPUT="files" -DOUT=dir -P options.cmake
include(${CMAKE_CURRENT_LIST_DIR}/../prefix.cmake)
file(MAKE_DIRECTORY ${OUT})
execute_process(COMMAND ${CTIL} --emit ${OUT}/options.c -R unix,vulkan ${ctil_prefix} ${INPUT}
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "ctil --emit failed: ${err}")
endif()
set(flags -std=c99 -ffp-contract=off -O2 -Wall -Wextra -Werror -Wno-unused-variable -Wno-unused-label -Wno-unused-parameter
    -Wno-unused-function -Wno-unused-but-set-variable ${cc_prefix})
execute_process(COMMAND ${CC} ${flags} -I${RT}/common -I${RT}/unix -I${RT}/vulkan -I${VKINC}
        ${OUT}/options.c ${RT}/unix/unix.c ${RT}/unix/media.c ${RT}/vulkan/vulkan.c ${RT}/vulkan/present.c ${VKLIB} -lm -pthread
        -o ${OUT}/options
    ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "compiling the binary failed: ${err}")
endif()
set(failed "")
set(tail "; kit --help lists the options\n")

# refuse(NAME WANT ARG...): the binary run with ARG... writes nothing on stdout, the one line "kit: WANT; kit
# --help lists the options" on stderr, and exits with 2
function(refuse name want)
    execute_process(COMMAND ${CMAKE_COMMAND} -E env --unset=KIT_PRESENT_DUMP --unset=KIT_CONTROL_LOG ${OUT}/options ${ARGN}
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    if(NOT rc EQUAL 2 OR NOT out STREQUAL "" OR NOT err STREQUAL "kit: ${want}${tail}")
        set(failed "${failed}\n  ${name} (${ARGN}): exit ${rc} (wanted 2), stdout [${out}] (wanted none), stderr [${err}], wanted [kit: ${want}${tail}]" PARENT_SCOPE)
    endif()
    message("${name}: ${err}")
endfunction()

refuse("an unknown option near one" "unknown option --bioses (did you mean --bios?)" --bioses x image)
refuse("a letter left out" "unknown option --hedless (did you mean --headless?)" --hedless image)
refuse("a letter left out, a long one" "unknown option --detrministic (did you mean --deterministic?)" --detrministic image)
refuse("a start of one" "unknown option --frame (did you mean --frames?)" --frame 3 image)
refuse("an unknown option near none" "unknown option --zzz" --zzz image)
refuse("an unknown option after the image" "unknown option --bogus" image --bogus)
refuse("a single dash" "unknown option -h" -h)
refuse("not a number" "--frames needs a number, and was given 'abc'" --frames abc image)
refuse("a number with a wrong suffix" "--insns needs a number, and was given '5Q'" --insns 5Q image)
refuse("no number" "--frames needs a number, and the command line ends after it" image --frames)
refuse("no path" "--bios needs a value (FILE), and the command line ends after it" image --bios)
refuse("no setting" "--fs-root needs a value (DIR), and the command line ends after it" image --fs-root)
refuse("under a range" "--cpi takes 1 to 64, and was given 0" --cpi 0 image)
refuse("over a range" "--cpi takes 1 to 64, and was given 65" --cpi 65 image)
refuse("not of a list" "--rdram takes 4 or 8, and was given 5" --rdram 5 image)
refuse("a second image" "a second IMAGE, 'two', after 'one': one IMAGE is taken, and an option's value goes right after the option"
    --alpha one two)
refuse("no image" "no IMAGE given (kit [options] IMAGE)" --alpha)
refuse("no argument" "no IMAGE given (kit [options] IMAGE)")
refuse("the machine's own refusal" "--check compares what --alpha makes, and --alpha is not given" --check 3 image)
refuse("frames to dump and no presenter"
    "--dump-frames (KIT_PRESENT_DUMP) writes the frames the presenter shows, and --no-gpu opens none: no frame would be written"
    --no-gpu --dump-frames ${OUT}/frames image)
refuse("a control log and no control mode"
    "--control-log (KIT_CONTROL_LOG) logs the control mode's pad commands, and --control is not given: nothing would be logged"
    --no-gpu --control-log ${OUT}/control.log image)

# the values at a range's ends, and of a list, are taken
execute_process(COMMAND ${OUT}/options --no-gpu --frames 1 --cpi 64 --rdram 4 image
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0 OR NOT out MATCHES "boot: cpi 64 rdram 4\n" OR NOT err STREQUAL "")
    string(APPEND failed "\n  --cpi 64 --rdram 4: exit ${rc}, stderr [${err}]:\n${out}")
endif()

# a setting's file that does not open is said, with the path, why, and what the run does without it
file(WRITE ${OUT}/pad.txt "press cross\nquit\n")
execute_process(COMMAND ${OUT}/options --no-gpu --control --control-log ${OUT}/no-such-folder/control.log image
    INPUT_FILE ${OUT}/pad.txt OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
set(want "kit: KIT_CONTROL_LOG=${OUT}/no-such-folder/control.log: cannot open it (No such file or directory): the pad commands are not logged\n")
if(NOT rc EQUAL 0 OR NOT err STREQUAL "${want}")
    string(APPEND failed "\n  a control log that does not open: exit ${rc}, stderr [${err}], wanted [${want}]:\n${out}")
endif()
message("a control log that does not open: ${err}")

# --help: exit 0, on stdout, the build's line, the groups, a setting's variable beside its option
execute_process(COMMAND ${OUT}/options --help OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
foreach(want
        "^usage: kit [[]options[]] IMAGE\nthis build: machine none, mode none [(]the build's, -DXSPE_MODE; the machine's modes: none[)]\n"
        "\na run's first line says them, its time and its scheduler: run: machine none, mode none; time paced; guest threads on the deterministic scheduler\n"
        "\n  mode: hle hooks [^\n]*, mle answers [^\n]*, lle runs [^\n]*\n  time: paced [(]the default[)][^\n]*deterministic [(]--deterministic[)][^\n]*\n  guest threads: "
        "\noptions of every machine:\n  --headless "
        "\n  --dump-frames DIR +headless: write each frame shown as DIR/frame-NNNNN.ppm [(]default: none written[)] [[]KIT_PRESENT_DUMP[]]\n"
        "\noptions of this machine:\n  --alpha +a flag\n  --cpi N +a number of a range [(]default 2[)]\n"
        "\nsettings with no option [(]environment variables; an option's is named in [[] []][)]:\n  KIT_VK_DEVICE N "
        "\n  KIT_OPTTEST_RECORD FILE +a setting with no option\n$")
    if(NOT out MATCHES "${want}")
        string(APPEND failed "\n  --help has no match of [${want}]")
    endif()
endforeach()
if(NOT rc EQUAL 0 OR NOT err STREQUAL "")
    string(APPEND failed "\n  --help: exit ${rc} (wanted 0), stderr [${err}]")
endif()
if(failed)
    string(APPEND failed "\n  --help said:\n${out}")
endif()

# a run's first line: the build's machine and mode, the run's time and scheduler; none at --log 0
foreach(case "paced||time paced" "deterministic|--deterministic|time deterministic")
    string(REPLACE "|" ";" parts "${case}")
    list(GET parts 0 name)
    list(GET parts 1 arg)
    list(GET parts 2 time)
    execute_process(COMMAND ${OUT}/options --no-gpu --frames 2 ${arg} image
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    set(line "run: machine none, mode none; ${time}; guest threads on the deterministic scheduler\n")
    string(FIND "${out}" "${line}" at)
    if(NOT rc EQUAL 0 OR NOT at EQUAL 0)
        string(APPEND failed "\n  ${name}: exit ${rc}; the output does not start with [${line}]:\n${out}${err}")
    endif()
    message("${name}: ${out}")
endforeach()
execute_process(COMMAND ${OUT}/options --no-gpu --frames 2 --log 0 image
    OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
if(NOT rc EQUAL 0 OR out MATCHES "run: machine")
    string(APPEND failed "\n  --log 0: exit ${rc}, and the mode line is there:\n${out}${err}")
endif()
if(failed)
    message(FATAL_ERROR "the command line:${failed}")
endif()
message("the command line: 21 refusals, --help and the mode line as wanted")
