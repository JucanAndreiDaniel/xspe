# SPDX-License-Identifier: GPL-3.0-or-later
# Regression test for #4827: cbcaot keeps its static-PIE runtime at 0x70000000 for small images and slides it
# cleanly above large images (> 0x70000000), emitting a static ET_EXEC with zero PT_DYNAMIC/PT_INTERP and
# congruent PT_LOAD segments.
# cmake -DXCC=... -DSRC=tests/xcc/runtime_above_image.c -DPYTHON=... -DOUT=... -P runtime_above_image.cmake
cmake_minimum_required(VERSION 3.28)
file(MAKE_DIRECTORY "${OUT}")

function(check_case name extra_flag min_first_load min_entry want_out)
    set(exe "${OUT}/${name}")
    execute_process(COMMAND ${CMAKE_COMMAND} -E env PATH=/nonexistent "${XCC}" ${extra_flag} -o "${exe}" "${SRC}"
        OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "${name}: xcc -o failed (${rc}):\n${o}${e}")
    endif()
    execute_process(COMMAND "${PYTHON}" -c [=[
import struct, sys
from pathlib import Path

b = Path(sys.argv[1]).read_bytes()
min_first = int(sys.argv[2], 0)
min_entry = int(sys.argv[3], 0)
assert b[:4] == b"\x7fELF" and b[4] == 2 and b[5] == 1, "not little-endian ELF64"
e_type, _, _, e_entry, e_phoff, _, _, _, e_phentsz, e_phnum = struct.unpack_from("<HHIQQQIHHH", b, 16)
assert e_type == 2, f"expected static ET_EXEC (2), got {e_type}"
assert e_phentsz == 56 and e_phnum >= 4
assert e_entry >= min_entry, f"expected e_entry >= 0x{min_entry:x}, got 0x{e_entry:x}"
loads = []
for i in range(e_phnum):
    pt, pf, poff, pvaddr, _, pfsz, pmsz, palign = struct.unpack_from("<IIQQQQQQ", b, e_phoff + 56 * i)
    assert pt not in (2, 3, 0x6474e552), f"unexpected dynamic/interp/relro phdr 0x{pt:x}"
    if pt == 1:
        assert (pvaddr % palign) == (poff % palign), f"incongruent PT_LOAD vaddr=0x{pvaddr:x} off=0x{poff:x} align=0x{palign:x}"
        assert pvaddr >= min_first, f"PT_LOAD at 0x{pvaddr:x} below expected minimum 0x{min_first:x}"
        loads.append((pvaddr, pvaddr + pmsz))
assert len(loads) >= 4, f"expected >= 4 PT_LOAD segments, got {len(loads)}"
print(f"OK {sys.argv[1]}: ET_EXEC e_entry=0x{e_entry:x} first_load=0x{loads[0][0]:x} last_end=0x{loads[-1][1]:x}")
]=] "${exe}" "${min_first_load}" "${min_entry}" OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "${name}: ELF inspection failed (${rc}):\n${o}${e}")
    endif()
    execute_process(COMMAND "${exe}" OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0 OR NOT o STREQUAL "${want_out}" OR NOT e STREQUAL "")
        message(FATAL_ERROR "${name}: run failed (rc=${rc}):\nstdout: ${o}\nstderr: ${e}\nwant: ${want_out}")
    endif()
endfunction()

check_case(small_img "-DSMALL_IMG" "0x60000000" "0x70000000"
    "runtime_above_image: ok words=1024 tail=deadbeef87654321 qsort=10,40\n")
check_case(big_194g "" "0x7BF00000" "0x7BF00000"
    "runtime_above_image: ok words=260000000 tail=deadbeef87654321 qsort=10,40\n")
