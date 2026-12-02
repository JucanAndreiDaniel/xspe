;; PPU VMX shifts lowered to C (lower_ppu_vshift): the whole-register shifts
;; with every input byte non-zero, so no intermediate wider than a register
;; can hide in the C; the program is assembled at compile time and run by
;; ppu-run, and the lowered program must print what ppu_vshift (ctil --eval,
;; with tests/run.lisp calling main) prints.
(in-package :isa.ppc)

(defun lv2-syscall (cpu) (declare (type ppu cpu)) nil)
(defun hle-trap (cpu index) (declare (type ppu cpu) (type (unsigned-byte 32) index)) nil)

(defconstant +org+ #x10000)
(defparameter *prog*
  (coerce (ppu-assemble
           '((vsldoi 10 1 2 0) (vsldoi 11 1 2 5) (vsldoi 12 1 2 15) (vsldoi 13 2 1 8)
             (vspltisb 3 3) (vsl 14 2 3) (vsr 15 2 3)
             (vspltisb 4 8) (vslo 16 1 4) (vsro 17 2 4))
           +org+)
          'vector))
(declaim (type (simple-array (unsigned-byte 32) (10)) *prog*))
(defvar *cpu* (make-ppu))
(declaim (type ppu *cpu*))

(defun show (r)
  (declare (type (unsigned-byte 8) r))
  (let ((v (aref (ppu-vr *cpu*) r)))
    (host-write-string "v")
    (host-write-dec r)
    (host-write-string " ")
    (host-write-hex (ash v -64) 16)
    (host-write-hex (logand v #xFFFFFFFFFFFFFFFF) 16)
    (host-newline)))

(define-entry main "main" ()
  (let ((cpu *cpu*))
    (dotimes (i (length *prog*))
      (with-isa (ppu) (set-mem 32 (+ +org+ (* 4 i)) (aref *prog* i))))
    (setf (aref (ppu-vr cpu) 1) #x8182838485868788898A8B8C8D8E8F90
          (aref (ppu-vr cpu) 2) #xF1F2F3F4F5F6F7F8F9FAFBFCFDFEFF0F
          (ppu-pc cpu) +org+)
    (let ((n (ppu-run cpu (+ +org+ (* 4 (length *prog*))) 100)))
      (host-write-string "ran ")
      (host-write-dec n)
      (host-newline))
    (dotimes (i 8) (show (+ 10 i)))))
