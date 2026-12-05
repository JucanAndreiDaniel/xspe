# SPDX-License-Identifier: GPL-3.0-or-later
# The kit's SPU options (src/sys/ps3/main.lisp): --help names --spu-interp and
# --spu-lockstep with their defaults; each, given, is said at boot from the
# recompiler's setting it made (before the image is read: none is needed),
# neither without them; and --spu-lockstep beside --interp or --spu-interp
# is refused, naming the one given: one line on stderr, nothing on stdout,
# exit 2 (the options' refusals, src/run/cli.lisp).
# In a build with host threads (-DHOST=ON, XSPE_THREADS_HOST) --spu-lockstep
# is refused whatever goes with it: each SPU runs on a host thread of its
# own there, and the check keeps one interpreter copy for them all.
# cmake -DKIT=<kit> -DHOST=ON|OFF -P spuopts.cmake
execute_process(COMMAND ${KIT} --help OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
foreach(want "--spu-interp +interpret the SPUs' instructions, the PPU's recompiled [(]default: both recompiled[)]"
             "--spu-lockstep +check every recompiled SPU block against the interpreter, every slot of its state [(]default: off[)]")
    if(NOT "${out}${err}" MATCHES "${want}")
        message(FATAL_ERROR "--help does not match \"${want}\":\n${out}${err}")
    endif()
endforeach()
message("--help: both options, with their defaults")
set(said_interp "run: the SPUs interpreted, the PPU recompiled [(]--spu-interp[)]")
set(said_lockstep "run: every recompiled SPU block checked against the interpreter [(]--spu-lockstep[)]")
set(cases "none" "--spu-interp")
if(HOST)
    execute_process(COMMAND ${KIT} --no-gpu --spu-lockstep no-such-image.elf
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    set(want "kit: --spu-lockstep keeps one interpreter copy for every SPU, and this build runs each SPU on a host thread of its own (XSPE_THREADS_HOST=ON): not run")
    string(FIND "${err}" "${want}" at)
    if(NOT at EQUAL 0 OR NOT rc EQUAL 2 OR NOT out STREQUAL "")
        message(FATAL_ERROR "--spu-lockstep in a build with host threads: exit ${rc} (wanted 2), stdout [${out}], stderr without \"${want}\":\n${err}")
    endif()
    message("--spu-lockstep: refused in a build with host threads (exit ${rc})")
else()
    list(APPEND cases "--spu-lockstep")
endif()
foreach(case ${cases})
    if(case STREQUAL "none")
        set(args "")
    else()
        set(args ${case})
    endif()
    execute_process(COMMAND ${KIT} --no-gpu ${args} no-such-image.elf
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    set(got "")
    if("${out}${err}" MATCHES "${said_interp}")
        list(APPEND got "--spu-interp")
    endif()
    if("${out}${err}" MATCHES "${said_lockstep}")
        list(APPEND got "--spu-lockstep")
    endif()
    if(case STREQUAL "none")
        set(want "")
    else()
        set(want ${case})
    endif()
    if(NOT "${got}" STREQUAL "${want}")
        message(FATAL_ERROR "options ${case}: said at boot \"${got}\", not \"${want}\":\n${out}${err}")
    endif()
    message("options ${case}: said at boot \"${got}\"")
endforeach()
foreach(other --interp --spu-interp)
    execute_process(COMMAND ${KIT} --no-gpu --spu-lockstep ${other} no-such-image.elf
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    set(want "kit: --spu-lockstep checks the recompiled SPU blocks, and ${other} leaves none: not run")
    string(FIND "${err}" "${want}" at)
    if(NOT at EQUAL 0 OR NOT rc EQUAL 2 OR NOT out STREQUAL "")
        message(FATAL_ERROR "--spu-lockstep ${other}: exit ${rc}, without \"${want}\":\n${out}${err}")
    endif()
    message("--spu-lockstep ${other}: refused (exit ${rc})")
endforeach()
