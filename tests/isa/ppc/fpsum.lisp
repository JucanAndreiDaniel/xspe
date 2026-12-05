;; Every PPU float instruction on operand triples of every class (zeros, infinities, quiet
;; and signalling NaNs, denormals, around the smallest and largest doubles and singles, a
;; single's value, powers of two, integers), in each rounding mode and from three FPSCR
;; states (clear, the enables set, every exception bit set). Per instruction: the cases, and
;; the sums modulo 2^64 of FRT, of the FPSCR and of the CR after it, each case weighted by its
;; number, so a result moved from one case to another shows. The same file runs in an hle
;; build (ppu_fpsum_hle): FRT's sums must be these, the FPSCR's those the moves alone leave,
;; and the CR's differ only for Rc = 1 (CR1 is a copy of FPSCR bits).
(in-package :isa.ppc)

(format t "build has hle: ~A~%" (build-has :hle))

(defvar *lcg* 20261204)
(defun lcg (bits)
  (let ((v 0))
    (dotimes (k (ceiling bits 16) (ldb (byte bits 0) v))
      (setq *lcg* (mod (+ (* *lcg* 6364136223846793005) 1442695040888963407) (ash 1 64)))
      (setq v (logior (ash v 16) (ldb (byte 16 40) *lcg*))))))

(defun operand ()
  (let ((s (ash (lcg 1) 63)))
    (logior s
            (case (lcg 4)
              (0 0) (1 #x7FF0000000000000) (2 #x7FF8000000000000) (3 (logior #x7FF0000000000000 (max 1 (lcg 51))))
              (4 (max 1 (lcg 52)))                              ; a denormal
              (5 (logior (ash (lcg 2) 52) (lcg 52)))             ; around the smallest normal
              (6 (logior (ash (- 2046 (lcg 2)) 52) (lcg 52)))    ; around the largest
              (7 (logior (ash (+ 896 (lcg 1)) 52) (lcg 52)))     ; around the smallest single
              (8 (logior (ash (+ 1150 (lcg 1)) 52) (lcg 52)))    ; around the largest single
              (9 (logior (ash 1023 52) (ash (lcg 23) 29)))       ; a single's value
              (10 (ash (+ 1000 (lcg 5)) 52))                     ; a power of two
              (11 (logior (ash (+ 1023 (lcg 6)) 52) (ash (lcg 20) 32))) ; an integer-like value
              (t (logior (ash (+ 960 (lcg 7)) 52) (lcg 52)))))))

(defparameter *insns*
  '((fadd 0 1 2) (fadds 0 1 2) (fsub 0 1 2) (fsubs 0 1 2) (fmul 0 1 3) (fmuls 0 1 3) (fdiv 0 1 2) (fdivs 0 1 2)
    (fsqrt 0 2) (fsqrts 0 2) (fmadd 0 1 3 2) (fmadds 0 1 3 2) (fmsub 0 1 3 2) (fmsubs 0 1 3 2)
    (fnmadd 0 1 3 2) (fnmadds 0 1 3 2) (fnmsub 0 1 3 2) (fnmsubs 0 1 3 2) (fres 0 2) (frsqrte 0 2)
    (fsel 0 1 3 2) (frsp 0 2) (fctiw 0 2) (fctiwz 0 2) (fctid 0 2) (fctidz 0 2) (fcfid 0 2)
    (fcmpu 1 1 2) (fcmpo 2 1 2) (fmr 0 2) (fneg 0 2) (fabs 0 2) (fnabs 0 2)
    (fadd. 0 1 2) (fdivs. 0 1 2) (fmadd. 0 1 3 2) (fctiw. 0 2) (frsp. 0 2) (fres. 0 2)
    (mffs 0) (mtfsf 255 2) (mtfsb1 3) (mtfsb1 30) (mtfsb0 3) (mcrfs 1 0)))

(let ((triples (loop repeat 40 collect (list (operand) (operand) (operand))))
      (m (ash 1 64)))
  (dolist (insn *insns*)
    (let ((n 0) (frt 0) (fpscr 0) (cr 0))
      (dolist (state '(0 #x000000F8 #xFFF80700))
        (dotimes (rn 4)
          (dolist (tr triples)
            (let ((cpu (run-prog (list (list 'mtfsfi 7 rn) insn)
                                 (lambda (cpu) (setf (ppu-fpscr cpu) state
                                                     (fpr 1) (first tr) (fpr 2) (second tr) (fpr 3) (third tr))))))
              (incf n)
              (setq frt (mod (+ frt (* n (fpr 0))) m)
                    fpscr (mod (+ fpscr (* n (ppu-fpscr cpu))) m)
                    cr (mod (+ cr (* n (ppu-cr cpu))) m))))))
      (format t "~(~8A~) ~D cases: frt ~16,'0X fpscr ~16,'0X cr ~16,'0X~%" (car insn) n frt fpscr cr))))
