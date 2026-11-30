;; MIPS as a guest, in every model: one program assembled at compile time
;; from the DEFMIPS encodings, run by each model's interpreter (M-run). The
;; same file is evaluated (mips_prog: ctil --eval, with run.lisp calling main)
;; and lowered to C (lower_mips): both must print the same. The models
;; differ where the architectures do: the R3000A's load delay slot (r12 reads
;; r11 before the load lands), and 32-bit values sign-extended in the
;; R5900's 64-bit registers (r14).
(in-package :isa.mips)

(defconstant +org+ #x10000)
(defconstant +end+ (+ #x10000 (* 4 22)))
(defparameter *prog*
  (coerce (mips-assemble
           (first (mips-models))
           '((addiu 8 0 10) (addiu 9 0 0)
             top (addu 9 9 8) (addiu 8 8 -1) (bne 8 0 top) (sll 0 0 0)    ; r9 = 55, a nop in the slot
             (lui 10 2) (sw 9 8 10) (lw 11 8 10) (addu 12 11 0)          ; r12: r11 before or after the load
             (addu 13 11 0)                                              ; r13 = 55
             (addiu 14 0 -1) (sltu 15 14 9) (slt 16 14 9)                ; -1 unsigned, signed against 55
             (jal sub) (sll 0 0 0) (j end) (addiu 17 0 1)                ; the jump's slot runs: r17 = 1
             sub (addiu 18 0 7) (jr 31) (addiu 19 0 8)                    ; r18, and r19 in jr's slot
             end (nor 20 0 0))
           +org+)
          'vector))
(declaim (type (simple-array (unsigned-byte 32) (22)) *prog*))

(defun show (cpu r)
  (declare (type mips cpu) (type (unsigned-byte 8) r))
  (host-write-string " r")
  (host-write-dec r)
  (host-write-string "=")
  (host-write-hex (aref (mips-gpr cpu) r) 16)
  (when (= (logand r 3) 3) (host-newline)))

(defmacro define-cpus ()
  `(progn
     ,@(loop for m in (mips-models)
             for v = (intern (format nil "*CPU-~A*" m) :isa.mips)
             collect `(defvar ,v (make-mips))
             collect `(declaim (type mips ,v)))))
(define-cpus)

(defmacro run-models ()
  `(progn
     ,@(loop for m in (mips-models)
             collect `(let ((cpu ,(intern (format nil "*CPU-~A*" m) :isa.mips)))
                        (dotimes (i (length *prog*))
                          (mips-store 32 (+ +org+ (* 4 i)) (aref *prog* i)))
                        (mips-reset cpu +org+)
                        (let ((n (,(intern (format nil "~A-RUN" m) :isa.mips) cpu +end+ 1000)))
                          (host-write-string ,(format nil "~(~A~): ran " m))
                          (host-write-dec n)
                          (host-write-string " exc ")
                          (host-write-dec (mips-exc cpu))
                          (host-newline))
                        (dotimes (r 21) (show cpu r))
                        (host-newline)))))

(define-entry main "main" ()
  (run-models)
  ;; little-endian: the low byte of r9 first
  (host-write-string "bytes at 20008 ")
  (dotimes (i 4)
    (host-write-hex (mem-read 8 (+ #x20008 i)) 2))
  (host-newline))

#-ctil (main)
