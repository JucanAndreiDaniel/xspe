;; The R5900 as a guest: one program using MIPS III (64-bit arithmetic, a
;; likely branch), the multimedia instructions (lq/sq on 128-bit
;; registers), the FPU and VU0 in macro mode, assembled from the DEFMIPS
;; encodings and run by R5900-RUN. The same file is evaluated (mips_eeprog:
;; ctil --eval, run.lisp calls main) and lowered to C (lower_mips_ee): both
;; must print the same, so the C made from the semantics (128-bit lanes, the
;; integer soft float) computes what the Lisp does.
(in-package :isa.mips)

(defconstant +ee-org+ #x10000)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *ee-words*
    (mips-assemble
     :r5900
     '((lui 10 2)                                            ; r10 = #x20000, the data
       (addiu 8 0 5) (daddiu 9 0 1)
       top (dsll 9 9 7) (daddu 9 9 8) (addiu 8 8 -1)
       (bnel 8 0 top) (daddiu 11 11 1)                       ; the slot runs only when taken: r11 = 4
       (dsll32 25 9 4) (dsra32 26 25 0)
       ;; multimedia: two quadwords, words (1 -2 #x7FFFFFFF 4) and (5 6 1 #x80000000)
       (lq 12 0 10) (lq 13 16 10)
       (paddw 14 12 13) (paddsw 15 12 13) (pmulth 16 12 13) (pextlw 17 12 13)
       (sq 14 32 10) (pcpyud 18 14 16)
       ;; the FPU: 3, 7 as singles; 3 / 7 * sqrt(7) + 3, truncated to a word
       (addiu 4 0 3) (mtc1 4 1) (cvt.s.w 1 1)
       (addiu 4 0 7) (mtc1 4 2) (cvt.s.w 2 2)
       (div.s 3 1 2) (sqrt.s 4 2) (mul.s 5 3 4) (add.s 6 5 1) (cvt.w.s 7 6)
       (mfc1 19 6) (mfc1 20 7) (cfc1 21 31)
       (c.lt.s 1 2) (bc1tl l1) (addiu 22 0 1) (addiu 22 0 99)
       l1
       ;; VU0: (1 2 3 4) and (0.5 0.25 -1 2) from #x20040
       (lqc2 1 #x40 10) (lqc2 2 #x50 10)
       (vmul 15 3 1 2)                                       ; (0.5 0.5 -3 8)
       (vdiv 1 3 2 1)                                        ; Q = vf1.w / vf2.y = 16
       (vaddq 15 4 3)                                        ; vf3 + Q
       (vopmula.xyz 1 2) (vopmsub.xyz 5 2 1)                 ; vf5.xyz = vf1 x vf2
       (sqc2 4 #x60 10) (qmfc2 23 5) (cfc2 24 17) (cfc2 27 16)
       end)
     +ee-org+)))

(defmacro define-ee-prog ()
  `(progn
     (defparameter *ee-prog* (coerce ',*ee-words* 'vector))
     (declaim (type (simple-array (unsigned-byte 32) (,(length *ee-words*))) *ee-prog*))
     (defconstant +ee-end+ ,(+ +ee-org+ (* 4 (length *ee-words*))))))
(define-ee-prog)

(defvar *ee-cpu* (make-mips))
(declaim (type mips *ee-cpu*))

(defun ee-show (cpu r)
  (declare (type mips cpu) (type (unsigned-byte 8) r))
  (host-write-string " r")
  (host-write-dec r)
  (host-write-string "=")
  (host-write-hex (aref (mips-gprhi cpu) r) 16)
  (host-write-string ":")
  (host-write-hex (aref (mips-gpr cpu) r) 16)
  (when (= (logand r 1) 1) (host-newline)))

(defun ee-put (a w0 w1 w2 w3)
  (declare (type (unsigned-byte 32) a w0 w1 w2 w3))
  (mips-store 32 a w0) (mips-store 32 (+ a 4) w1) (mips-store 32 (+ a 8) w2) (mips-store 32 (+ a 12) w3))

(define-entry main "main" ()
  (let ((cpu *ee-cpu*))
    (dotimes (i (length *ee-prog*))
      (mips-store 32 (+ +ee-org+ (* 4 i)) (aref *ee-prog* i)))
    (ee-put #x20000 1 #xFFFFFFFE #x7FFFFFFF 4)
    (ee-put #x20010 5 6 1 #x80000000)
    (ee-put #x20040 #x3F800000 #x40000000 #x40400000 #x40800000)
    (ee-put #x20050 #x3F000000 #x3E800000 #xBF800000 #x40000000)
    (mips-reset cpu +ee-org+)
    (let ((n (r5900-run cpu +ee-end+ 1000)))
      (host-write-string "r5900: ran ")
      (host-write-dec n)
      (host-write-string " exc ")
      (host-write-dec (mips-exc cpu))
      (host-newline))
    (loop for r from 8 to 27 do (ee-show cpu r))
    (host-write-string "fpr 1-7")
    (dotimes (i 7)
      (host-write-string " ")
      (host-write-hex (aref (mips-fpr cpu) (+ i 1)) 8))
    (host-newline)
    (host-write-string "vf3 vf4")
    (dotimes (i 8)
      (host-write-string " ")
      (host-write-hex (aref (mips-vf cpu) (+ 12 i)) 8))
    (host-newline)
    (host-write-string "sq at 20020, sqc2 at 20060 ")
    (dotimes (i 16) (host-write-hex (mem-read 8 (+ #x20020 i)) 2))
    (host-write-string " ")
    (dotimes (i 16) (host-write-hex (mem-read 8 (+ #x20060 i)) 2))
    (host-newline)))

#-ctil (main)
