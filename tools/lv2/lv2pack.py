#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""lv2pack.py: a program for the PS3's GameOS (a kit of XSPE_PLATFORM=lv2) as the files a console takes.

  lv2pack.py check PROGRAM.elf
  lv2pack.py self PROGRAM.elf OUT.self
  lv2pack.py pkg --id XSPE00001 --title TITLE [--icon ICON0.PNG] [--file NAME=PATH]... PROGRAM.elf OUT.pkg

check: says the loaded segments' memory of a program that a console takes, and why not of another; self and pkg refuse
the same ones. self: a debug SELF, the ELF in the clear behind a header that says so (revision bit 0x8000). It is not signed and
needs no key; there is none here. pkg: the package that installs the program on the home menu as TITLE, its folder
/dev_hdd0/game/ID, with PARAM.SFO, the icon and each --file as USRDIR/NAME. Its EBOOT.BIN is a debug SELF of the kind
packages hold (NPDRM, free). The same input gives the same bytes: no date and nothing random is in them.

PS3HEN 4.92 refuses a debug SELF; Evilnat 4.93 CFW (PEX) and our own PS3 kit start it.

The layouts are those that src/sys/ps3/loader/{self,pkg,psf}.lisp read, and [PSL1GHT] tools/fself, tools/sfo_pkg and
tools/ps3py (MIT) for the fields no reader of ours looks at (docs/refs.md).
"""
import argparse
import hashlib
import re
import struct
import sys

PT_NULL, PT_LOAD, PT_PROC_PARAM, PT_PRX_PARAM = 0, 1, 0x60000001, 0x60000002
AUTH_ID = 0x1010000001000003        # a program of the user's
VENDOR_ID = 0x01000002
APP, NPDRM_APP = 4, 8               # the program types: started by itself, installed by a package
NPD_FREE = 3
# What a console with PS3HEN 3.4.0 asks of a program ([PS3HEN] payload/modulespatch.c, facts only). It takes its patches
# out of LV2 while a SELF is decrypted only when the 64-bit word at 0x48 of the SELF's header, the place of its segment
# table, is 0x200 or more, or 0x130 (post_lv1_call_99_wrapper); the table comes after the program headers, so that is
# six of them or more. One went off as it loaded a program of five. And it reads 0x400 bytes of a segment, whatever its
# size (modules_patching).
SEGMENTS_AT_LEAST, SEGMENTS_AT_ALSO, SEGMENT_LEAST = 0x200, 0x130, 0x400
# GameOS maps each PT_LOAD segment in 64 KiB pages out of a program's ~213 MiB user memory budget (0x0D500000 in
# src/sys/ps3/space.lisp); a program whose segments exceed it is refused before its first instruction with 80010004
# (CELL_ENOMEM, #4709).
PAGE_SIZE = 0x10000
MAX_MEM = 213 << 20
# the first digest of a SELF's file digest header, the same for every program ([PSL1GHT] tools/fself)
DIGEST_CONSTANT = bytes.fromhex('627cb1808ab938e32c8c091708726a579e2586e4')


class Refused(Exception):
    """what the input is not, for the user"""


def align(n, to):
    return (n + to - 1) // to * to


def padded(b, to):
    return b + bytes(align(len(b), to) - len(b))


def segments_at(count):
    """where a SELF has its segment table when the program has COUNT program headers"""
    return align(0x90 + 0x40 + 56 * count, 16)


def segment_memory(heads):
    """(code_bytes, data_bytes) of all non-empty PT_LOAD segments, rounded up to 64 KiB LV2 pages"""
    code = data = 0
    for t, flags, _, vaddr, _, _, memsz, _ in heads:
        if t == PT_LOAD and memsz:
            span = align((vaddr & (PAGE_SIZE - 1)) + memsz, PAGE_SIZE)
            if flags & 1:
                code += span
            else:
                data += span
    return code, data


def program(elf, max_mem=MAX_MEM):
    """ELF checked to be a program LV2 loads -> its bytes with the header a PS3's program has, its program headers"""
    if elf[:6] != b'\x7fELF\x02\x02' or len(elf) < 0x40:
        raise Refused('no 64-bit big-endian ELF')
    kind, machine = struct.unpack_from('>HH', elf, 0x10)
    if (kind, machine) != (2, 21):
        raise Refused(f'ELF type {kind} for machine {machine}, not an executable (2) for 64-bit PowerPC (21)')
    entry, phoff = struct.unpack_from('>QQ', elf, 0x18)
    size, count = struct.unpack_from('>HH', elf, 0x36)
    if size != 56 or phoff != 0x40 or phoff + size * count > len(elf):
        raise Refused(f'{count} program headers of {size} bytes at {phoff:#x}')
    heads = [struct.unpack_from('>IIQQQQQQ', elf, phoff + size * i) for i in range(count)]
    for t, what in ((PT_PROC_PARAM, 'process parameters (.sys_proc_param)'),
                    (PT_PRX_PARAM, 'module parameters (.sys_proc_prx_param)')):
        if t not in [h[0] for h in heads]:
            raise Refused(f'no {what}: it is not linked with tools/ctil/resolute/lv2/lv2.ld')
    for t, _, off, vaddr, _, filesz, memsz, _ in heads:
        if off + filesz > len(elf) or vaddr + memsz > 1 << 32:
            raise Refused(f'a segment of type {t:#x} past the end of the file or of 4 GiB')
        if t == PT_LOAD and memsz and filesz < SEGMENT_LEAST:
            raise Refused(f'the loaded segment at {vaddr:#x} has {filesz:#x} bytes in the file, and {SEGMENT_LEAST:#x} '
                          'is the least: PS3HEN reads that much of each')
    at = segments_at(count)
    if at < SEGMENTS_AT_LEAST and at != SEGMENTS_AT_ALSO:
        raise Refused(f'{count} program headers put the segment table at {at:#x} of the SELF, and {SEGMENTS_AT_LEAST:#x} '
                      'is the least: under it PS3HEN leaves its patches in LV2 while the program loads')
    if not any(h[0] == PT_LOAD and h[3] <= entry <= h[3] + h[5] - 8 for h in heads):
        raise Refused(f'the entry {entry:#x} is no descriptor in a loaded segment')
    code, data = segment_memory(heads)
    total = code + data
    if total > max_mem:
        mib = 1 << 20
        raise Refused(
            f'loaded segments want {total / mib:.1f} MiB ({code / mib:.1f} code, {data / mib:.1f} data), '
            f'past the {max_mem // mib} MiB LV2 gives a program (80010004 CELL_ENOMEM)')
    out = bytearray(elf)
    out[7] = 0x66                                   # the OS/ABI: LV2
    struct.pack_into('>I', out, 0x30, 1)            # the entry is a descriptor, whatever ABI is behind it
    for i, h in enumerate(heads):
        if h[0] == PT_NULL and h[1]:                # the empty segment, which the linker does not make (lv2.ld)
            heads[i] = (PT_LOAD, h[1], 0, 0, 0, 0, 0, 0x10000)
            struct.pack_into('>IIQQQQQQ', out, phoff + size * i, *heads[i])
    return bytes(out), heads


