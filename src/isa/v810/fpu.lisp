;;;; fpu.lisp - NEC V810 IEEE 754 single-precision FPU (0x3E) and VUE extended ops (XB, XH, REV, MPYHW).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.v810)

;;; ---- Standard NEC V810 Format VII IEEE 754 Single-Precision FPU ------------

(defsemantics v810 v810-fp-set-cc ((res (unsigned-byte 32)))
  "Update PSW Z/S/OV/CY for V810 FP arithmetic result RES (Z=zero, S=sign, OV=0, CY=sign)."
  (let ((z (b2i (= (logand res #x7FFFFFFF) 0)))
        (s (bit-at res 31)))
    (v810-set-zsoc cpu (if (/= z 0) 0 (logior (ash s 31) 1)) 0 s)))

(defv810 cmpf-s (:asm "cmpf.s" r1 r2) (:doc "FP Compare Single (r2 - r1 -> PSW)")
  (let* ((a (reg gpr r2)) (b (reg gpr r1))
         (eq (feq :f32 a b))
         (lt (flt :f32 a b)))
    (v810-fp-accrue cpu (fflags feq :f32 a b))
    (v810-set-zsoc cpu (if (/= eq 0) 0 (if (/= lt 0) #x80000000 1)) 0 lt)))

(defv810 cvt-ws (:asm "cvt.ws" r1 r2) (:doc "Convert Signed Int32 (r1) to Single Float (r2)")
  (let* ((v (sext 32 (reg gpr r1)))
         (res (int-to-f :f32 :rne v)))
    (v810-fp-accrue cpu (fflags int-to-f :f32 :rne v))
    (v810-fp-set-cc cpu res)
    (set-reg gpr r2 res)))

(defv810 cvt-sw (:asm "cvt.sw" r1 r2) (:doc "Convert Single Float (r1) to Signed Int32 (r2, RNE)")
  (let ((a (reg gpr r1)))
    (if (fnan-p :f32 a)
        (progn (v810-fp-accrue cpu 1)
               (v810-set-zso cpu #x80000000 0)
               (set-reg gpr r2 #x80000000))
        (let ((res (wrap 32 (fcvt-to-int :f32 :rne a -2147483648 2147483647))))
          (v810-fp-accrue cpu (fflags fcvt-to-int :f32 :rne a -2147483648 2147483647))
          (v810-set-zso cpu res 0)
          (set-reg gpr r2 res)))))

(defv810 trnc-sw (:asm "trnc.sw" r1 r2) (:doc "Truncate Single Float (r1) to Signed Int32 (r2, RTZ)")
  (let ((a (reg gpr r1)))
    (if (fnan-p :f32 a)
        (progn (v810-fp-accrue cpu 1)
               (v810-set-zso cpu #x80000000 0)
               (set-reg gpr r2 #x80000000))
        (let ((res (wrap 32 (fcvt-to-int :f32 :rtz a -2147483648 2147483647))))
          (v810-fp-accrue cpu (fflags fcvt-to-int :f32 :rtz a -2147483648 2147483647))
          (v810-set-zso cpu res 0)
          (set-reg gpr r2 res)))))

(defv810 addf-s (:asm "addf.s" r1 r2) (:doc "FP Add Single (r2 += r1)")
  (let* ((a (reg gpr r2)) (b (reg gpr r1))
         (res (fadd :f32 :rne a b)))
    (v810-fp-accrue cpu (fflags fadd :f32 :rne a b))
    (v810-fp-set-cc cpu res)
    (set-reg gpr r2 res)))

(defv810 subf-s (:asm "subf.s" r1 r2) (:doc "FP Subtract Single (r2 -= r1)")
  (let* ((a (reg gpr r2)) (b (reg gpr r1))
         (res (fsub :f32 :rne a b)))
    (v810-fp-accrue cpu (fflags fsub :f32 :rne a b))
    (v810-fp-set-cc cpu res)
    (set-reg gpr r2 res)))

(defv810 mulf-s (:asm "mulf.s" r1 r2) (:doc "FP Multiply Single (r2 *= r1)")
  (let* ((a (reg gpr r2)) (b (reg gpr r1))
         (res (fmul :f32 :rne a b)))
    (v810-fp-accrue cpu (fflags fmul :f32 :rne a b))
    (v810-fp-set-cc cpu res)
    (set-reg gpr r2 res)))

(defv810 divf-s (:asm "divf.s" r1 r2) (:doc "FP Divide Single (r2 /= r1)")
  (let* ((a (reg gpr r2)) (b (reg gpr r1))
         (res (fdiv :f32 :rne a b)))
    (v810-fp-accrue cpu (fflags fdiv :f32 :rne a b))
    (v810-fp-set-cc cpu res)
    (set-reg gpr r2 res)))

;;; ---- VUE Extended Opcodes under 0x3E (XB, XH, REV, MPYHW) ------------------

(defv810 xb (:asm "xb" r1 r2) (:doc "Exchange Low Bytes of r2 (VUE)")
  (declare (ignore r1))
  (let ((v (reg gpr r2)))
    (set-reg gpr r2 (logior (logand v #xFFFF0000)
                            (ash (bit-field v 0 8) 8)
                            (bit-field v 8 8)))))

(defv810 xh (:asm "xh" r1 r2) (:doc "Exchange Halfwords of r2 (VUE)")
  (declare (ignore r1))
  (let ((v (reg gpr r2)))
    (set-reg gpr r2 (logior (ash (bit-field v 0 16) 16)
                            (bit-field v 16 16)))))

(defun-in-place v810-bitrev32 (x)
  "Bit-reverse 32-bit unsigned word X."
  (declare (type (unsigned-byte 32) x))
  (let ((r 0))
    (declare (type (unsigned-byte 32) r))
    (dotimes (b 32 r)
      (when (/= (bit-at x b) 0)
        (setq r (logior r (ash 1 (- 31 b))))))))

(defv810 rev (:asm "rev" r1 r2) (:doc "Bit-Reverse 32-bit Register r1 -> r2 (VUE)")
  (set-reg gpr r2 (v810-bitrev32 (reg gpr r1))))

(defv810 mpyhw (:asm "mpyhw" r1 r2) (:doc "Signed 16x16->32 Halfword Multiply r2 = sext16(r2)*sext16(r1) (VUE)")
  (set-reg gpr r2 (wrap 32 (* (sext 16 (reg gpr r2)) (sext 16 (reg gpr r1))))))
