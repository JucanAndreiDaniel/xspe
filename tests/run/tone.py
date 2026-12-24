#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tone.py RAW HZ TICKS: what a kit wrote to --audio-out (stereo s16le at 48 kHz) holds one tone of HZ, and after it silence.
The pitch is the mean of the rising crossings of the tone's middle, and may be off by one crossing's sample."""
import array
import sys

raw = array.array("h", open(sys.argv[1], "rb").read())
if sys.byteorder == "big":
    raw.byteswap()
want, left, right = float(sys.argv[2]), raw[0::2], raw[1::2]
loud = [i for i, v in enumerate(left) if abs(v - left[-1]) > 200]
if not loud:
    sys.exit("silent: %d frames, none of them loud" % len(left))
first, last = loud[0], loud[-1]
if len(left) - last < 4800:
    sys.exit("no silence after the tone: loud at %d of %d frames" % (last, len(left)))
if last - first < 9600:
    sys.exit("the tone lasts %d frames, not a fifth of a second" % (last - first))
span = left[first + 2400:last - 2400]
middle = sum(span) / len(span)
up = [i for i in range(1, len(span)) if span[i - 1] < middle <= span[i]]
hz = 48000.0 * (len(up) - 1) / (up[-1] - up[0])
error = 2.0 * hz / (up[-1] - up[0])
print("tone %.2f Hz over %d periods, peak to peak %d, %s sides" % (
    hz, len(up) - 1, max(span) - min(span), "equal" if left == right else "different"))
if abs(hz - want) > error:
    sys.exit("wanted %.2f Hz, within %.2f" % (want, error))