def debug_self(elf, content_id=None):
    """the debug SELF of ELF; with CONTENT_ID the kind a package installs"""
    elf, heads = program(elf)
    n = len(heads)
    shoff, = struct.unpack_from('>Q', elf, 0x28)
    at_prog, at_elf = 0x70, 0x90
    at_segs = segments_at(n)
    at_version = at_segs + 32 * n
    at_control = at_version + 0x30
    digest = hashlib.sha1(elf).digest()
    control = struct.pack('>IIQ', 1, 0x30, 1) + bytes(0x20)
    control += struct.pack('>IIQ', 2, 0x40, 1 if content_id else 0) + DIGEST_CONSTANT + digest + bytes(8)
    if content_id:
        d = digest[:16]
        npd = struct.pack('>4sIII48s', b'NPD\0', 1, NPD_FREE, 1, content_id.encode('ascii'))
        npd += d + bytes(b ^ 0xFF for b in d) + bytes(b ^ 0x55 for b in d[:15]) + bytes([d[15] ^ 0x54])
        control += struct.pack('>IIQ', 3, 0x90, 0) + npd + bytes(16)
    head_end = at_control + len(control)
    at_data = align(head_end + 0x550, 0x80)
    out = struct.pack('>4sIHHIQQQ', b'SCE\0', 2, 0x8000, 1, head_end - 0x20, at_data, len(elf), 3)
    out += struct.pack('>QQQQQQQQQ', at_prog, at_elf, at_elf + 0x40, at_data + shoff, at_segs, at_version, at_control,
                       len(control), 0)
    out += struct.pack('>QIIQQ', AUTH_ID, VENDOR_ID, NPDRM_APP if content_id else APP, 1 << 48, 0)
    out += elf[:0x40 + 56 * n]
    out = padded(out, 16)
    for h in heads:
        out += struct.pack('>QQIIQ', at_data + h[2], h[5], 1, 0, 2 if h[0] == PT_LOAD else 0)
    # the version header: of a .sceversion section (FFFFh: there is none), its place and size 0
    out += struct.pack('>IIIIHHIII', 1, 1, 0x30, 0, 0xFFFF, 1, 0, 1, 0) + bytes(16)
    assert len(out) == at_control
    return out + control + bytes(at_data - head_end) + elf


