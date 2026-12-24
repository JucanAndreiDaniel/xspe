;;;; state.lisp - Sunplus S+core architected state, condition flags, DSP saturation and helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.score)

(defisa score32 :width 32 :endian :little :state score
  :doc "Sunplus S+core 32-bit instruction format (top 2 P-bits stripped to 00)")

(defisa score16 :width 16 :endian :little :state score
  :doc "Sunplus S+core 16-bit compressed instruction format (top P-bit stripped to 0)")

(defisa score48 :width 48 :endian :little :state score
  :doc "Sunplus S+core 3 48-bit instruction format (top 3 P-bits stripped to 000)")

(defstruct (score (:conc-name score-))
  (r (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
     :type (simple-array (unsigned-byte 32) (32)))
  (rnext (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
         :type (simple-array (unsigned-byte 32) (32)))
  (cr (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
      :type (simple-array (unsigned-byte 32) (32)))
  (sr (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
      :type (simple-array (unsigned-byte 32) (32)))
  (cop (make-array 96 :element-type '(unsigned-byte 32) :initial-element 0)
       :type (simple-array (unsigned-byte 32) (96)))
  (tlb (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
       :type (simple-array (unsigned-byte 32) (16)))
  (ceh 0 :type (unsigned-byte 32))
  (cel 0 :type (unsigned-byte 32))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (branch-taken 0 :type (unsigned-byte 8))
  (pce-active 0 :type (unsigned-byte 8))
  (wmask 0 :type (unsigned-byte 32))
  (ll-valid 0 :type (unsigned-byte 8))
  (ll-addr 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 32))
  (halted 0 :type (unsigned-byte 8)))

(defconstant +exc-none+    0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-syscall+ 2)
(defconstant +exc-trap+    3)
(defconstant +exc-break+   4)
(defconstant +exc-divzero+ 5)

(defexceptions score :place (score-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:syscall +exc-syscall+)
          (:trap +exc-trap+) (:break +exc-break+) (:divzero +exc-divzero+)))

(defregs score
  (r   :count 32 :width 32 :role :gpr :slot score-r)
  (cr  :count 32 :width 32 :slot score-cr)
  (sr  :count 32 :width 32 :slot score-sr)
  (ceh :width 32 :slot score-ceh)
  (cel :width 32 :slot score-cel))

(defcontrol score :pc (score-pc cpu) :npc (score-npc cpu)
  :addr-width 32 :storage 32 :insn-bytes 4 :rel-base :pc)

(defmem score :order :le :addr-width 32)

(defun score-take-branch (cpu target)
  (declare (type score cpu) (type (unsigned-byte 32) target))
  (with-isa (score32)
    (setf (score-branch-taken cpu) 1)
    (branch-to (wrap 32 target)))
  nil)

;;; ---- Condition flag bits in CR1 (COND) and PSR in CR0 ---------------------
;;; CR1 (COND): bit 0 = C (carry / no-borrow), bit 1 = V (overflow),
;;;             bit 2 = Z (zero), bit 3 = N (negative), bit 4 = T (test).
;;; CR0 (PSR):  bit 0 = IE (interrupt enable).
;;; CR5 = EPC, CR29 = DEPC; SR0 = CNT, SR1 = LCR, SR2 = SCR.

(defun score-r-read (cpu idx)
  (declare (type (unsigned-byte 8) idx))
  (aref (score-r cpu) (logand idx 31)))

(defun score-r-write (cpu idx val)
  (declare (type (unsigned-byte 8) idx) (type (unsigned-byte 32) val))
  (let ((i (logand idx 31))
        (v (wrap 32 val)))
    (if (/= (score-pce-active cpu) 0)
        (progn
          (setf (aref (score-rnext cpu) i) v)
          (setf (score-wmask cpu) (logior (score-wmask cpu) (ash 1 i))))
        (setf (aref (score-r cpu) i) v))
    v))

(defun score-pce-begin (cpu)
  (dotimes (i 32)
    (setf (aref (score-rnext cpu) i) (aref (score-r cpu) i)))
  (setf (score-wmask cpu) 0 (score-pce-active cpu) 1))

(defun score-pce-commit (cpu)
  (let ((m (score-wmask cpu)))
    (dotimes (i 32)
      (when (logbitp i m)
        (setf (aref (score-r cpu) i) (aref (score-rnext cpu) i)))))
  (setf (score-wmask cpu) 0 (score-pce-active cpu) 0))

(defun score-sext32 (val bits)
  (declare (type (unsigned-byte 32) val) (type (unsigned-byte 8) bits))
  (let ((m (ash 1 (1- bits))))
    (wrap 32 (- (logxor (logand val (- (ash 1 bits) 1)) m) m))))

(defun score-s32 (v)
  (declare (type (unsigned-byte 32) v))
  (if (logbitp 31 v) (- v #x100000000) v))

(defun score-s16 (v)
  (declare (type (unsigned-byte 32) v))
  (let ((h (logand v #xFFFF)))
    (if (logbitp 15 h) (- h #x10000) h)))

(defun score-sat32 (v)
  (cond ((> v #x7FFFFFFF) #x7FFFFFFF)
        ((< v #x-80000000) #x80000000)
        (t (wrap 32 v))))

(defsemantics score32 score-cond-c () (if (logbitp 0 (reg cr 1)) 1 0))
(defun score-cond-v (cpu) (if (logbitp 1 (aref (score-cr cpu) 1)) 1 0))
(defun score-cond-z (cpu) (if (logbitp 2 (aref (score-cr cpu) 1)) 1 0))
(defun score-cond-n (cpu) (if (logbitp 3 (aref (score-cr cpu) 1)) 1 0))
(defun score-cond-t (cpu) (if (logbitp 4 (aref (score-cr cpu) 1)) 1 0))

(defun score-set-flags (cpu n z c v)
  (declare (type (unsigned-byte 8) n z c v))
  (let ((old (aref (score-cr cpu) 1)))
    (setf (aref (score-cr cpu) 1)
          (logior (logand old #xFFFFFFF0)
                  (if (/= c 0) 1 0)
                  (if (/= v 0) 2 0)
                  (if (/= z 0) 4 0)
                  (if (/= n 0) 8 0)))))

(defun score-set-nz (cpu res)
  (declare (type (unsigned-byte 32) res))
  (let ((old (aref (score-cr cpu) 1)))
    (setf (aref (score-cr cpu) 1)
          (logior (logand old #xFFFFFFF3)
                  (if (= res 0) 4 0)
                  (if (logbitp 31 res) 8 0)))))

(defsemantics score32 score-set-nzc ((res (unsigned-byte 32)) (c (unsigned-byte 8)))
  (let ((old (reg cr 1)))
    (set-reg cr 1 (logior (logand old #xFFFFFFF2)
                          (if (/= c 0) 1 0)
                          (if (= res 0) 4 0)
                          (if (logbitp 31 res) 8 0)))))

(defun score-set-t (cpu bit)
  (declare (type (unsigned-byte 8) bit))
  (let ((old (aref (score-cr cpu) 1)))
    (setf (aref (score-cr cpu) 1)
          (if (/= bit 0) (logior old 16) (logand old #xFFFFFFEF)))))

(defun score-add-flags (cpu a b cin)
  "Compute a + b + cin, update N/Z/C/V, return 32-bit result."
  (declare (type (unsigned-byte 32) a b) (type (unsigned-byte 8) cin))
  (let* ((sum (+ a b cin))
         (res (wrap 32 sum))
         (c (if (> sum #xFFFFFFFF) 1 0))
         (v (if (and (eq (logbitp 31 a) (logbitp 31 b))
                     (not (eq (logbitp 31 a) (logbitp 31 res))))
                1 0)))
    (score-set-flags cpu (if (logbitp 31 res) 1 0) (if (= res 0) 1 0) c v)
    res))

(defun score-sub-flags (cpu a b bin)
  "Compute a - b - bin, update N/Z/C/V (ARM-style C=1 means no borrow), return 32-bit result."
  (declare (type (unsigned-byte 32) a b) (type (unsigned-byte 8) bin))
  (let* ((diff (- a b bin))
         (res (wrap 32 diff))
         (c (if (>= diff 0) 1 0))
         (v (if (and (not (eq (logbitp 31 a) (logbitp 31 b)))
                     (not (eq (logbitp 31 a) (logbitp 31 res))))
                1 0)))
    (score-set-flags cpu (if (logbitp 31 res) 1 0) (if (= res 0) 1 0) c v)
    res))

(defun score-cond-p (cpu cc)
  "Evaluate 4-bit S+core condition code (0..15). Condition 14 (cnz) decrements SR0 (CNT) when non-zero."
  (declare (type (unsigned-byte 8) cc))
  (let ((c (score-cond-c cpu))
        (v (score-cond-v cpu))
        (z (score-cond-z cpu))
        (n (score-cond-n cpu)))
    (case cc
      (0  (/= c 0))                  ; cs
      (1  (= c 0))                   ; cc
      (2  (and (/= c 0) (= z 0)))    ; gtu
      (3  (or (= c 0) (/= z 0)))     ; leu
      (4  (/= z 0))                  ; eq
      (5  (= z 0))                   ; ne
      (6  (and (= z 0) (= n v)))     ; gt
      (7  (or (/= z 0) (/= n v)))    ; le
      (8  (= n v))                   ; ge
      (9  (/= n v))                  ; lt
      (10 (/= n 0))                  ; mi
      (11 (= n 0))                   ; pl
      (12 (/= v 0))                  ; vs
      (13 (= v 0))                   ; vc
      (14 (let ((cnt (aref (score-sr cpu) 0)))
            (if (/= cnt 0)
                (progn (setf (aref (score-sr cpu) 0) (wrap 32 (- cnt 1))) t)
                nil)))               ; cnz
      (t t))))                       ; always

(defsemantics score32 score-ce-read ()
  (logior (ash (reg ceh) 32) (reg cel)))

(defsemantics score32 score-ce-write ((val64 (unsigned-byte 64)))
  (progn (set-reg ceh (logand (ash val64 -32) #xFFFFFFFF))
         (set-reg cel (logand val64 #xFFFFFFFF))))

(defsemantics score32 score-ce-accum ((prod (unsigned-byte 64)) (sub-p boolean) (zero-p boolean))
  "Accumulate 64-bit signed/unsigned product PROD into (CEH:CEL)."
  (let* ((acc (if zero-p 0 (score-ce-read cpu)))
         (res (if sub-p (wrap 64 (- acc prod)) (wrap 64 (+ acc prod)))))
    (score-ce-write cpu res)
    res))

(defsemantics score32 score-ce-accum-sat ((prod (unsigned-byte 64)) (sub-p boolean))
  "Saturating 64-bit signed accumulate into (CEH:CEL) for .fs fractional DSP MAC."
  (let* ((a (score-ce-read cpu))
         (sa (if (logbitp 63 a) 1 0))
         (sb (if (logbitp 63 prod) 1 0))
         (res (if sub-p (wrap 64 (- a prod)) (wrap 64 (+ a prod))))
         (sr (if (logbitp 63 res) 1 0))
         (ovf (if sub-p
                  (and (/= sa sb) (/= sa sr))
                  (and (= sa sb) (/= sa sr)))))
    (when ovf
      (setq res (if (= sa 0) #x7FFFFFFFFFFFFFFF #x8000000000000000))
      (set-reg cr 1 (logior (reg cr 1) 2)))
    (score-ce-write cpu res)
    res))

(defun score-clz32 (v)
  (declare (type (unsigned-byte 32) v))
  (let ((cnt 0))
    (declare (type (unsigned-byte 8) cnt))
    (loop while (and (< cnt 32) (not (logbitp (- 31 cnt) v)))
          do (setq cnt (+ cnt 1)))
    cnt))

(defsemantics score32 score-raise ((code (unsigned-byte 32)))
  (progn (set-reg cr 5 (score-pc cpu))
         (set-reg cr 2 code)
         (setf (score-exc cpu) code))
  nil)
