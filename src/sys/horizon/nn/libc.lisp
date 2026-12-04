;;;; libc.lisp - libc: memcpy, memmove and memset on guest memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; After ScarletNX's src/nx/nn/libc.c ([SCARLETNX]).
;;;;
;;;; The C library's memory functions that a module exports, as the C
;;;; standard gives them ([C23] 7.26.2 *(unverified)*). memcpy and memmove
;;;; have one body, memmove's: the bytes of the source as they were before
;;;; the copy, also when the two ranges overlap. An overlap is undefined for
;;;; memcpy, and memmove's result is what a program that overlaps them by
;;;; mistake most plausibly meant (ScarletNX does the same). memset writes
;;;; its value converted to an unsigned char, its low 8 bits. A size of 0
;;;; reads and writes nothing, so its addresses can be any value.

(in-package :sys.horizon.nn)

(defun mem-move (dst src n)
  "the N bytes at SRC to DST, as they were before the copy"
  (declare (type (unsigned-byte 64) dst src n))
  (if (and (> dst src) (< (- dst src) n))
      ;; DST is in the source after SRC: from the last byte down, before
      ;; the copy writes over a byte that it did not read yet
      (let ((i n))
        (declare (type (unsigned-byte 64) i))
        (loop while (> i 0) do (setq i (- i 1)) (ww8 (+ dst i) (wr8 (+ src i)))))
      (let ((i 0))
        (declare (type (unsigned-byte 64) i))
        (loop while (< i n) do (ww8 (+ dst i) (wr8 (+ src i))) (setq i (+ i 1)))))
  nil)

(defhook hook-memmove (dst src size)
  (mem-move dst src size)
  dst)

(defhook hook-memset (dst value size)
  (let ((b (logand value #xFF)) (i 0))
    (declare (type (unsigned-byte 8) b) (type (unsigned-byte 64) i))
    (loop while (< i size) do (ww8 (+ dst i) b) (setq i (+ i 1))))
  dst)
