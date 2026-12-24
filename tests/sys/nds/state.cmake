# SPDX-License-Identifier: GPL-3.0-or-later
# state.cmake - nds_state: a save state goes on as the run it was saved in, in another process, and one with no
# version, or another one, is refused. The run's last ten frames (both screens' hashes) and its state hash must be
# the same with the state loaded in between.
# cmake -DKIT=<kit> -DIMAGE=<card> -DPYTHON=... -DOUT=dir -P state.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})
function(control var commands)
    file(WRITE ${OUT}/commands.txt "${commands}quit\n")
    execute_process(COMMAND ${KIT} --headless --no-gpu --deterministic --control --frame-hashes --state-hash ${IMAGE}
        WORKING_DIRECTORY ${OUT} INPUT_FILE ${OUT}/commands.txt
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc TIMEOUT 60)
    set(${var} "${out}${err}" PARENT_SCOPE)
endfunction()
# the hashes of frames 21-30 and the state's
function(hashes var got)
    string(REGEX MATCHALL "(frame (2[1-9]|30) hash|state hash) [0-9A-F]+" all "${got}")
    list(LENGTH all n)
    if(NOT n EQUAL 11)
        message(FATAL_ERROR "ten frames' hashes and the state's are expected, not ${n}:\n${got}")
    endif()
    set(${var} "${all}" PARENT_SCOPE)
endfunction()
control(whole "run 20\nsave kept.state\nrun 10\n")
control(loaded "run 3\nload kept.state\nrun 10\n")
hashes(want "${whole}")
hashes(have "${loaded}")
if(NOT want STREQUAL have)
    message(FATAL_ERROR "the state loaded goes on another way:\n${want}\n${have}")
endif()
foreach(version 2 4)
    # the version is a 32-bit global of the state: its name, then its size (8 bytes) and value
    execute_process(COMMAND ${PYTHON} -c "
import sys
b = bytearray(open('kept.state', 'rb').read())
i = b.lower().find(b'state_version'); n = b'\\x04' + bytes(7)
j = b.find(n, i)
if i < 0 or j < 0 or j - i > 40: sys.exit('the state holds no version')
b[j + 8] = ${version}
open('other.state', 'wb').write(b)" WORKING_DIRECTORY ${OUT} RESULT_VARIABLE rc ERROR_VARIABLE err)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "the version was not found in the state: ${err}")
    endif()
    control(other "run 3\nload other.state\n")
    if(NOT other MATCHES "is not loaded.*it is of version ${version}, this kit loads version 3\\)")
        message(FATAL_ERROR "a state of version ${version} was not refused by name:\n${other}")
    endif()
endforeach()
message("the state goes on as its run did; versions 2 and 4 are refused")
