;;;; buswide.lisp - DEFBUSMAP over more than 32 address bits, and memory in the wide space. Evaluated and lowered.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(declaim (type u64 *wd-at* *wd-end* *wd-bar*))
(defparameter *wd-at* 0)
(defparameter *wd-end* #x1000)
(defparameter *wd-bar* #x2000000100)

(defun wd-dev (off bytes)
  (declare (type u32 off bytes))
  (wrap 32 (+ (* #x01010101 (+ off 1)) (* bytes #x10000000))))
(defun wd-lost (a bytes)
  (declare (type u64 a) (type u32 bytes))
  (setq *wd-at* (+ a (ash bytes 56)))
  #xEE)

;; as on a machine whose memory goes on over 4 GiB: the first part, a device, the rest of the memory behind the first in the
;; wide space, as long as a register says; a second one that a register moves; a flat memory at the top
(defbusmap wd (:bits 40 :sizes (8 16 32 64) :order :le :default (:read (wd-lost a bytes) :write (wd-lost (+ a v) bytes)) :flat (wd-flat 1))
  (low   #x0000000000 #x80000000 :ram #x100000000 :wide t)
  (dev   #x00FEC00000 #x1000 :read wd-dev :width 32 :part :read)
  (high  #x0100000000 #x1000000000 :ram #x180000000 :wide t :limit *wd-end*)
  (bar   #x2000000000 #x1000000000 :window (*wd-bar* #x10) :read wd-dev)
  (top   #xFFFFFF0000 #x10000 :ram #x20000))
;; a processor with 32 address lines on such a bus
(defbusmap we (:bits 40 :sizes (8 16 32) :order :be :open 0 :for ((wf :bits 32 :sizes (8 16 32))))
  (low #x0000000000 #x10000 :ram #x100000000 :wide t :mirror #x100)
  (all #x0100000000 #x10000 :rom #x100000000 :wide t))

(defun wd-line (tag x)
  (declare (type u32 tag) (type u64 x))
  (host-write-udec tag)
  (host-write-string " ") (host-write-hex x 16)
  (host-write-string " at ") (host-write-hex *wd-at* 16)
  (host-newline)
  (setq *wd-at* 0)
  nil)

(define-entry main "main" ()
  (host-wmem-reserve 39)
  (dotimes (i 16)
    (wmem-write 8 (+ #x100000000 i) (+ #x10 i))
    (wmem-write 8 (+ #x17FFFFFF8 i) (+ #x40 i))
    (wmem-write 8 (+ #x180000FF8 i) (+ #x60 i))
    (mem-write 8 (+ #x2FFF0 i) (+ #x80 i)))
  (wd-line 1 (wd-read64 0))
  (wd-line 2 (wd-read32 #x100000000))
  (wd-line 3 (wd-read8 #x07FFFFFFF))
  ;; over the end of the first memory: a byte of it, a byte of nothing
  (wd-line 4 (wd-read16 #x07FFFFFFF))
  (wd-line 5 (wd-read32 #x00FEC00004))
  (wd-line 6 (wd-read8 #x00FEC00006))
  (wd-line 7 (wd-read64 #x00FEC00FF8))
  ;; the end that a register says: before it, over it (none of it is the memory's), behind it
  (wd-line 8 (wd-read32 #x100000FFC))
  (wd-line 9 (wd-read32 #x100000FFE))
  (wd-line 10 (wd-read8 #x100001000))
  (setq *wd-end* #x2000)
  (wd-line 11 (wd-read32 #x100000FFE))
  (wd-write64 #x100000FF0 #x8877665544332211)
  (wd-line 12 (wmem-read 64 #x180000FF0))
  (wd-write16 #x3FFFFFFFFE #x0102)
  (wd-line 13 0)
  ;; the one that moves
  (wd-line 14 (wd-read8 #x2000000103))
  (wd-line 15 (wd-read8 #x2000000110))
  (setq *wd-bar* #x2ABCDEF000)
  (wd-line 16 (wd-read32 #x2ABCDEF004))
  (wd-line 17 (wd-read16 #x2ABCDEF00F))
  ;; the last bytes, past them the first; bits over the space count for nothing
  (wd-line 18 (wd-read64 #xFFFFFFFFF8))
  (wd-line 19 (wd-read32 #xFFFFFFFFFE))
  (wd-line 20 (wd-read8 #x10000000001))
  (wd-line 21 (wd-flat #x100000004))
  (wd-line 22 (wd-flat #xFFFFFF0004))
  (wd-line 23 (wd-flat #x00FEC00000))
  ;; the narrow processor, and a mirror
  (wd-line 24 (wf-read32 #x0000F104))
  (wd-line 25 (we-read32 #x10000000C))
  (wf-write8 #x201 #xAA)
  (wd-line 26 (we-read8 1))
  0)
