# SPDX-License-Identifier: GPL-3.0-or-later
# The PNGs of tests/lower/png.lisp, made with Python's zlib and filters written here, and the words
# src/lib/png.lisp must write for each (tests/golden/lower_png.out): an encoder apart from the one
# tests/sys/ps3/lv2/pngdec.lisp has. Usage: python3 png-ref.py DATA.lisp GOLDEN.out
import zlib, struct, random, sys
random.seed(7)
def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
def paeth(a, b, c):
    p = a + b - c; pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else (b if pb <= pc else c)
def filt(f, cur, prev, fb):
    out = []
    for i, x in enumerate(cur):
        a = cur[i - fb] if i >= fb else 0; b = prev[i] if prev else 0; c = prev[i - fb] if prev and i >= fb else 0
        out.append((x - [0, a, b, (a + b) // 2, paeth(a, b, c)][f]) & 255)
    return out
CH = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}
def pack(px, depth):
    out, acc, n = [], 0, 0
    for s in px:
        for v in s:
            if depth == 16: out += [v >> 8, v & 255]
            elif depth == 8: out.append(v)
            else:
                acc = (acc << depth) | v; n += depth
                if n == 8: out.append(acc); acc = n = 0
    if n: out.append(acc << (8 - n))
    return out
PASSES = [(0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4), (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2)]
def png(w, h, ctype, depth, samples, lace=0, plte=None, trns=None):
    fb = max(1, CH[ctype] * depth // 8); raw = []; k = 0
    for (x0, y0, dx, dy) in (PASSES if lace else [(0, 0, 1, 1)]):
        xs = list(range(x0, w, dx)); prev = None
        if not xs: continue
        for y in range(y0, h, dy):
            cur = pack([samples[y][x] for x in xs], depth); f = k % 5; k += 1
            raw += [f] + filt(f, cur, prev, fb); prev = cur
    d = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, depth, ctype, 0, 0, lace))
    if plte: d += chunk(b'PLTE', bytes(sum(plte, [])))
    if trns is not None: d += chunk(b'tRNS', bytes(trns))
    z = zlib.compress(bytes(raw), 9)
    d += chunk(b'IDAT', z[:len(z) // 2]) + chunk(b'IDAT', z[len(z) // 2:]) + chunk(b'IEND', b'')
    return d
def lvl(v, d): return {16: v >> 8, 8: v, 4: v * 17, 2: v * 85, 1: v * 255}[d]
def words(w, h, ctype, depth, samples, plte=None, trns=None, argb=False, flip=False):
    rows = []
    for y in range(h):
        row = []
        for x in range(w):
            s = samples[y][x]
            if ctype == 0:
                r = g = b = lvl(s[0], depth); a = 0 if trns is not None and s[0] == (trns[0] << 8 | trns[1]) else 255
            elif ctype == 2:
                r, g, b = (lvl(v, depth) for v in s)
                t = None if trns is None else [trns[0] << 8 | trns[1], trns[2] << 8 | trns[3], trns[4] << 8 | trns[5]]
                a = 0 if t is not None and list(s) == t else 255
            elif ctype == 3:
                r, g, b = plte[s[0]]; a = trns[s[0]] if trns is not None and s[0] < len(trns) else 255
            elif ctype == 4: r = g = b = lvl(s[0], depth); a = lvl(s[1], depth)
            else: r, g, b, a = (lvl(v, depth) for v in s)
            row.append((a << 24 | r << 16 | g << 8 | b) if argb else (r << 24 | g << 16 | b << 8 | a))
        rows.append(row)
    return rows[::-1] if flip else rows
imgs = []
def rnd(w, h, n, top): return [[tuple(random.randrange(top) for _ in range(n)) for x in range(w)] for y in range(h)]
s1 = rnd(5, 4, 4, 256)                                            # RGBA 8-bit, RGBA out
imgs.append((png(5, 4, 6, 8, s1), words(5, 4, 6, 8, s1)))
s2 = rnd(6, 5, 1, 16); s2[4][5] = s2[0][0]                         # grey 4-bit Adam7 + tRNS, ARGB out
t2 = [0, s2[0][0][0]]
imgs.append((png(6, 5, 0, 4, s2, lace=1, trns=t2), words(6, 5, 0, 4, s2, trns=t2, argb=True)))
s3 = rnd(3, 3, 3, 65536); s3[2][2] = s3[1][0]                      # RGB 16-bit + tRNS, flipped
t3 = sum(([v >> 8, v & 255] for v in s3[1][0]), [])
imgs.append((png(3, 3, 2, 16, s3, trns=t3), words(3, 3, 2, 16, s3, trns=t3, flip=True)))
pl = [[random.randrange(256) for _ in range(3)] for _ in range(3)]  # palette 2-bit, 3 of 4 entries, 2 alphas
s4 = rnd(7, 3, 1, 3)
imgs.append((png(7, 3, 3, 2, s4, plte=pl, trns=[0, 128]), words(7, 3, 3, 2, s4, plte=pl, trns=[0, 128])))
s5 = [[((x * 7 + y * 3) & 255, 255 - ((x * y) & 255)) for x in range(32)] for y in range(12)]  # grey+alpha 8-bit, compressible
imgs.append((png(32, 12, 4, 8, s5), words(32, 12, 4, 8, s5, argb=True)))
with open(sys.argv[1], 'w') as f:
    for i, (d, _) in enumerate(imgs):
        f.write('(defparameter *png%d* (octets "%s"))\n' % (i, d.hex()))
    f.write(';; sizes: %s\n' % ' '.join(str(len(d)) for d, _ in imgs))
with open(sys.argv[2], 'w') as f:
    for i, (d, rows) in enumerate(imgs):
        f.write('png %d: 0\n' % i)
        for r in rows: f.write(' '.join('%08X' % v for v in r) + '\n')
