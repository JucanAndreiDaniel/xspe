;; results Book I leaves undefined (docs/norm.md, topic 6): under cell
;; (ppu_undef) the values a PS3 gives where one was seen, under ppc64le
;; (ppu_undef_le) (undefined w), whose reference value is 0 and which sets
;; core's *undefined*

(in-package :isa.ppc)

(defun run-undef (what program regs &optional init)
  (setq core::*undefined* 0)
  (let ((cpu (run-prog program init)))
    (format t "~A:" what)
    (dolist (r regs) (format t " r~D=~X" r (gpr r)))
    (format t " undefined ~D~%" core::*undefined*)))

(format t "model ~(~A~)~%" (isa-model 'ppu))
(run-undef "mulhw -1 * 1 (high word)" '((li 3 -1) (li 4 1) (mulhw 5 3 4)) '(5))
(run-undef "mulhwu 0xFFFFFFFF * 2" '((li 3 -1) (li 4 2) (mulhwu 5 3 4)) '(5))
(run-undef "divw -1 / 1 (high word)" '((li 3 -1) (li 4 1) (divw 5 3 4)) '(5))
(run-undef "divwu 7 / 0, divd 7 / 0" '((li 3 7) (li 4 0) (divwu 5 3 4) (divd 6 3 4)) '(5 6))
(run-undef "divd INT64_MIN / -1" '((li 3 1) (rldicr 3 3 63 0) (li 4 -1) (divd 5 3 4)) '(5))
(run-undef "divw INT32_MIN / -1 (seen nowhere)" '((lis 3 #x8000) (li 4 -1) (divw 5 3 4)) '(5))
(run-undef "mfocrf one field, two fields" '((lis 3 #x1234) (ori 3 3 #x5678) (mtcrf #xFF 3)
                                            (mfocrf 4 #x40) (mfocrf 5 #x41)) '(4 5))
(run-undef "mfcr (defined)" '((lis 3 #x1234) (mtcrf #xFF 3) (mfcr 5)) '(5))
(run-undef "fctiw -3.0 (high word)" '((fctiw 2 1) (stfd 2 -8 1) (ld 5 -8 1)) '(5)
           (lambda (cpu) (setf (gpr 1) #x30000 (fpr 1) #xC008000000000000)))
(run-undef "mffs (high word)" '((mffs 2) (stfd 2 -8 1) (ld 5 -8 1)) '(5) (lambda (cpu) (setf (gpr 1) #x30000)))
