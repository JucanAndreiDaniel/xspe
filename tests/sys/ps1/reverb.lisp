;;;; reverb.lisp - the SPU's declared reverb against the formula as this file spelled it before.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; SPU-REVERB (src/sys/ps1/spu.lisp) is the voice SPU1-REVERB-NET over the delay
;;;; line RV-WORK. OLD-SPU-REVERB below is the formula as spu.lisp wrote
;;;; it out before (its macros renamed), from [PSXSPX] "SPU Reverb Formula". Both
;;;; run from the same SPU RAM and registers, random but for ESA, on random
;;;; inputs; the work area and the outputs must be the same after each step.
;;;; ESA is also 0 and FFFFh, the longest and the shortest area, and in every
;;;; second case the address stands so near 7FFFEh that the steps go over it.

(in-package :sys.ps1)

(defmacro old-rv-vol (r) `(sext 16 (sreg ,r)))
(defmacro old-rv-reg (r) `(* 8 (sreg ,r)))
(defmacro old-rv-mul (a v) `(ash (* ,a ,v) -15))

;; its own copies of the work area's address, read and write, so that the DEFDELAY line is checked too
(defun old-rv-addr (off)
  "the work area's byte address OFF bytes from the current one, wrapped within ESA..7FFFEh"
  (declare (type s32 off))
  (let* ((base (logand (* 8 (sreg #x1A2)) #x7FFFE)) (size (- #x80000 base)))
    (if (= size 0)
        base
        (+ base (mod (+ (- *rv-cur* base) off) size)))))

(defun old-rv-read (off)
  (declare (type s32 off))
  (let ((a (old-rv-addr off)))
    (sext 16 (logior (aref *spu-ram* a) (ash (aref *spu-ram* (+ a 1)) 8)))))

(defun old-rv-write (off v)
  (declare (type s32 off v))
  (when (logbitp 7 (sreg #x1AA))
    (let ((a (old-rv-addr off)) (x (clamp16 v)))
      (setf (aref *spu-ram* a) (logand x #xFF) (aref *spu-ram* (+ a 1)) (logand (ash x -8) #xFF))))
  nil)

(defun old-spu-reverb (lin rin)
  "a 22050 Hz step of the reverb with input LIN RIN: *RV-OUTL* *RV-OUTR*"
  (declare (type s32 lin rin))
  (let* ((vwall (old-rv-vol #x1CE)) (viir (old-rv-vol #x1C4))
         (l (old-rv-mul lin (old-rv-vol #x1FC))) (r (old-rv-mul rin (old-rv-vol #x1FE)))
         (mlsame (old-rv-reg #x1D4)) (mrsame (old-rv-reg #x1D6)) (mldiff (old-rv-reg #x1E4)) (mrdiff (old-rv-reg #x1E6))
         (mlapf1 (old-rv-reg #x1F4)) (mrapf1 (old-rv-reg #x1F6)) (mlapf2 (old-rv-reg #x1F8)) (mrapf2 (old-rv-reg #x1FA))
         (dapf1 (old-rv-reg #x1C0)) (dapf2 (old-rv-reg #x1C2)) (vapf1 (old-rv-vol #x1D0)) (vapf2 (old-rv-vol #x1D2)))
    (declare (type s32 l r))
    ;; same side and different side reflections
    (old-rv-write mlsame (+ (old-rv-mul (- (+ l (old-rv-mul (old-rv-read (old-rv-reg #x1E0)) vwall)) (old-rv-read (- mlsame 2))) viir)
                        (old-rv-read (- mlsame 2))))
    (old-rv-write mrsame (+ (old-rv-mul (- (+ r (old-rv-mul (old-rv-read (old-rv-reg #x1E2)) vwall)) (old-rv-read (- mrsame 2))) viir)
                        (old-rv-read (- mrsame 2))))
    (old-rv-write mldiff (+ (old-rv-mul (- (+ l (old-rv-mul (old-rv-read (old-rv-reg #x1F2)) vwall)) (old-rv-read (- mldiff 2))) viir)
                        (old-rv-read (- mldiff 2))))
    (old-rv-write mrdiff (+ (old-rv-mul (- (+ r (old-rv-mul (old-rv-read (old-rv-reg #x1F0)) vwall)) (old-rv-read (- mrdiff 2))) viir)
                        (old-rv-read (- mrdiff 2))))
    ;; the combs
    (let ((lo (+ (old-rv-mul (old-rv-vol #x1C6) (old-rv-read (old-rv-reg #x1D8))) (old-rv-mul (old-rv-vol #x1C8) (old-rv-read (old-rv-reg #x1DC)))
                 (old-rv-mul (old-rv-vol #x1CA) (old-rv-read (old-rv-reg #x1E8))) (old-rv-mul (old-rv-vol #x1CC) (old-rv-read (old-rv-reg #x1EC)))))
          (ro (+ (old-rv-mul (old-rv-vol #x1C6) (old-rv-read (old-rv-reg #x1DA))) (old-rv-mul (old-rv-vol #x1C8) (old-rv-read (old-rv-reg #x1DE)))
                 (old-rv-mul (old-rv-vol #x1CA) (old-rv-read (old-rv-reg #x1EA))) (old-rv-mul (old-rv-vol #x1CC) (old-rv-read (old-rv-reg #x1EE))))))
      (declare (type s32 lo ro))
      ;; the all-pass filters
      (setq lo (- lo (old-rv-mul vapf1 (old-rv-read (- mlapf1 dapf1)))))
      (old-rv-write mlapf1 lo)
      (setq lo (+ (old-rv-mul lo vapf1) (old-rv-read (- mlapf1 dapf1))))
      (setq ro (- ro (old-rv-mul vapf1 (old-rv-read (- mrapf1 dapf1)))))
      (old-rv-write mrapf1 ro)
      (setq ro (+ (old-rv-mul ro vapf1) (old-rv-read (- mrapf1 dapf1))))
      (setq lo (- lo (old-rv-mul vapf2 (old-rv-read (- mlapf2 dapf2)))))
      (old-rv-write mlapf2 lo)
      (setq lo (+ (old-rv-mul lo vapf2) (old-rv-read (- mlapf2 dapf2))))
      (setq ro (- ro (old-rv-mul vapf2 (old-rv-read (- mrapf2 dapf2)))))
      (old-rv-write mrapf2 ro)
      (setq ro (+ (old-rv-mul ro vapf2) (old-rv-read (- mrapf2 dapf2))))
      (setq *rv-outl* (old-rv-mul (clamp16 lo) (old-rv-vol #x184)) *rv-outr* (old-rv-mul (clamp16 ro) (old-rv-vol #x186)))))
  ;; "BufferAddress = MAX(ESA, (BufferAddress+2) AND 7FFFEh)"
  (setq *rv-cur* (max (logand (* 8 (sreg #x1A2)) #x7FFFE) (logand (+ *rv-cur* 2) #x7FFFE)))
  nil)

(defparameter *fails* 0)
(defparameter *nonzero* 0)
(defparameter *round* 0)
(defvar *seed* 12345)
(defun rnd (n) (setq *seed* (ldb (byte 32 0) (+ (* *seed* 1103515245) 12345))) (mod (ash *seed* -8) n))

(defun snapshot () (list *rv-outl* *rv-outr* *rv-cur* (copy-seq *spu-ram*)))

(dotimes (i #x80000) (setf (aref *spu-ram* i) (rnd 256)))
(dotimes (case 200)
  (dotimes (i #x40) (setf (sreg (+ #x1C0 (* 2 i))) (rnd 65536)))
  (setf (sreg #x184) (rnd 65536) (sreg #x186) (rnd 65536))
  (setf (sreg #x1A2) (case (mod case 5) (0 0) (1 #xFFFF) (t (+ #xE000 (rnd #x1000)))) (sreg #x1AA) (if (= (rnd 4) 0) 0 #x80))
  (dotimes (i 2048) (setf (aref *spu-ram* (- #x7FFFF i)) (rnd 256) (aref *spu-ram* (+ #x70000 i)) (rnd 256)))
  (setq *rv-cur* (if (oddp case) (- #x7FFFE (* 2 (rnd 4))) (logand (* 8 (sreg #x1A2)) #x7FFFE)))
  (let ((ram (copy-seq *spu-ram*)) (cur *rv-cur*) (lin (- (rnd 65536) 32768)) (rin (- (rnd 65536) 32768)))
    (dotimes (k 4) (old-spu-reverb lin rin))
    (when (< *rv-cur* cur) (setq *round* (+ *round* 1)))
    (let ((old (snapshot)))
      (replace *spu-ram* ram) (setq *rv-cur* cur)
      (dotimes (k 4) (spu-reverb lin rin))
      (unless (and (= *rv-outl* 0) (= *rv-outr* 0)) (setq *nonzero* (+ *nonzero* 1)))
      (unless (equalp old (snapshot))
        (setq *fails* (+ *fails* 1))
        (format t "case ~D: BAD~%" case)))))
(format t "the reverb network against the formula: 200 cases of 4 steps (~D with an output not 0, ~D over the area's end), ~D differ~%"
        *nonzero* *round* *fails*)
