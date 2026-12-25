;; Espresso (Wii U tri-core 750CL) lowered to C under -Werror (lower_ppu_espresso) and evaluated
;; (ppu_espresso_lower): PVR, PIR/UPIR, HID4[SBE] high BATs, HID5, paired singles and GQR quantization.
(in-package :isa.ppc)

(defconstant +org+ #x10000)
(defparameter *prog*
  (coerce (ppu-assemble
           '((mfspr 3 287)                                ; r3 = PVR (#x70010201)
             (mfspr 4 1023)                               ; r4 = PIR (2)
             (mfspr 5 1007)                               ; r5 = UPIR (2)
             (lis 6 #x8000) (ori 6 6 #x0001) (mtspr 944 6) (mfspr 7 944) ; HID5
             (lis 6 #x0200) (mtspr 1011 6)                ; HID4[SBE] = 1
             (lis 6 #xA000) (ori 6 6 #x1FFF) (mtspr 570 6)
             (lis 6 #x2000) (ori 6 6 #x0002) (mtspr 571 6)
             (lis 8 2) (li 9 256) (sth 9 0 8) (li 9 -512) (sth 9 2 8)
             (psq_l 1 0 8 0 1) (ps_add 2 1 1) (psq_st 2 8 8 0 1)
             (lwz 10 8 8))
           +org+)
          'vector))
(declaim (type (simple-array (unsigned-byte 32) (24)) *prog*))
(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(defun show-hex (label v w)
  (declare (type (unsigned-byte 64) v) (type (unsigned-byte 8) w))
  (host-write-string label)
  (host-write-hex v w)
  (host-newline))

(define-entry main "main" ()
  (let ((cpu *cpu*))
    (dotimes (i (length *prog*))
      (with-isa (ppu) (set-mem 32 (+ +org+ (* 4 i)) (aref *prog* i))))
    (setf (ppu-pc cpu) +org+ (ppu-msr cpu) #x2000
          (aref (ppu-spr cpu) +spr-pir+) 2
          (ppu-hid2 cpu) #xF0000000
          (aref (ppu-spr cpu) 913) #x08070807)
    (let ((n (ppu-run cpu (+ +org+ (* 4 (length *prog*))) 100)))
      (host-write-string "ran ")
      (host-write-dec n)
      (host-newline))
    (show-hex "pvr " (aref (ppu-gpr cpu) 3) 8)
    (show-hex "pir " (aref (ppu-gpr cpu) 4) 8)
    (show-hex "upir " (aref (ppu-gpr cpu) 5) 8)
    (show-hex "hid5 " (aref (ppu-gpr cpu) 7) 8)
    (show-hex "psq " (aref (ppu-gpr cpu) 10) 8)
    (setf (ppu-msr cpu) #x2030)
    (show-hex "dbat5 " (ppc-translate cpu #xA0005678 0) 8)))
