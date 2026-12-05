# SPDX-License-Identifier: GPL-3.0-or-later
# The weak-locks switch (cmake/switch.cmake): on in an hle build that has host
# threads, off in mle and lle and without host threads; ON given where it
# cannot be is refused naming both values.
# cmake -DSRC=<source tree> -DOUT=<scratch dir> -P weakswitch.cmake
cmake_minimum_required(VERSION 3.28)
set(proj ${SRC}/tests/core/weakswitch)
set(failed "")
# CASE: name; -D arguments; the run ok (1) or refused (0); the output wanted
macro(check name args ok want)
    set(dir ${OUT}/${name})
    file(REMOVE_RECURSE ${dir})
    file(MAKE_DIRECTORY ${dir})
    execute_process(COMMAND ${CMAKE_COMMAND} -S ${proj} -B ${dir} -DXSPE_SRC=${SRC} ${args}
        OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    set(all "${out}${err}")
    string(REGEX REPLACE "[ \t\n]+" " " flat "${all}")
    if(${ok} AND NOT rc EQUAL 0)
        string(APPEND failed "\n  ${name}: configure failed (${rc}): ${all}")
    elseif(NOT ${ok} AND rc EQUAL 0)
        string(APPEND failed "\n  ${name}: configured, and should be refused: ${all}")
    elseif(NOT flat MATCHES "${want}")
        string(APPEND failed "\n  ${name}: no \"${want}\" in: ${all}")
    endif()
    message(STATUS "${name}: done")
endmacro()

check(hle-threads "-DTEST_MACHINE_THREADS=ON" 1 "weak-locks ON, from the hle preset")
check(hle-no-threads "" 1 "weak-locks OFF, from the hle preset")
check(mle "-DTEST_MACHINE_THREADS=ON;-DXSPE_MODE=mle" 1 "weak-locks OFF, from the mle preset")
check(lle "-DTEST_MACHINE_THREADS=ON;-DXSPE_MODE=lle" 1 "weak-locks OFF, from the lle preset")
check(hle-off "-DTEST_MACHINE_THREADS=ON;-DXSPE_WEAK_LOCKS=OFF" 1 "weak-locks OFF, from -DXSPE_WEAK_LOCKS")
check(mle-on "-DTEST_MACHINE_THREADS=ON;-DXSPE_MODE=mle;-DXSPE_WEAK_LOCKS=ON" 0
    "XSPE_WEAK_LOCKS=ON with XSPE_MODE=mle: only an hle build weakens the machine lock")
check(lle-on "-DTEST_MACHINE_THREADS=ON;-DXSPE_MODE=lle;-DXSPE_WEAK_LOCKS=ON" 0
    "XSPE_WEAK_LOCKS=ON with XSPE_MODE=lle: only an hle build weakens the machine lock")
check(no-threads-on "-DXSPE_WEAK_LOCKS=ON" 0
    "XSPE_WEAK_LOCKS=ON with XSPE_THREADS_HOST=OFF: without host threads there is no machine lock to weaken")
if(failed)
    message(FATAL_ERROR "the weak-locks switch:${failed}")
endif()
message(STATUS "the weak-locks switch: every case as wanted")
