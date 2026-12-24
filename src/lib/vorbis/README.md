# src/lib/vorbis - the Vorbis I decoder

Package `LIB.VORBIS` (uses `CL`, `CORE` and `LIB`). A decoder of Vorbis I ([VORBIS1]) to interleaved 32-bit float or
16-bit PCM, in the static subset of [docs/lisp.md](../../../docs/lisp.md), with no allocation at run time. It is not
an area of every build: `src/files.cmake` keeps its files in `XSPE_VORBIS`, and a machine that decodes Vorbis loads
them after `XSPE_LIB`. No machine does so yet.

Ogg Vorbis also needs the demultiplexer, `src/lib/ogg.lisp` ([RFC3533], package `LIB`, `XSPE_OGG`), which knows no
codec and also serves Opus in Ogg. Load `XSPE_OGG` before `XSPE_VORBIS`.

## The contract

| Form | What it does |
|---|---|
| `(vorbis-init vd)` | The state before the identification header. |
| `(vorbis-header vd ea len)` | Read the next of the three header packets (identification, comment, setup) of `LEN` bytes at wide address `EA`. 0 or a code. |
| `(vorbis-decode vd ea len granule eos out max format)` | Decode one audio packet into `OUT` (wide, room for `MAX` samples a channel). `GRANULE` is the position of the page that ends with this packet, or -1; `EOS` is 1 on the last page. The result is the samples a channel (0 for the first packet) or a code. `FORMAT` is `+vorbis-s16+` or `+vorbis-f32+`. |
| `(vorbis-restart vd)` | After a lost packet: the next packet gives no samples and the position is unknown. |
| `(vorbis-channels vd)`, `(vorbis-rate vd)`, `(vorbis-headers-done vd)` | From the headers. |
| `(vorbis-ogg-open vs ea len packet capacity)` | An Ogg Vorbis file in guest memory, `PACKET` a wide buffer for one packet. 0 or a code. |
| `(vorbis-ogg-decode vs out max format)` | The samples of the next packet that gives any, `+vorbis-end+`, or a code. |

One state (`vorbis-dec`) holds all its tables as static arrays, several MiB. `OUT` needs room for half a long block:
4096 samples a channel is always enough. The channels are in the order of [VORBIS1] 4.3.9, not WAV's.

The Ogg reader needs the file in guest memory. A caller that gets the stream in pieces must use `vorbis-header` and
`vorbis-decode` with its own framing.

## Coverage

- Codebooks of every form: ordered, sparse, single entry, lookup types 0, 1 and 2.
- Floor types 0 and 1. Residue types 0, 1 and 2. Submaps and channel coupling.
- Block sizes 64 to 8192. Granule position trimming at the start and the end (Appendix A.2). Chained logical
  streams, where the rate and the channels can change. A multiplexed stream of another codec is passed over; only
  the first Vorbis stream of a group is decoded.

## Refused, by code

| Code | Cause |
|---|---|
| `+vorbis-e-version+` | A version but 0, no channel, no rate, or bad block sizes. |
| `+vorbis-e-capacity+` | More than 8 channels, a codebook of more than 65536 entries, more than 131072 used entries or 262144 multiplicands in all. |
| `+vorbis-e-codebook+`, `-time-`, `-floor-`, `-residue-`, `-mapping-`, `-mode-` | An invalid configuration of the setup header: for example an over- or underpopulated Huffman tree. |
| `+vorbis-e-header+` | A header that is cut short, out of order or without its framing bit. |
| `+vorbis-e-not-audio+`, `+vorbis-e-packet+` | A packet that is not audio, or that ends before its window flags. The caller drops it. |
| `+vorbis-e-buffer+` | `MAX` is smaller than the packet's samples. |
| `+vorbis-e-gap+`, `+vorbis-e-ogg+` | A lost Ogg page, or a damaged or cut one. The next call goes on. |

A residue classword outside `classifications ^ dimensions` ends the residue and is counted (`rs-odd-codewords`). An
audio packet that ends early is not an error: 4.3.2 and 8.6.2 say what it gives. A granule position below 0 or past
2^62, as a changed page can hold, counts as none.

## Where [VORBIS1] and libvorbis differ

The tests compare with libvorbis, the reference decoder ([LIBVORBIS]).

- Residue 0: a partition that the packet's end cuts adds nothing (libvorbis).
- Residue 2: the decoder follows 8.5. libvorbis starts each partition at channel 0, which is the same only when the
  partition size is a multiple of the channel count. Its encoder writes only such streams.
- A residue with no book in any class: the decoder reads the class words (8.6.2). libvorbis reads nothing.
- The window flags of a long block are read and not used: the windows come from the block sizes on each side.
- The comment header's content is not read.
- Lost packets get no concealment.

## Precision

The samples are floats of full scale 1. libvorbis adds in another order, so results differ by the rounding of single
floats. Measured on x86-64: at most 6e-7 with floor 1, and at most 2.5e-5 with floor 0 (FATE's streams), whose curve
is the exponential of a quotient. The tests allow 5e-5 (1.5 steps of 16-bit output), and 1e-4 for random streams.
Near 1e38, which only a damaged or made-up stream reaches, the order of additions decides what overflows, and the
tests do not compare such a chunk. The 16-bit output rounds half to even, saturates, and gives 0 for NaN.

## The files

| File | Contents | [VORBIS1] |
|---|---|---|
| `package.lisp` | the package | |
| `bits.lisp` | the result codes, the limits, the bit reader, `ilog`, `float32_unpack`, `lookup1_values` | 2, 9.2 |
| `book.lisp` | codebooks: setup, Huffman codewords, scalar and VQ decode. The codeword assignment follows libvorbis `_make_words` | 3 |
| `floor.lisp` | floors 0 and 1, and the inverse dB table of 10.1 | 6, 7, 10 |
| `residue.lisp` | residues 0, 1 and 2 | 8 |
| `imdct.lisp` | the inverse MDCT through an N/4-point complex FFT, and the window slopes | 4.3.1, 4.3.7 |
| `setup.lisp` | the state and the three headers | 4.2 |
| `decode.lisp` | one audio packet: floors, residues, coupling, transform, overlap, position | 4.3, A.2 |
| `stream.lisp` | a whole Ogg Vorbis file | Appendix A, [RFC3533] |

## Tests

`tests/lib/vorbis` (label `vorbis`):

| Test | What it checks | Needs |
|---|---|---|
| `vorbis_units` | the transform against its direct sum, the codewords of 3.2.1, VQ, the lines of floor 1, each refusal, the position rules, the Ogg reader | |
| `vorbis_random` | 400 streams of `gen.py` (random setups and packets) against libvorbis | Python, libvorbis, libogg |
| `vorbis_fuzz` | streams with changed bits, and with header fields at an edge (0, 1, the largest, one off), end without a trap; each access of the file, the packet and the samples is inside it (`guard.lisp`) | Python |
| `vorbis_encoded` | streams of libvorbis's encoder, and their chain, against libvorbis | ffmpeg, libvorbis |
| `vorbis_fate` | FFmpeg's FATE samples: counts, libvorbis, FATE's 16-bit PCM within 1 | `-DXSPE_VORBIS_VECTORS=ON` |
