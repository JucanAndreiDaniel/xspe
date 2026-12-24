# SPDX-License-Identifier: GPL-3.0-or-later
"""gen.py SEED OUT.ogg: a random Vorbis I stream ([VORBIS1]) for the differential test against libvorbis.
gen.py SEED OUT COUNT: OUT0.ogg to OUT<COUNT-1>.ogg, the streams from SEED on, each with 1 to 3 fields of its headers
at an edge: 0, 1, the largest value, or one off. In every eighth one a floor has 66 posts instead, one too many, and
in every eighth a header is cut to 0, 1 or 6 bytes or by its last one. Most must be refused, and none may trap
(vorbis_fuzz).

The setup header is random within the specification: every block size, floor type 0 and 1, residue types 0, 1
and 2, lookup types 1 and 2, sparse, ordered and single-entry codebooks, submaps and coupling. The audio packets
are random bits after the packet type and the mode: every codeword tree is full, so any bits decode, and short
packets end in the middle of a floor or a residue. The granule positions trim the start or the end.
"""
import math
import random
import struct
import sys


class Bits:
    fields = []         # the header of each field put so far
    edges = {}          # by the field's number, which edge it takes

    def __init__(self, header=None):
        self.value, self.count, self.header = 0, 0, header

    def put(self, v, n):
        """a field of a header"""
        assert 0 <= v < (1 << n) or n == 0 and v == 0, (v, n)
        edge = self.edges.get(len(self.fields))
        self.fields.append(self.header)
        if edge is not None:
            v = (0, 1, -1, v - 1, v + 1)[edge] & ((1 << n) - 1)
        self.raw(v, n)

    def raw(self, v, n):
        """bits that are no field to put at an edge: codeword lengths, table values, audio"""
        self.value |= v << self.count
        self.count += n

    def bytes(self):
        return self.value.to_bytes((self.count + 7) // 8, "little")


def ilog(v):
    return v.bit_length()


def float32(mantissa, exponent):
    """mantissa * 2^exponent in the codebook's float format (9.2.2)"""
    sign = 0x80000000 if mantissa < 0 else 0
    return sign | ((exponent + 788) << 21) | abs(mantissa)


def full_tree(r, leaves):
    """the codeword lengths of a random full binary tree of LEAVES leaves"""
    depths = [1, 1]
    while len(depths) < leaves:
        # split a shallow leaf more often than a deep one, to keep the tree within 32 bits
        d = min(r.choice(depths), r.choice(depths))
        depths.remove(d)
        depths += [d + 1, d + 1]
    r.shuffle(depths)
    return depths


def codebook(r, b, dim, entries, lookup, values=None):
    b.put(0x564342, 24)
    b.put(dim, 16)
    b.put(entries, 24)
    kind = r.choice(["plain", "plain", "sparse", "ordered"])
    if entries == 1:
        lengths = [1]
    elif kind == "sparse":
        used = r.randint(1, entries)
        lengths = (full_tree(r, used) if used > 1 else [1]) + [0] * (entries - used)
        r.shuffle(lengths)
    else:
        lengths = full_tree(r, entries)
    if kind == "ordered" and entries > 1:
        lengths.sort()
        b.put(1, 1)
        length = lengths[0]
        b.put(length - 1, 5)
        at = 0
        while at < entries:
            n = lengths.count(length)
            b.raw(n, ilog(entries - at))
            at += n
            length += 1
    else:
        b.put(0, 1)
        sparse = 0 in lengths
        b.put(int(sparse), 1)
        for n in lengths:
            if sparse:
                b.raw(int(n != 0), 1)
            if n:
                b.raw(n - 1, 5)
    b.put(lookup, 4)
    if lookup:
        minimum, delta, bits, seq = values
        b.put(minimum, 32)
        b.put(delta, 32)
        b.put(bits - 1, 4)
        b.put(seq, 1)
        if lookup == 1:
            count = 1
            while (count + 1) ** dim <= entries:
                count += 1
        else:
            count = entries * dim
        for _ in range(count):
            b.raw(r.getrandbits(bits), bits)


def vq_book(r, b, dim):
    lookup = r.choice([1, 2])
    entries = r.choice([1, 2, 3, 5, 8, 9, 16, 27, 64, 81, 128, 300])
    bits = r.randint(1, 5)
    # values of about -1 .. 1
    values = (float32(-(1 << (bits - 1)), -bits), float32(1, 1 - bits), bits, int(r.random() < 0.2))
    codebook(r, b, dim, entries, lookup, values)


def setup(r, channels, blocks, posts66=False):
    b = Bits("setup")
    books = Bits("book")
    nbooks = 0

    def add(fn, *a):
        nonlocal nbooks
        fn(r, books, *a)
        nbooks += 1
        return nbooks - 1

    def scalar(entries):
        return add(codebook, r.randint(1, 4), entries, 0)

    floors = []
    nfloor = r.randint(1, 3)
    fb = Bits("floor")
    fb.put(nfloor - 1 + int(posts66), 6)
    if posts66:
        # 8 partitions of a class of 8 without a book: the two ends and 64 posts, all different
        fb.put(1, 16)
        fb.put(8, 5)
        for _ in range(8):
            fb.put(0, 4)
        fb.put(7, 3)
        fb.put(0, 2)
        fb.put(0, 8)
        fb.put(0, 2)
        fb.put(7, 4)
        for x in range(1, 65):
            fb.put(x, 7)
    for _ in range(nfloor):
        if r.random() < 0.35:
            fb.put(0, 16)
            order = r.randint(1, 32)
            fb.put(order, 8)
            fb.put(r.choice([8000, 22050, 44100, 48000]), 16)
            fb.put(r.choice([1, 16, 64, 256, 1024]), 16)
            fb.put(r.randint(1, 12), 6)
            fb.put(r.randint(1, 60), 8)
            n = r.randint(1, 4)
            fb.put(n - 1, 4)
            for _ in range(n):
                dim = r.randint(1, 4)
                # LSP steps of 0 .. about 0.4 radians
                bits = r.randint(2, 5)
                entries = r.choice([2, 4, 8, 16, 64])
                book = add(codebook, dim, entries, r.choice([1, 2]),
                           (float32(1, -10), float32(1, -bits - 1), bits, int(r.random() < 0.3)))
                fb.put(book, 8)
            floors.append(0)
        else:
            fb.put(1, 16)
            partitions = r.randint(0, 8)
            fb.put(partitions, 5)
            classes = [r.randint(0, 3) for _ in range(partitions)]
            for c in classes:
                fb.put(c, 4)
            dims = []
            for c in range(max(classes, default=-1) + 1):
                dim = r.randint(1, 8)
                dims.append(dim)
                subs = r.randint(0, 3)
                fb.put(dim - 1, 3)
                fb.put(subs, 2)
                if subs:
                    fb.put(scalar(r.choice([2, 8, 64])), 8)
                for _ in range(1 << subs):
                    if r.random() < 0.2:
                        fb.put(0, 8)
                    else:
                        fb.put(scalar(r.choice([1, 2, 16, 64, 128, 256])) + 1, 8)
            multiplier = r.randint(1, 4)
            fb.put(multiplier - 1, 2)
            # posts: 63 at most after the two ends, all different
            total = 0
            for i, c in enumerate(classes):
                if total + dims[c] > 63:
                    raise ValueError("too many posts")
                total += dims[c]
            rangebits = r.randint(max(ilog(total + 1), 6), 12)
            fb.put(rangebits, 4)
            for x in r.sample(range(1, 1 << rangebits), total):
                fb.put(x, rangebits)
            floors.append(1)

    nres = r.randint(1, 3)
    rb = Bits("residue")
    rb.put(nres - 1, 6)
    kinds = []
    for _ in range(nres):
        kind = r.randint(0, 2)
        kinds.append(kind)
        rb.put(kind, 16)
        psize = r.choice([8, 16, 32])
        # type 2 partitions start on a channel here: [LIBVORBIS] vorbis_book_decodevv_add starts each partition at
        # channel 0, where the specification's interleave (8.5) does not, when a partition starts elsewhere
        step = channels if kind == 2 else 1
        psize = math.lcm(psize, step)
        half = blocks[1] // 2 * (channels if kind == 2 else 1)
        begin = r.choice([0, 0, r.randint(0, half)])
        begin -= begin % step
        end = r.choice([half, half, r.randint(0, half + 100), 1 << 20])
        end -= end % step
        rb.put(begin, 24)
        rb.put(end, 24)
        rb.put(psize - 1, 24)
        nclass = r.randint(1, 4)
        rb.put(nclass - 1, 6)
        dim = r.randint(1, 3)
        entries = nclass ** dim + r.choice([0, 0, 1, 3])
        classbook = add(codebook, dim, max(entries, 1), 0)
        rb.put(classbook, 8)
        cascades = [r.getrandbits(r.choice([1, 2, 4, 8])) for _ in range(nclass)]
        # a residue with no book at all: [LIBVORBIS] then reads no class words either, where 8.6.2 reads them
        if not any(cascades):
            cascades[0] = 1
        for c in cascades:
            rb.put(c & 7, 3)
            rb.put(int(c > 7), 1)
            if c > 7:
                rb.put(c >> 3, 5)
        for c in cascades:
            for j in range(8):
                if c & (1 << j):
                    rb.put(add(vq_book, r.choice([1, 2, 4, 8])), 8)

    mb = Bits("mapping")
    nmap = 2
    mb.put(nmap - 1, 6)
    for _ in range(nmap):
        mb.put(0, 16)
        # a type 2 residue's channels are those of its submap; above its partitions were made for all of them
        picks = [r.randrange(nres) for _ in range(r.randint(1, 3))]
        if any(kinds[p] == 2 for p in picks):
            picks = picks[:1]
        submaps = len(picks)
        mb.put(int(submaps > 1), 1)
        if submaps > 1:
            mb.put(submaps - 1, 4)
        steps = r.randint(0, channels) if channels > 1 else 0
        mb.put(int(steps > 0), 1)
        if steps:
            mb.put(steps - 1, 8)
            for _ in range(steps):
                mag, ang = r.sample(range(channels), 2)
                mb.put(mag, ilog(channels - 1))
                mb.put(ang, ilog(channels - 1))
        mb.put(0, 2)
        if submaps > 1:
            for _ in range(channels):
                mb.put(r.randrange(submaps), 4)
        for pick in picks:
            mb.put(0, 8)
            mb.put(r.randrange(nfloor), 8)
            mb.put(pick, 8)

    for byte in b"\x05vorbis":
        b.raw(byte, 8)
    b.put(nbooks - 1, 8)
    b.raw(books.value, books.count)
    b.put(0, 6)
    b.put(0, 16)
    for part in (fb, rb, mb):
        b.raw(part.value, part.count)
    b.put(1, 6)          # two modes
    for flag, mapping in ((0, 0), (1, 1)):
        b.put(flag, 1)
        b.put(0, 16)
        b.put(0, 16)
        b.put(mapping, 8)
    b.put(1, 1)
    return b.bytes()


def crc(data):
    value = 0
    for byte in data:
        value ^= byte << 24
        for _ in range(8):
            value = ((value << 1) ^ (0x04C11DB7 if value & 0x80000000 else 0)) & 0xFFFFFFFF
    return value


class Ogg:
    def __init__(self, serial):
        self.serial, self.sequence, self.out = serial, 0, b""
        self.segments, self.data, self.continued, self.ends = [], b"", False, False

    def page(self, granule, flags):
        granule = granule if self.ends or granule == 0 else -1
        head = struct.pack("<4sBBqIIIB", b"OggS", 0, flags | int(self.continued), granule, self.serial,
                           self.sequence, 0, len(self.segments)) + bytes(self.segments)
        page = head + self.data
        self.out += page[:22] + struct.pack("<I", crc(page)) + page[26:]
        self.sequence += 1
        self.continued = bool(self.segments) and self.segments[-1] == 255
        self.segments, self.data, self.ends = [], b"", False

    def packet(self, data, granule, flush, flags=0):
        """add a packet; GRANULE is the position after it; FLUSH ends its page"""
        laces = [255] * (len(data) // 255) + [len(data) % 255]
        at = 0
        for i, lace in enumerate(laces):
            self.segments.append(lace)
            self.data += data[at:at + lace]
            at += lace
            last = i == len(laces) - 1
            if last:
                self.ends, self.granule = True, granule
            if len(self.segments) == 255 or last and flush:
                self.page(getattr(self, "granule", -1), flags)


def stream(r, wrong):
    channels = r.choice([1, 1, 2, 2, 3, 6, 8])
    e0 = r.randint(6, 13)
    e1 = r.randint(e0, 13)
    blocks = (1 << e0, 1 << e1)
    ident = Bits("identification")
    for byte in b"\x01vorbis":
        ident.raw(byte, 8)
    # version, channels, rate, the three bit rates, the blocks, the framing bit
    for v, n in ((0, 32), (channels, 8), (r.choice([8000, 44100, 48000]), 32), (0, 32), (0, 32), (0, 32),
                 (e0, 4), (e1, 4), (1, 1)):
        ident.put(v, n)
    comment = b"\x03vorbis" + struct.pack("<I", 4) + b"xspe" + struct.pack("<I", 0) + b"\x01"
    ogg = Ogg(r.getrandbits(32))
    headers = [ident.bytes(), comment, setup(r, channels, blocks, wrong == "posts")]
    if isinstance(wrong, tuple):
        header, size = wrong
        headers[header] = headers[header][:size]
    ogg.packet(headers[0], 0, True, 2)
    ogg.packet(headers[1], 0, False)
    ogg.packet(headers[2], 0, True)

    flags = [r.random() < 0.6 for _ in range(r.randint(2, 30))]
    total, previous = 0, None
    # the position of the first page: samples cut from the start, when the granule is short of them
    cut = r.choice([0, 0, r.randint(1, blocks[0] // 2)])
    first_flush = True
    for i, long in enumerate(flags):
        n = blocks[long]
        if 0 < i < len(flags) - 1 and r.random() < 0.05:
            # a packet that is not audio: passed over, and no samples
            ogg.packet(b"\x01" + r.randbytes(4), -1, False)
            continue
        if previous is not None:
            total += previous // 4 + n // 4
        previous = n
        b = Bits()
        b.raw(0, 1)
        b.raw(int(long), 1)
        if long:
            b.raw(int(i > 0 and flags[i - 1]), 1)
            b.raw(int(i + 1 < len(flags) and flags[i + 1]), 1)
        for _ in range(r.choice([0, 1, 8, 40, 200, 600])):
            b.raw(r.getrandbits(8), 8)
        data = b.bytes()
        last = i == len(flags) - 1
        flush = last or r.random() < 0.3 or (first_flush and i >= 1)
        granule = max(total - cut, 0)
        if last:
            granule = max(granule - r.choice([0, 0, r.randint(1, n // 4)]), 0)
        if flush:
            first_flush = False
        ogg.packet(data, granule, flush, 4 if last else 0)
    return ogg.out


def make(seed, path, edges, wrong=None):
    """the stream of SEED, with the fields of EDGES at an edge -> the header of each field; WRONG is "posts", for a
    floor of 66 posts, or (header, size), for a header cut to its first SIZE bytes"""
    r = random.Random(seed)
    while True:
        Bits.fields, Bits.edges = [], edges
        try:
            out = stream(r, wrong)
            break
        except ValueError:
            continue
    with open(path, "wb") as f:
        f.write(out)
    return Bits.fields


def main():
    seed, path = int(sys.argv[1]), sys.argv[2]
    if len(sys.argv) < 4:
        make(seed, path, {})
        return
    for i in range(int(sys.argv[3])):
        name = f"{path}{i}.ogg"
        r = random.Random(~(seed + i))
        if i % 8 == 0:
            make(seed + i, name, {}, "posts")
            continue
        if i % 8 == 1:
            make(seed + i, name, {}, (r.randrange(3), r.choice([0, 1, 6, -1])))
            continue
        fields = make(seed + i, name, {})
        edges = {}
        for _ in range(r.randint(1, 3)):
            # each header as often as another, however many fields it has
            header = r.choice(sorted(set(fields)))
            edges[r.choice([k for k, h in enumerate(fields) if h == header])] = r.randrange(5)
        make(seed + i, name, edges)


main()
