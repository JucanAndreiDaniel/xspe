# SPDX-License-Identifier: GPL-3.0-or-later
# The JPEGs of tests/lower/jpgdec.lisp, made with Pillow: baseline at 4:4:4, 4:2:2 and 4:2:0 (an odd size, so the
# last MCUs are partial), progressive 4:2:0, and greyscale baseline and progressive; with Pillow's own decode of
# each (RGB) for a check within a tolerance, since its IDCT and chroma upsampling are not FFmpeg's (smooth colours,
# so the upsamplers agree). Usage: python3 jpg-ref.py OUT.lisp
import io, sys
from PIL import Image

def picture(w, h, mode):
    im = Image.new('RGB', (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = ((x * 255) // max(1, w - 1), (y * 255) // max(1, h - 1), ((x + y) * 255) // (w + h - 2))
    return im.convert(mode)

CASES = [('b444', 17, 9, 'RGB', dict(subsampling=0)), ('b422', 17, 9, 'RGB', dict(subsampling=1)),
         ('b420', 17, 9, 'RGB', dict(subsampling=2)), ('p420', 24, 16, 'RGB', dict(subsampling=2, progressive=True)),
         ('g8', 13, 11, 'L', {}), ('gp', 13, 11, 'L', dict(progressive=True))]

with open(sys.argv[1], 'w') as f:
    f.write(';; made by tests/lower/jpg-ref.py: do not edit\n(in-package :sys.ps3.lv2)\n\n'
            '(defmacro define-octets (name hex)\n'
            '  (let ((l (loop for i from 0 below (length hex) by 2\n'
            '                 collect (parse-integer hex :start i :end (+ i 2) :radix 16))))\n'
            '    `(progn (declaim (type (simple-array (unsigned-byte 8) (,(length l))) ,name))\n'
            '            (defparameter ,name (make-array ,(length l) :element-type \'(unsigned-byte 8)\n'
            '                                            :initial-contents \',l)))))\n\n')
    for name, w, h, mode, kw in CASES:
        b = io.BytesIO()
        picture(w, h, mode).save(b, 'JPEG', quality=85, **kw)
        data = b.getvalue()
        rgb = Image.open(io.BytesIO(data)).convert('RGB').tobytes()
        f.write('(define-octets *%s* "%s")\n' % (name, data.hex()))
        f.write('(define-octets *%s-rgb* "%s")\n' % (name, rgb.hex()))
    f.write('\n(defmacro each-jpeg (fn)\n  `(progn\n')
    for name, w, h, mode, kw in CASES:
        f.write('     (,fn "%s" *%s* *%s-rgb* %d %d %d)\n' % (name, name, name, w, h, 1 if mode == 'L' else 3))
    f.write('))\n')
