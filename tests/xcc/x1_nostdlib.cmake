# SPDX-License-Identifier: GPL-3.0-or-later
# X1 verification: cbcaot_exe on Linux is a freestanding -nostdlib static-PIE ELF64 runtime at vaddr 0 with
# zero system libc.a / dynamic linker / DT_NEEDED dependencies (tools/cbcaot/linux_rt.c + linux_rt.ld),
# ready for elfexe.lisp to slide above any image size.
# cmake -DRUNTIME=$<TARGET_FILE:cbcaot_exe> -DPYTHON=${Python3_EXECUTABLE} -P x1_nostdlib.cmake
cmake_minimum_required(VERSION 3.28)
if(NOT EXISTS "${RUNTIME}")
    message(FATAL_ERROR "cbcaot_exe not found at ${RUNTIME}")
endif()
execute_process(COMMAND "${PYTHON}" -c [=[
import struct, sys
from pathlib import Path

p = Path(sys.argv[1])
b = p.read_bytes()
assert b[:4] == b"\x7fELF" and b[4] == 2 and b[5] == 1, "not little-endian ELF64"
e_type, e_mach, _, e_entry, e_phoff, e_shoff, _, _, e_phentsz, e_phnum, e_shentsz, e_shnum, _ = struct.unpack_from(
    "<HHIQQQIHHHHHH", b, 16
)
assert e_type == 3, f"expected static-PIE ET_DYN (3), got {e_type}"
assert e_phentsz == 56 and e_phnum >= 2
lo = 1 << 64
load_filesz = 0
for i in range(e_phnum):
    pt, pf, poff, pvaddr, _, pfsz, pmsz, palign = struct.unpack_from("<IIQQQQQQ", b, e_phoff + 56 * i)
    assert pt != 3, "unexpected PT_INTERP in freestanding static-PIE cbcaot_exe"
    if pt == 2:
        # PT_DYNAMIC must have zero DT_NEEDED entries
        pos = 0
        while pos + 16 <= pfsz:
            d_tag, _ = struct.unpack_from("<QQ", b, poff + pos)
            if d_tag == 0:
                break
            assert d_tag != 1, "unexpected DT_NEEDED in freestanding static-PIE cbcaot_exe"
            pos += 16
    elif pt == 1:
        lo = min(lo, pvaddr)
        load_filesz += pfsz
        assert palign >= 0x4000, f"expected >= 16 KiB segment alignment, got 0x{palign:x}"
        assert (pvaddr % palign) == (poff % palign), f"incongruent PT_LOAD vaddr=0x{pvaddr:x} off=0x{poff:x} align=0x{palign:x}"
assert lo == 0, f"expected static-PIE base 0, got 0x{lo:x}"
assert load_filesz < 256 * 1024, f"freestanding PT_LOAD unexpectedly large: {load_filesz} bytes"

rel_type_for = {62: 8, 183: 1027, 243: 3}
want_rel = rel_type_for.get(e_mach, 0)

# Scan SHT_SYMTAB and SHF_ALLOC SHT_RELA: must define required runtime symbols, zero libc symbols,
# and only R_*_RELATIVE dynamic relocations.
syms = set()
nrel = 0
for i in range(e_shnum):
    sh = e_shoff + e_shentsz * i
    sh_name, sh_type, sh_flags, _, sh_off, sh_sz, sh_link = struct.unpack_from("<IIQQQQI", b, sh)
    if sh_type == 2:
        str_off, = struct.unpack_from("<Q", b, e_shoff + e_shentsz * sh_link + 24)
        for j in range(sh_sz // 24):
            st_name, = struct.unpack_from("<I", b, sh_off + 24 * j)
            end = b.index(0, str_off + st_name)
            syms.add(b[str_off + st_name : end].decode("ascii", "replace"))
    elif (sh_flags & 2) and sh_type == 9:
        raise AssertionError("unexpected SHF_ALLOC SHT_REL section in cbcaot_exe")
    elif (sh_flags & 2) and sh_type == 4:
        for j in range(sh_sz // 24):
            _, r_info, _ = struct.unpack_from("<QQq", b, sh_off + 24 * j)
            rt = r_info & 0xFFFFFFFF
            if rt != 0:
                assert rt == want_rel, f"unexpected dynamic relocation type {rt} (want {want_rel})"
                nrel += 1
for req in ("_start", "aot_rec_step", "cbc_aot_link", "cbc_aot_call", "aot_cbc_sys"):
    assert req in syms, f"missing required runtime symbol {req}"
for bad in ("__libc_start_main", "__glibc_fatal", "_dl_start"):
    assert bad not in syms, f"found system libc symbol {bad} in freestanding cbcaot_exe"
print(f"OK: freestanding static-PIE cbcaot_exe ({len(b)} bytes, base 0x{lo:x}, {nrel} RELATIVE relocs, {len(syms)} symbols, 0 libc deps)")
]=] "${RUNTIME}" OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "x1_nostdlib verification failed (${rc}):\n${out}${err}")
endif()
