;;;; r3kps1stub.lisp - minimal sys.ps1 stub for tests/rec/r3kppc.lisp (modeled on vrn64.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.ps1
  (:use :cl :core :isa.mips))

(in-package :sys.ps1)

(declaim (type u64 *insns* *now* *next-event* *dma-busy-until*)
         (type u32 *cpi* *fetch-cycles* *data-cycles* *fetch-word*))
(defparameter *insns* 0)
(defparameter *now* 0)
(defparameter *next-event* 1000000)
(defparameter *dma-busy-until* 0)
(defparameter *cpi* 1)
(defparameter *fetch-cycles* 1)
(defparameter *data-cycles* 0)
(defparameter *fetch-word* 0)

(define-code-watch :base 0 :bytes #x200000 :views (#x00000000 #x80000000 #xA0000000))

(defmacro ram-read32 (p) `(bswap 32 (mem-read 32 ,p)))

(defun fetch-cycles (addr phys)
  (declare (type u32 addr phys) (ignore addr phys))
  1)

(defun fetch-run-cycles (addr phys n)
  (declare (type u32 addr phys n) (ignore addr phys))
  n)

(defun fetch-line-cycles (addr phys n)
  (declare (type u32 addr phys n) (ignore addr phys))
  (logior (ash n 9) 256 1))

(defun ps1-cpu-charge (cpu)
  (declare (type mips cpu) (ignore cpu))
  (setq *now* (+ *now* 1))
  nil)

(defun ps1-cpu-step (cpu)
  (declare (type mips cpu))
  (r3000a-step cpu)
  (setq *insns* (+ *insns* 1))
  nil)

(declaim (notinline ps1-cpu-run))
(defun ps1-cpu-run (cpu)
  (declare (type mips cpu))
  (ps1-cpu-step cpu)
  nil)

;; Map KUSEG/KSEG0/KSEG1 RAM reads/fetches to flat guest memory [0..2 MiB) in PS1 little-endian order
(defun isa.mips:mips-bus-read8 (a)
  (declare (type u32 a))
  (mem-read 8 (logand a #x1FFFFF)))

(defun isa.mips:mips-bus-read16 (a)
  (declare (type u32 a))
  (bswap 16 (mem-read 16 (logand a #x1FFFFE))))

(defun isa.mips:mips-bus-read32 (a)
  (declare (type u32 a))
  (bswap 32 (mem-read 32 (logand a #x1FFFFC))))

(defun stub-store-off (a)
  "Map KUSEG/KSEG0 scratchpad (1F800000h/9F800000h) to test guest memory #x2000..#x23FF, else RAM [0..2 MiB)"
  (declare (type u32 a))
  (let ((sp (wrap 32 (- (logand a #x7FFFFFFF) #x1F800000))))
    (declare (type u32 sp))
    (if (< sp #x400) (+ #x2000 sp) (logand a #x1FFFFF))))

(defun isa.mips:mips-bus-write8 (a v)
  (declare (type u32 a v))
  (mem-write 8 (stub-store-off a) (logand (ash v (- (* 8 (logand a 3)))) #xFF))
  nil)

(defun isa.mips:mips-bus-write16 (a v)
  (declare (type u32 a v))
  (mem-write 16 (logand (stub-store-off a) #xFFFFFFFE)
             (bswap 16 (logand (ash v (- (* 8 (logand a 2)))) #xFFFF)))
  nil)

(defun isa.mips:mips-bus-write32 (a v)
  (declare (type u32 a v))
  (mem-write 32 (logand (stub-store-off a) #xFFFFFFFC) (bswap 32 v))
  nil)

(defun isa.mips:mips-bus-fetch32 (a)
  (declare (type u32 a))
  (setq *fetch-word* (bswap 32 (mem-read 32 (logand a #x1FFFFC))))
  *fetch-word*)