def sfo(title, title_id):
    """PARAM.SFO of a program on the home menu: little-endian, its keys sorted"""
    values = {
        'APP_VER': '01.00', 'ATTRIBUTE': 0, 'BOOTABLE': 1, 'CATEGORY': 'HG', 'PARENTAL_LEVEL': 0,
        'PS3_SYSTEM_VER': '01.8000', 'RESOLUTION': 63, 'SOUND_FORMAT': 279, 'TITLE': title, 'TITLE_ID': title_id,
        'VERSION': '01.00',
    }
    room = {'CATEGORY': 4, 'TITLE': 128, 'TITLE_ID': 16}
    entries = keys = data = b''
    for k in sorted(values):
        v = values[k]
        if isinstance(v, int):
            kind, raw, most = 0x0404, struct.pack('<I', v), 4
        else:
            raw = v.encode('utf-8') + b'\0'
            kind, most = 0x0204, room.get(k, 8)
            if len(raw) > most:
                raise Refused(f'{k} "{v}" is {len(raw)} bytes with its end, and has room for {most}')
        entries += struct.pack('<HHIII', len(keys), kind, len(raw), most, len(data))
        keys += k.encode('ascii') + b'\0'
        data += raw + bytes(most - len(raw))
    keys = padded(keys, 4)
    at_keys = 20 + len(entries)
    return struct.pack('<4sIIII', b'\0PSF', 0x101, at_keys, at_keys + len(keys), len(values)) + entries + keys + data


