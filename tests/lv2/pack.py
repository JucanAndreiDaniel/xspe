#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The packer tools/lv2/lv2pack.py on a program made here, of 8 bytes of code: the SELF and the package are the bytes
they were when our PS3 kit (hle and mle) started both forms of the first program and ps3dev's pkg listed the package;
their parts are where the headers say; what is no program for LV2 is refused, and by what.
usage: pack.py LV2PACK.py OUTDIR"""
import hashlib
import os
import struct
import subprocess
import sys

SELF = 'b39b1d03beab86428049ab1ca7f636c4774313be0d16c63dfa98c93371f631b1'
PKG = 'f91fc1030c7b579df6f386fe0a9358a2a6d5f2f65ab4dc90f1e32bdc9dcc9d23'


KINDS = (1, 1, 1, 1, 0, 7, 0x60000001, 0x60000002)
FLAGS = (5, 6, 0x00400004, 0x00600006, 0x06600006, 4, 0, 0)


def elf(kinds=KINDS, machine=21, entry=0x10000000, least=0x400, bss=0):
    """a program of the headers KINDS: code, data, the constants with the entry's descriptor, data, the empty segment as
    the linker leaves it, the thread-local image, the two parameters; LEAST bytes of the constants are in the file; BSS
    extra zero-filled bytes are added to the last data segment"""
    code = struct.pack('>II', 0x38600000, 0x4E800020)       # li r3,0; blr
    params = struct.pack('>IIIIiIII', 0x20, 0x13BCC5F6, 0x9000, 0x192001, 1001, 0x100000, 0x100000, 0)
    prx = struct.pack('>IIIIIIIIHHI', 0x28, 0x1B434CEC, 2, 0, 0, 0, 0, 0, 0x101, 0, 0)
    place = {1: iter(((0, 0x10000, 0x800, 0x800), (0x1000, 0x20000, 0x400, 0x400),
                      (0x2000, 0x10000000, least, least), (0x3000, 0x10010000, 0x400, 0x400 + bss))),
             0: iter(((0, 0, 0, 0),)), 7: iter(((0x1400, 0x20400, 0, 8),)),
             0x60000001: iter(((0x320, 0x10320, 0x20, 0x20),)), 0x60000002: iter(((0x340, 0x10340, 0x28, 0x28),))}
    heads = b''
    for k in kinds:
        off, at, fsize, msize = next(place[k])
        heads += struct.pack('>IIQQQQQQ', k, FLAGS[KINDS.index(k)] if k != 1 else 5, off, at, at, fsize,
                             msize, 8 if k in (7, 0) else 0x10000)
    head = b'\x7fELF\x02\x02\x01' + bytes(9)
    head += struct.pack('>HHIQQQIHHHHHH', 2, machine, 1, entry, 0x40, 0, 2, 0x40, 56, len(kinds), 0x40, 0, 0)
    text = (head + heads).ljust(0x300, b'\0') + code
    text = text.ljust(0x320, b'\0') + params + prx
    return (text.ljust(0x2000, b'\0') + struct.pack('>II', 0x10300, 0x10008000)).ljust(0x3400, b'\0')


def main(pack, out):
    os.makedirs(out, exist_ok=True)
    bad = []

    def run(name, data, *args):
        src, dst = os.path.join(out, name + '.elf'), os.path.join(out, name + '.out')
        with open(src, 'wb') as f:
            f.write(data)
        if os.path.exists(dst):
            os.remove(dst)
        r = subprocess.run([sys.executable, pack, *args, src, dst], capture_output=True, text=True)
        made = None
        if os.path.exists(dst):
            with open(dst, 'rb') as f:
                made = f.read()
        return r.returncode, r.stderr, made

    def check(ok, what):
        if not ok:
            bad.append(what)

    pkg = ('pkg', '--id', 'XSPE00001', '--title', 'A test')
    src_chk = os.path.join(out, 'check.elf')
    with open(src_chk, 'wb') as f:
        f.write(elf())
    rc_chk = subprocess.run([sys.executable, pack, 'check', src_chk], capture_output=True, text=True)
    check(rc_chk.returncode == 0 and 'of 213 MiB' in rc_chk.stdout,
          f'check: status {rc_chk.returncode}, out "{rc_chk.stdout.strip()}", err "{rc_chk.stderr.strip()}"')
    src_big = os.path.join(out, 'toobig.elf')
    with open(src_big, 'wb') as f:
        f.write(elf(bss=214 << 20))
    rc_big = subprocess.run([sys.executable, pack, 'check', src_big], capture_output=True, text=True)
    check(rc_big.returncode == 1 and '80010004' in rc_big.stderr and 'past the 213 MiB' in rc_big.stderr,
          f'check toobig: status {rc_big.returncode}, err "{rc_big.stderr.strip()}"')
    rc, err, s = run('self', elf(), 'self')
    check(rc == 0, f'self: {err}')
    if rc == 0:
        revision, kind = struct.unpack_from('>HH', s, 8)
        data, = struct.unpack_from('>Q', s, 0x10)
        check((s[:4], revision, kind) == (b'SCE\0', 0x8000, 1), 'self: not the header of a debug SELF')
        want = bytearray(elf())
        want[7], want[0x33] = 0x66, 1
        struct.pack_into('>IIQQQQQQ', want, 0x40 + 56 * 4, 1, 0x06600006, 0, 0, 0, 0, 0, 0x10000)
        check(s[data:] == bytes(want), 'self: the ELF in it is not the program with the OS/ABI, flags and empty segment of LV2')
        at, = struct.unpack_from('>Q', s, 0x48)
        check(at == 0x290, f'self: the segment table is at {at:#x}, not 0x290')
        got = hashlib.sha256(s).hexdigest()
        check(got == SELF, f'self: other bytes, sha256 {got}')
    rc, err, p = run('pkg', elf(), *pkg)
    check(rc == 0, f'pkg: {err}')
    if rc == 0:
        size, = struct.unpack_from('>Q', p, 0x18)
        check(p[:4] == b'\x7fPKG' and size == len(p), f'pkg: its header says {size} bytes, it has {len(p)}')
        got = hashlib.sha256(p).hexdigest()
        check(got == PKG, f'pkg: other bytes, sha256 {got}')
    for name, data, args, why in (
            ('noelf', b'MZ' + bytes(100), ('self',), 'no 64-bit big-endian ELF'),
            ('x86', elf(machine=62), ('self',), 'machine 62'),
            ('noparam', elf(kinds=KINDS[:6] + KINDS[7:]), ('self',), 'no process parameters'),
            ('noprx', elf(kinds=KINDS[:7]), ('self',), 'no module parameters'),
            ('five', elf(kinds=(1, 1, 1) + KINDS[6:]), ('self',), 'table at 0x1f0 of the SELF, and 0x200 is the least'),
            ('five', elf(kinds=(1, 1, 1) + KINDS[6:]), pkg, '5 program headers'),
            ('small', elf(least=0x3FF), ('self',), 'at 0x10000000 has 0x3ff bytes in the file, and 0x400 is the least'),
            ('toobig', elf(bss=214 << 20), ('self',), 'past the 213 MiB LV2 gives a program (80010004 CELL_ENOMEM)'),
            ('toobigpkg', elf(bss=214 << 20), pkg, 'past the 213 MiB LV2 gives a program (80010004 CELL_ENOMEM)'),
            ('noentry', elf(entry=0x20000000), ('self',), 'the entry 0x20000000'),
            ('badid', elf(), ('pkg', '--id', 'xspe1', '--title', 'A test'), '--id xspe1'),
            ('longtitle', elf(), ('pkg', '--id', 'XSPE00001', '--title', 'x' * 128), 'room for 128'),
            ('badfile', elf(), (*pkg, '--file', '../up=/dev/null'), '--file ../up')):
        rc, err, made = run(name, data, *args)
        check(rc == 1 and why in err and made is None, f'{name}: status {rc}, "{err.strip()}", where "{why}" was due')
    for b in bad:
        print(b)
    print('FAIL' if bad else 'PASS')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(*sys.argv[1:]))
