#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""test-sweep-hash.py CTIL: does the sweeps' hash (sweep_hash.py) keep a difference in each of 128 bits, one and two of them, in a row and summed? And do the
memories that it fills (SWEEP-AT) look alike anywhere: at two addresses that differ in one bit, or two memories at one address or near it?"""
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sweep_hash

PRELUDE = Path(__file__).resolve().parents[1] / 'ctil/lisp/prelude.lisp'
TRIES = 64
# the hash that the sweeps had until 2026-12-24: the test has to refuse it
OLD = '(defun sweep-mix (h x) (logand (logxor (* (+ h 1) 2654435769) x) #xFFFFFFFF))\n'

PROGRAM = r"""
(defparameter *seed* 1)
(defun next () (setq *seed* (logand (+ (* *seed* 6364136223846793005) 1442695040888963407) #xFFFFFFFFFFFFFFFF)) (logxor (ash *seed* 64) *seed* (ash *seed* -29)))
(defun row (xs) (let ((h 5)) (dolist (x xs) (setq h (sweep-mix h x))) h))
(defun sum (xs) (let ((s 0) (at 0)) (dolist (x xs) (setq s (logand (+ s (sweep-mix (sweep-mix 77 at) x)) #xFFFFFFFFFFFFFFFF) at (+ at 4))) s))
(defun flipped (xs bit places) (let ((i -1)) (mapcar (lambda (x) (setq i (+ i 1)) (if (member i places) (logxor x (ash 1 bit)) x)) xs)))
(dotimes (bit 128)
  (let ((one 0) (two 0) (summed 0))
    (dotimes (n TRIES)
      (let* ((xs (list (next) (next) (next) (next) (next) (next))) (a (mod n 6)) (b (mod (+ a 1 (mod (floor n 6) 5)) 6)))
        (when (= (row xs) (row (flipped xs bit (list a)))) (setq one (+ one 1)))
        (when (= (row xs) (row (flipped xs bit (list a b)))) (setq two (+ two 1)))
        (when (= (sum xs) (sum (flipped xs bit (list a b)))) (setq summed (+ summed 1)))))
    (when (or (> one 0) (> two 0) (> summed 0))
      (format t "bit ~D: of ~D tries it loses ~D with one difference, ~D with two in a row, ~D with two in a sum~%" bit TRIES one two summed))))
(format t "end~%")
""".replace('TRIES', str(TRIES))

# what stood in memory until 2026-12-24: the same byte again every 2 MiB, whatever the memory
OLD_AT = """(defun sweep-memory (x) x)
(defun sweep-at (memory a) (logand (ash (* (+ (logand a #xFFFFFFFF) 1) 2654435769) -13) #xFF))
"""
# of 512 pairs of bytes about 2 are the same, of 512 pairs of bits about 256: more than 14 or 340 is no chance
PLACES = r"""
(defparameter *seed* 1)
(defun next () (setq *seed* (logand (+ (* *seed* 6364136223846793005) 1442695040888963407) #xFFFFFFFFFFFFFFFF)) (ash *seed* -24))
(defun alike (what f g)
  (let ((bytes 0) (bits 0))
    (dotimes (n 512)
      (let* ((a (next)) (x (funcall f a)) (y (funcall g a)))
        (when (= (logand x 255) (logand y 255)) (setq bytes (+ bytes 1)))
        (when (= (logand x 1) (logand y 1)) (setq bits (+ bits 1)))))
    (when (or (> bytes 14) (> bits 340)) (format t "~A: ~D of 512 bytes and ~D of 512 bits are the same~%" what bytes bits))))
(let ((m (sweep-memory 77)) (other (sweep-memory 79)))
  (dotimes (bit 40)
    (alike (format nil "addresses that differ in bit ~D" bit) (lambda (a) (sweep-at m a)) (lambda (a) (sweep-at m (logxor a (ash 1 bit))))))
  (dotimes (d 8)
    (alike (format nil "two memories, ~D places apart" d) (lambda (a) (sweep-at m a)) (lambda (a) (sweep-at other (logxor a d))))))
(format t "end~%")
"""


def lost(ctil, mix, program=PROGRAM):
    """the lines of what MIX loses"""
    with tempfile.TemporaryDirectory(prefix='test-sweep-hash-') as tmp:
        (Path(tmp) / 'p.lisp').write_text(mix + program, encoding='utf-8')
        out = subprocess.run([ctil, '--eval', '-P', str(PRELUDE), str(Path(tmp) / 'p.lisp')], capture_output=True, text=True)
    lines = out.stdout.splitlines()
    if out.returncode or not lines or lines[-1] != 'end':
        sys.exit(f'test-sweep-hash: the program did not run to its end: {out.stdout[-500:]}{out.stderr[-1000:]}')
    return lines[:-1]


def main():
    wrong = lost(sys.argv[1], sweep_hash.LISP)
    old = lost(sys.argv[1], OLD)
    if not any(line.startswith('bit 31:') for line in old) or not any(line.startswith('bit 40:') for line in old):
        wrong.append('the test does not refuse the old hash, which loses bit 31 twice and all above it')
    wrong += lost(sys.argv[1], sweep_hash.LISP, PLACES)
    old = lost(sys.argv[1], OLD_AT, PLACES)
    if not any('in bit 21:' in line for line in old) or not any('two memories, 0 places' in line for line in old):
        wrong.append('the test does not refuse the old memories, which are the same every 2 MiB and the same as each other')
    print('\n'.join(wrong) or 'OK')
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
