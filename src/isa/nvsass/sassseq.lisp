;;;; sassseq.lisp - instruction sequences every SM's run-time emitter shares: 64-bit integers, booleans and moves.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Over the SASS-* instructions of sm89-emit.lisp or sm6x-emit.lisp. A pair is an even register and the next one.
;;;; R0..R5 and P0 are the scratch registers the sequences name.

(in-package :isa.nvsass)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(sass-add64 sass-sub64 sass-add64-u32 sass-mul64 sass-shift64 sass-copy
            sass-pred-to-reg sass-pred-copy sass-reg-to-pred sass-const-to-pred)
          :isa.nvsass))

(defun sass-add64 (rd ra rb)
  "RD = RA + RB, all pairs"
  (declare (type u32 rd ra rb))
  (sass-iadd3 rd ra rb :carry-out 1)
  (sass-iadd3 (+ rd 1) (+ ra 1) (+ rb 1) :carry-in 1))

(defun sass-sub64 (rd ra rb)
  "RD = RA - RB, all pairs"
  (declare (type u32 rd ra rb))
  (sass-iadd3 rd ra rb :b-neg 1 :carry-out 1)
  (sass-iadd3 (+ rd 1) (+ ra 1) (+ rb 1) :b-neg 1 :carry-in 1))

(defun sass-add64-u32 (rd ra r32)
  "The pair RD = the pair RA + the word R32"
  (declare (type u32 rd ra r32))
  (sass-iadd3 rd ra r32 :carry-out 1)
  (sass-iadd3 (+ rd 1) (+ ra 1) +sass-rz+ :carry-in 1))

(defun sass-mul64 (rd ra rb)
  "RD = RA * RB, the low pair, by way of R0:R1"
  (declare (type u32 rd ra rb))
  (sass-imad 0 ra rb +sass-rz+)
  (sass-imul-hi 1 ra rb)
  (sass-imad 1 ra (+ rb 1) 1)
  (sass-imad 1 (+ ra 1) rb 1)
  (sass-mov-r rd 0)
  (sass-mov-r (+ rd 1) 1))

(defun sass-shift64 (rd ra rsh left-p signed-p)
  "RD = the pair RA shifted by the word RSH (0 to 63), LEFT-P or right, SIGNED-P for an arithmetic right shift, by way
of R4:R5 and P0"
  (declare (type u32 rd ra rsh left-p signed-p))
  (let ((shl-p (/= left-p 0))
        (asr-p (/= signed-p 0)))
    (sass-mov-i 4 32)
    (sass-lop3 4 rsh 4 +sass-rz+ #xC0)
    (sass-isetp-imm +sass-p0+ 5 0 4 0)
    (if shl-p
        (progn
          (sass-shf 4 ra rsh +sass-rz+ 0 3 :hi 0 :w 1)
          (sass-shf 5 ra rsh (+ ra 1) 0 3 :hi 1 :w 1)
          (sass-sel (+ rd 1) 4 5 +sass-p0+)
          (sass-sel rd +sass-rz+ 4 +sass-p0+))
        (let ((dt (if asr-p 2 3)))
          (declare (type u32 dt))
          (sass-shf 4 ra rsh (+ ra 1) 1 dt :hi 0 :w 1)
          (sass-shf 5 +sass-rz+ rsh (+ ra 1) 1 dt :hi 1 :w 1)
          (if asr-p
              (progn
                (sass-sel rd 5 4 +sass-p0+)
                (sass-mov-i 4 31)
                (sass-shf 4 +sass-rz+ 4 (+ ra 1) 1 2 :hi 1 :w 1)
                (sass-sel (+ rd 1) 4 5 +sass-p0+))
              (progn
                (sass-sel rd 5 4 +sass-p0+)
                (sass-sel (+ rd 1) +sass-rz+ 5 +sass-p0+)))))))

(defun sass-copy (dst src wide-p)
  "DST = SRC, a pair when WIDE-P"
  (declare (type u32 dst src wide-p))
  (sass-mov-r dst src)
  (when (/= wide-p 0) (sass-mov-r (+ dst 1) (+ src 1)))
  0)

(defun sass-pred-to-reg (rd pred-s)
  "RD = PRED-S as 0 or 1, by way of R4"
  (declare (type u32 rd pred-s))
  (sass-mov-i 4 1)
  (sass-sel rd 4 +sass-rz+ pred-s))

(defun sass-pred-copy (pd ps) (declare (type u32 pd ps)) (sass-plop3 pd ps +sass-pt+ #xF0))

(defun sass-reg-to-pred (pd rs) (declare (type u32 pd rs)) (sass-isetp pd 5 0 rs +sass-rz+))

(defun sass-const-to-pred (pd v) (declare (type u32 pd v)) (sass-isetp pd (if (/= v 0) 2 5) 0 +sass-rz+ +sass-rz+))
