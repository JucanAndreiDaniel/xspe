;; The Gekko's quantized loads and stores lowered to C (lower_ppu_pslower): every load type (single,
;; u8, u16, s8, s16) with a scale, the stores clamped, a paired add; assembled at compile time, run
;; by ppu-run, and the lowered program must print what ppu_pslower (ctil --eval, with run.lisp
;; calling main) prints. A dequantized integer wider than the C types it lowers to fails here.
(in-package :isa.ppc)

(defconstant +org+ #x10000)
;; GQR1: load s16 scale 8, store s8 scale 2; GQR2: load u8 scale -1 (x 2), store u16 scale 0;
;; GQR3: load u16 scale 4, store u8 scale 0; GQR4: load s8 scale 0, store s16 scale 1;
;; memory at #x20000: s16 256, -256 (-> 1, -1); at +4 the u8s 3, 200 (-> 6, 400); at +8 the
;; u16s 65535, 32 (-> 4095.9375, 2); at +12 the s8s -128, 127. Worked out by hand: f1 (1, -1),
;; f2 (6, 400), f3 (4095.9375, 2), f4 (-128, 127), f5 (1, 1.0: W), f6 = f1 + f2 (7, 399); the
;; stores: s8 x4 04 FC, s8 x4 clamped 18 7F, u16 0006 0190, u8 clamped FF 02, s16 x2 FF00 00FE
(defparameter *prog*
  (coerce (ppu-assemble
           '((lis 3 2) (li 4 256) (sth 4 0 3) (li 4 -256) (sth 4 2 3)
             (li 4 #x3C8) (sth 4 4 3)
             (li 4 -1) (sth 4 8 3) (li 4 32) (sth 4 10 3)
             (li 4 #x-7F81) (sth 4 12 3)
             (psq_l 1 0 3 0 1) (psq_l 2 4 3 0 2) (psq_l 3 8 3 0 3) (psq_l 4 12 3 0 4)
             (psq_l 5 0 3 1 1)
             (ps_add 6 1 2)
             (psq_st 1 16 3 0 1) (psq_st 2 20 3 0 1) (psq_st 2 24 3 0 2) (psq_st 3 28 3 0 3)
             (psq_st 4 32 3 0 4)
             (lwz 5 16 3) (lwz 6 20 3) (lwz 7 24 3) (lwz 8 28 3) (lwz 9 32 3))
           +org+)
          'vector))
(declaim (type (simple-array (unsigned-byte 32) (29)) *prog*))
(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(defun show-f (r)
  (declare (type (unsigned-byte 8) r))
  (host-write-string "f")
  (host-write-dec r)
  (host-write-string " ")
  (host-write-hex (aref (ppu-fpr *cpu*) r) 16)
  (host-write-string " ")
  (host-write-hex (aref (ppu-ps1 *cpu*) r) 16)
  (host-newline))

(defun show-r (r)
  (declare (type (unsigned-byte 8) r))
  (host-write-string "r")
  (host-write-dec r)
  (host-write-string " ")
  (host-write-hex (aref (ppu-gpr *cpu*) r) 8)
  (host-newline))

(define-entry main "main" ()
  (let ((cpu *cpu*))
    (dotimes (i (length *prog*))
      (with-isa (ppu) (set-mem 32 (+ +org+ (* 4 i)) (aref *prog* i))))
    (setf (ppu-pc cpu) +org+ (ppu-msr cpu) #x2000
          (ppu-hid2 cpu) #xF0000000
          (aref (ppu-spr cpu) 913) #x08070206 (aref (ppu-spr cpu) 914) #x3F040005
          (aref (ppu-spr cpu) 915) #x04050004 (aref (ppu-spr cpu) 916) #x00060107)
    (let ((n (ppu-run cpu (+ +org+ (* 4 (length *prog*))) 100)))
      (host-write-string "ran ")
      (host-write-dec n)
      (host-newline))
    (dotimes (i 6) (show-f (+ 1 i)))
    (dotimes (i 5) (show-r (+ 5 i)))))
