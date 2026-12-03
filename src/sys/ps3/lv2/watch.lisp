;;;; watch.lisp - a watch on a few bytes of guest memory: each write there, who made it and where.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The kit's --watch ADDR[,LEN] (src/sys/ps3/main.lisp) starts it. The
;;;; watched bytes are compared with their last value after every PPU
;;;; instruction, HLE call and syscall (sched.lisp: the PPU then runs
;;;; interpreted, since recompiled blocks store straight to memory), after
;;;; every SPU instruction (spu.lisp: DMA puts and putllc included; in the
;;;; host mode the instruction and its check hold the machine lock), and
;;;; after the platform's turn (the RSX, timers, the SPU kernel of the HLE). A
;;;; change is one line: the bytes, the writer (a PPU thread, an SPU, or the
;;;; platform), the pc of its instruction or call, the bytes before and after.

(in-package :sys.ps3.lv2)

(defconstant watch-max 64)
(defconstant watch-ppu 0)
(defconstant watch-spu 1)
(defconstant watch-platform 2)

(declaim (type (unsigned-byte 32) *watch-ea* *watch-len*)
         (type (simple-array (unsigned-byte 8) (64)) *watch-snap*))
(defparameter *watch-ea* 0)
(defparameter *watch-len* 0)            ; 0: no watch
(defparameter *watch-snap* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0))

(defun watch-start (ea len)
  "watch LEN bytes (1..64) from EA: their bytes now are where changes count from"
  (declare (type (unsigned-byte 32) ea len))
  (setq *watch-ea* ea *watch-len* (min len watch-max))
  (dotimes (i *watch-len*) (setf (aref *watch-snap* i) (mem-read 8 (+ ea i)))))

(defun watch-check (kind id pc)
  "the line of a write, when the watched bytes changed since the last check:
   by KIND (WATCH-PPU: thread ID, WATCH-SPU: SPU ID, WATCH-PLATFORM) at PC"
  (declare (type (unsigned-byte 32) kind id) (type (unsigned-byte 64) pc))
  (unless (= *watch-len* 0)
    (let ((first watch-max) (last 0))
      (declare (type (unsigned-byte 32) first last))
      (dotimes (i *watch-len*)
        (unless (= (mem-read 8 (+ *watch-ea* i)) (aref *watch-snap* i))
          (when (= first watch-max) (setq first i))
          (setq last i)))
      (unless (= first watch-max)
        (host-write-string "watch: ")
        (host-write-hex (+ *watch-ea* first) 8)
        (host-write-string "..")
        (host-write-hex (+ *watch-ea* last) 8)
        (cond ((= kind watch-ppu) (host-write-string " by PPU thread ") (host-write-hex id 8))
              ((= kind watch-spu) (host-write-string " by SPU ") (host-write-udec id))
              (t (host-write-string " by the platform")))
        (unless (= kind watch-platform)
          (host-write-string " pc ")
          (host-write-hex pc 8))
        (host-write-string ": ")
        (dotimes (i (+ (- last first) 1)) (host-write-hex (aref *watch-snap* (+ first i)) 2))
        (host-write-string " -> ")
        (dotimes (i (+ (- last first) 1))
          (let ((b (mem-read 8 (+ *watch-ea* first i))))
            (host-write-hex b 2)
            (setf (aref *watch-snap* (+ first i)) b)))
        (host-newline)))))
