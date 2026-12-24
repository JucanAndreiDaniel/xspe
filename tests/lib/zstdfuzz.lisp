;;;; zstdfuzz.lisp - lib's Zstandard decoder (src/lib/zstd.lisp) on damaged frames.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each of the first bytes of a frame (zstdframes.lisp), one after the other, takes all 256 values, and the decoder is
;;;; asked for each: it unpacks the frame or refuses it, and never traps. A line per frame says how many it did of each,
;;;; so a decoder that refuses everything is seen. Then the frame as it was unpacks to its size, whatever the damaged
;;;; ones left behind. Lowered alone: there are 106240 frames, seconds for C and far too many for the evaluator.

(in-package :lib)

(defmacro zv-fuzz (fn what vec most size)
  "the first MOST bytes of VEC (all, if it has fewer) with every value, by FN; undamaged it has SIZE bytes, -1 refused"
  (let ((n (length (symbol-value vec))))
    `(progn
       (stage-reset)
       (let ((src (zv-stage ,vec)) (dst (stage-alloc #x80000)) (good 0) (bad 0))
         (declare (type u32 src dst good bad))
         (dotimes (i ,(min most n))
           (let ((keep (mem-read 8 (+ src i))))
             (declare (type u32 keep))
             (dotimes (v 256)
               (mem-write 8 (+ src i) v)
               (if (< (the (signed-byte 32) (,fn src ,n dst #x80000)) 0) (setq bad (+ bad 1)) (setq good (+ good 1))))
             (mem-write 8 (+ src i) keep)))
         (host-write-string ,(concatenate 'string what ": ")) (host-write-udec good)
         (host-write-string " unpacked, ") (host-write-udec bad) (host-write-string " refused, then the frame itself")
         (zv-ok (= (max -1 (the (signed-byte 32) (,fn src ,n dst #x80000))) ,size))))))

(define-entry main "main" ()
  (zv-fuzz zstd-frame "raw literals, predefined and RLE tables" *zv1* 25 3510)
  (zv-fuzz zstd-frame "raw literals, predefined tables, checksum" *zv2* 29 3510)
  (zv-fuzz zstd-frame "Huffman literals in 1 stream, FSE tables, the first 120 bytes" *zv3* 120 5373)
  (zv-fuzz zstd-frame "4 streams, predefined tables, the first 60 bytes" *zv5* 60 4000)
  (zv-fuzz zstd-frame "RLE tables, then the same tables repeated" *zv8* 31 14)
  (zv-fuzz zstd-frame "RLE literals, a tree of direct weights, then the tree again" *zv9* 93 129)
  (zv-fuzz zstd-frame "a table whose accuracy log is 20" *zv-big-log* 25 -1)
  (zv-fuzz zbic-frame "ZBIC FSE sequence tables with -1 counts" *zv-zbic2* 32 8)
  (if (= *zv-fails* 0)
      (host-write-string "all ok")
      (progn (host-write-udec *zv-fails*) (host-write-string " WRONG")))
  (host-newline))
