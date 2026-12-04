;; QFSRV, the R5900's funnel shift, for each of SA's 16 byte counts: (rs || rt) >> 8 * SA, the low 128 bits
;; kept ([EECORE] QFSRV). One program assembled at compile time from the DEFMIPS encodings and run by the
;; R5900's interpreter, as prog.lisp; evaluated (mips_qfsrv) and lowered (lower_mips_qfsrv), which must print
;; the same. Lowered, a value past 128 bits on the way stops the program.
(in-package :isa.mips)

(defconstant +qorg+ #x10000)
(defconstant +qdata+ #x20000)               ; rs at +0, rt at +16, the results from +32, 16 bytes each
(defconstant +qend+ (+ #x10000 (* 4 68)))

(defmacro qfsrv-items ()
  `'((lui 9 2) (lq 1 0 9) (lq 2 16 9)
     ,@(loop for k below 16 append `((addiu 8 0 ,k) (mtsa 8) (qfsrv 10 1 2) (sq 10 ,(+ 32 (* 16 k)) 9)))
     (sll 0 0 0)))

(defparameter *qprog* (coerce (mips-assemble :r5900 (qfsrv-items) +qorg+) 'vector))
(declaim (type (simple-array (unsigned-byte 32) (68)) *qprog*))

(defvar *qcpu* (make-mips))
(declaim (type mips *qcpu*))

(define-entry main "main" ()
  (dotimes (i (length *qprog*)) (mips-store 32 (+ +qorg+ (* 4 i)) (aref *qprog* i)))
  ;; rs = FFEEDDCC BBAA9988 77665544 33221100, rt = 0F1E2D3C 4B5A6978 8796A5B4 C3D2E1F0, the low byte first
  (dotimes (i 16)
    (mips-store 8 (+ +qdata+ i) (* #x11 i))
    (mips-store 8 (+ +qdata+ 16 i) (logior (ash (logand (- 15 i) 15) 4) (logand i 15))))
  (mips-reset *qcpu* +qorg+)
  (let ((n (r5900-run *qcpu* +qend+ 1000)))
    (host-write-string "ran ")
    (host-write-dec n)
    (host-write-string " exc ")
    (host-write-dec (mips-exc *qcpu*))
    (host-newline))
  (dotimes (k 16)
    (host-write-string "sa ")
    (host-write-dec k)
    (host-write-string ": ")
    (dotimes (b 16) (host-write-hex (mem-read 8 (+ +qdata+ 32 (* 16 k) (- 15 b))) 2))
    (host-newline)))

#-ctil (main)
