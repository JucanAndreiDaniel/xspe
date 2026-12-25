;;;; libc.lisp - libc: memcpy, memmove and memset on guest memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; After ScarletNX's src/nx/nn/libc.c ([SCARLETNX]).
;;;;
;;;; The C library's memory functions that a module exports: ISO C's, as
;;;; src/lib/libc declares them. memcpy and memmove have one body,
;;;; memmove's: an overlap is undefined for memcpy, and memmove's result is
;;;; what a program that overlaps them by mistake most plausibly meant
;;;; (ScarletNX does the same: this is the Switch's part).

(in-package :os.horizon.nn)

(defun mem-move (dst src size)
  "memmove -> DST. A copy onto itself touches nothing, as in the SDK's (musl): a SIZE that wrapped below 0 ends at once"
  (declare (type (unsigned-byte 64) dst src size))
  (unless (= dst src) (libc:lc-memmove dst src size))
  dst)

(defhook hook-memmove "memcpy"
  :family libc :ret :addr :args ((dst :addr) (src :addr) (size :u64))
  :effects ((:writes dst size) (:reads src size)) :weak t
  (mem-move dst src size))

(defhook hook-memmove "memmove"
  :family libc :ret :addr :args ((dst :addr) (src :addr) (size :u64))
  :effects ((:writes dst size) (:reads src size)) :weak t)

(defhook hook-memset "memset"
  :family libc :ret :addr :args ((dst :addr) (value :i32) (size :u64))
  :effects ((:writes dst size)) :weak t
  (libc:lc-memset dst value size))