def stream(seed, data, first=0):
    """DATA under the debug package's cipher: each 16 bytes against the SHA-1 of the seed and their number"""
    if not data:
        return b''
    base = seed[:8] * 2 + seed[8:16] * 2 + bytes(24)
    n = len(data)
    keys = b''.join(hashlib.sha1(base + struct.pack('>Q', (first + i) & (1 << 64) - 1)).digest()[:16]
                    for i in range((n + 15) // 16))
    return (int.from_bytes(data, 'big') ^ int.from_bytes(keys[:n], 'big')).to_bytes(n, 'big')


def package(content_id, items):
    """the debug package of ITEMS, (name, bytes) or (name, None) for a folder, in order"""
    names = [name.encode('utf-8') for name, _ in items]
    at = 32 * len(items)
    name_at = []
    for name in names:
        name_at.append(at)
        at += align(len(name), 16)
    table = body = b''
    for (name, data), raw, na in zip(items, names, name_at):
        if data is None:
            table += struct.pack('>IIQQII', na, len(raw), at, 0, 0x80000004, 0)
            continue
        kind = 1 if name == 'USRDIR/EBOOT.BIN' else 3
        table += struct.pack('>IIQQII', na, len(raw), at, len(data), 0x80000000 | kind, 0)
        body += padded(data, 16)
        at += align(len(data), 16)
    data = table + b''.join(padded(raw, 16) for raw in names) + body
    seed = hashlib.sha1(content_id.encode('ascii') + data).digest()[:16]
    head = struct.pack('>IIIIIIQQQ48s16s', 0x7F504B47, 1, 0xC0, 5, 0x80, len(items), 0x140 + len(data) + 0x60, 0x140,
                       len(data), content_id.encode('ascii'), seed)
    head += stream(seed, bytes(16), first=(1 << 64) - 1)
    # what it is: DRM free (3), a program (5), installed as a whole (0xE), then its size and the packer's version
    meta = struct.pack('>IIII IIII IIII IIIHH', 1, 4, NPD_FREE, 2, 4, 5, 3, 4, 0xE, 4, 8, 0, len(data), 5, 4, 0x1061, 0)
    head_sha, meta_sha = hashlib.sha1(head).digest()[3:19], hashlib.sha1(meta).digest()[3:19]
    pad = stream(meta_sha, bytes(0x30))
    return head + head_sha + stream(head_sha, pad) + meta + meta_sha + pad + stream(seed, data) + bytes(0x60)


def read(path):
    with open(path, 'rb') as f:
        return f.read()


def main(argv):
    ap = argparse.ArgumentParser(prog='lv2pack.py', description="a program for the PS3's GameOS, packed")
    sub = ap.add_subparsers(dest='what', required=True)
    p = sub.add_parser('check', help='whether a console takes it')
    p.add_argument('elf')
    p = sub.add_parser('self', help='a debug SELF')
    p.add_argument('elf')
    p.add_argument('out')
    p = sub.add_parser('pkg', help='a package that installs it')
    p.add_argument('--id', required=True, help="the title's id, four letters and five digits")
    p.add_argument('--title', required=True)
    p.add_argument('--icon', help='ICON0.PNG, 320 x 176')
    p.add_argument('--file', action='append', default=[], metavar='NAME=PATH', help='a file for USRDIR')
    p.add_argument('elf')
    p.add_argument('out')
    a = ap.parse_args(argv)
    try:
        if a.what == 'check':
            _, heads = program(read(a.elf))
            code, data = segment_memory(heads)
            mib = 1 << 20
            print(f'lv2pack.py: {a.elf}: {(code + data) / mib:.1f} MiB '
                  f'({code / mib:.1f} code, {data / mib:.1f} data) of {MAX_MEM // mib} MiB')
            return 0
        if a.what == 'self':
            out = debug_self(read(a.elf))
        else:
            if not re.fullmatch('[A-Z]{4}[0-9]{5}', a.id):
                raise Refused(f'--id {a.id}: four capital letters and five digits, XSPE00001')
            content_id = f'UP0001-{a.id}_00-0000000000000000'
            items = [('PARAM.SFO', sfo(a.title, a.id))]
            if a.icon:
                items.append(('ICON0.PNG', read(a.icon)))
            items += [('USRDIR', None), ('USRDIR/EBOOT.BIN', debug_self(read(a.elf), content_id))]
            for f in a.file:
                name, eq, path = f.partition('=')
                if not eq or not re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_.-]*', name) or name == 'EBOOT.BIN':
                    raise Refused(f'--file {f}: NAME=PATH, NAME a plain file name that is not EBOOT.BIN')
                items.append((f'USRDIR/{name}', read(path)))
            out = package(content_id, items)
    except Refused as e:
        print(f'lv2pack.py: {a.elf}: {e}', file=sys.stderr)
        return 1
    except OSError as e:
        print(f'lv2pack.py: {e}', file=sys.stderr)
        return 1
    with open(a.out, 'wb') as f:
        f.write(out)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
