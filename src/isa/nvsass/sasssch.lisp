;;;; sasssch.lisp - the scoreboard and code buffer a run-time SASS emitter keeps, for each SM alike.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; sm89-emit.lisp (SM75 and later, 128-bit words) and sm6x-emit.lisp (Pascal, 64-bit words in 32-byte
;;;; bundles) give the same SASS-* instruction functions over this state, so one compiler
;;;; (src/isel/grvnv.lisp) drives both. The build's nvsass model selects the emitter file.
;;;;
;;;; An instruction of variable latency writes its result under barrier 0. A barrier is waited for once,
;;;; before the next instruction that reads or writes one of its registers, and the wait clears them all.

(in-package :isa.nvsass)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(+sass-rz+ +sass-pt+ +sass-p0+ +sass-max-regs+ +sass-max-code+
            *sass-code-lo* *sass-code-hi* *sass-pc* *sass-max-gpr* *sass-why*
            sass-refuse sass-reset sass-touch-gpr sass-wait-regs sass-note-wr sass-note-pred sass-note-rd sass-flush
            sass-symbol)
          :isa.nvsass)

  (defun sass-symbol (fmt package)
    "The symbol FMT makes with the emitter's name (SM89 or SM6X), interned in PACKAGE and exported"
    (let ((s (intern (format nil fmt (nvsass-model-case ((:sm60 :sm61) "SM6X") (t "SM89"))) package)))
      (export s package)
      s)))

(defconstant +sass-rz+ 255)
(defconstant +sass-pt+ 7)
(defconstant +sass-p0+ 0 "the scratch predicate: a carry, a compare on its way to a register, a branch")
(defconstant +sass-max-regs+ 254 "R0..R253 allocate: R254 has no pair, R255 is RZ")
(defconstant +sass-max-code+ 32768)
;; SM89 puts a store's register read under barrier 0 too. Pascal reads the sources of each variable-latency
;; instruction late, under barrier 1, so its wait names both.
(defconstant +sass-wait-mask+ (nvsass-model-case ((:sm60 :sm61) 3) (t 1)))

(declaim (type (simple-array (unsigned-byte 64) (32768)) *sass-code-lo* *sass-code-hi*)
         (type (simple-array (unsigned-byte 8) (256)) *sass-reg-bar*)
         (type (simple-array (unsigned-byte 8) (8)) *sass-pred-bar*)
         (type u32 *sass-pc* *sass-wr-pending* *sass-rd-pending* *sass-max-gpr* *sass-why*))
(defvar *sass-code-lo* (make-array +sass-max-code+ :element-type '(unsigned-byte 64) :initial-element 0))
(defvar *sass-code-hi* (make-array +sass-max-code+ :element-type '(unsigned-byte 64) :initial-element 0)
  "the word's high half (SM89), or the instruction's 21 bits of scheduling control (Pascal)")
(defvar *sass-pc* 0 "instructions in the code buffer")
(defvar *sass-reg-bar* (make-array 256 :element-type 'u8 :initial-element 0))
(defvar *sass-pred-bar* (make-array 8 :element-type 'u8 :initial-element 0))
(defvar *sass-wr-pending* 0)
(defvar *sass-rd-pending* 0)
(defvar *sass-max-gpr* 7)
(defvar *sass-why* 0 "Refusal code: 0 ok, 1 overflow, 2 unsupported, 3 binding >= 8, 4 capacity, 5 regs.")

(defun sass-refuse (code)
  "Record first nonzero refusal CODE and return 0."
  (declare (type u32 code))
  (when (= *sass-why* 0) (setq *sass-why* code))
  0)

(defun sass-clear-bar ()
  (dotimes (r 256) (setf (aref *sass-reg-bar* r) 0))
  (dotimes (p 8) (setf (aref *sass-pred-bar* p) 0))
  (setq *sass-wr-pending* 0 *sass-rd-pending* 0)
  0)

(defun sass-reset ()
  (setq *sass-pc* 0 *sass-max-gpr* 7 *sass-why* 0)
  (sass-clear-bar))

(defun sass-touch-gpr (r wide-p)
  "Count R (and R + 1 when WIDE-P) in the program's register use."
  (declare (type u32 r wide-p))
  (when (< r +sass-max-regs+)
    (let ((hi (if (/= wide-p 0) (+ r 1) r)))
      (declare (type u32 hi))
      (when (> hi *sass-max-gpr*) (setq *sass-max-gpr* hi))))
  0)

(defun sass-reg-waits-p (r wide-p)
  (declare (type u32 r wide-p))
  (the u32 (if (and (< r 255)
                    (or (/= (aref *sass-reg-bar* r) 0)
                        (and (/= wide-p 0) (< (+ r 1) 255) (/= (aref *sass-reg-bar* (+ r 1)) 0))))
               1 0)))

(defun sass-pred-waits-p (p)
  (declare (type u32 p))
  (the u32 (if (and (< p 7) (/= (aref *sass-pred-bar* p) 0)) 1 0)))

(defun sass-wait-regs (r1 r2 r3 r1-w r2-w r3-w writes-p rd rd-w ps pdest)
  "Return the barrier wait mask if any source or destination awaits a barrier, else 0."
  (declare (type u32 r1 r2 r3 r1-w r2-w r3-w writes-p rd rd-w ps pdest))
  (if (or (and (/= writes-p 0) (/= *sass-rd-pending* 0))
          (= (sass-pred-waits-p ps) 1) (= (sass-pred-waits-p pdest) 1)
          (= (sass-reg-waits-p rd rd-w) 1) (= (sass-reg-waits-p r1 r1-w) 1)
          (= (sass-reg-waits-p r2 r2-w) 1) (= (sass-reg-waits-p r3 r3-w) 1))
      (progn (sass-clear-bar) +sass-wait-mask+)
      0))

(defun sass-note-wr (rd wide-p)
  "RD (and RD + 1 when WIDE-P) is written under barrier 0."
  (declare (type u32 rd wide-p))
  (when (< rd 255)
    (setf (aref *sass-reg-bar* rd) 1)
    (when (and (/= wide-p 0) (< (+ rd 1) 255))
      (setf (aref *sass-reg-bar* (+ rd 1)) 1))
    (setq *sass-wr-pending* 1))
  0)

(defun sass-note-pred (pd)
  "Predicate PD is written under barrier 0."
  (declare (type u32 pd))
  (when (< pd 7)
    (setf (aref *sass-pred-bar* pd) 1)
    (setq *sass-wr-pending* 1))
  0)

(defun sass-note-rd ()
  "An instruction still reads its source registers: the next register write waits."
  (setq *sass-rd-pending* 1)
  0)

(defun sass-flush ()
  "Return the wait mask of every pending barrier and clear them."
  (the u32 (if (or (/= *sass-wr-pending* 0) (/= *sass-rd-pending* 0))
               (progn (sass-clear-bar) +sass-wait-mask+)
               0)))

(defun sass-put (lo hi)
  "Append LO and HI at *SASS-PC* -> the instruction's index."
  (declare (type u64 lo hi))
  (when (>= *sass-pc* +sass-max-code+)
    (return-from sass-put (sass-refuse 4)))
  (let ((idx *sass-pc*))
    (declare (type u32 idx))
    (setf (aref *sass-code-lo* idx) lo
          (aref *sass-code-hi* idx) hi)
    (incf *sass-pc*)
    idx))
