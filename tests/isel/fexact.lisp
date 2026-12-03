;; The float exact cases (src/isel/fexact.lisp): the facts read off the SPU's widened single,
;; the identities offered only where their conditions hold, and each identity checked on
;; sampled operands in every mode against the reference primitives, with the conditions
;; shown to be needed (the same rule on operands that break them differs).
(in-package :isel)

(defparameter *wide-x* (macroexpand-1 '(isa.spu::spu-wide x)))
(defparameter *wide-y* (macroexpand-1 '(isa.spu::spu-wide y)))

;; 1. the facts of a widened single: 29 trailing zero fraction bits, exponents 896..1151
(let ((*print-pretty* nil))
  (format t "widened single: ~S~%" (multiple-value-list (double-facts *wide-x*)))
  (format t "a plain double: ~S~%" (multiple-value-list (double-facts 'd)))
  (format t "product of widened singles exact: ~A; of plain doubles: ~A~%"
          (and (fexact-product *wide-x* *wide-y*) t) (and (fexact-product 'd 'e) t))
  (format t "alternatives of a product rounded toward zero:~%  ~S~%"
          (fexact-alternatives `(fmul :f64 :rtz ,*wide-x* ,*wide-y*)))
  (format t "  of plain doubles: ~S~%" (fexact-alternatives '(fmul :f64 :rtz d e)))
  (format t "a sum rounded toward zero has ~D alternative; rounded down ~D (rdn's -0 of x + -x)~%"
          (length (fexact-alternatives `(fadd :f64 :rtz ,*wide-x* ,*wide-y*)))
          (length (fexact-alternatives `(fadd :f64 :rdn ,*wide-x* ,*wide-y*)))))

;; 2. sampled checks: SPU singles, half of them at the edges of the extended range
(defun rbit ()
  ;; a coin from the generator's top bit: its low bits have short periods
  ;; (bit 0 alternates), so (rnd 1) would give every sample of a sequence one sign
  (ash (rnd 31) -30))

(defun sample-single ()
  (let ((e (if (= (rbit) 0) (nth (rnd 3) '(0 1 2 127 128 253 254 255)) (rnd 8)))
        (f (if (= (rbit) 0) (nth (rnd 2) '(0 1 #x7FFFFF #x400000)) (rnd 23))))
    (logior (ash (rbit) 31) (ash e 23) f)))

(defun sample-double ()
  ;; a finite binary64 of any exponent but the top ones (no infinities or NaNs)
  (logior (ash (rbit) 63) (ash (mod (rnd 11) 2040) 52) (rnd 52)))

(defun count-differences (a b pairs vars)
  "how many of PAIRS (values of VARS) give A and B different bits"
  (let ((fa (eval `(function (lambda ,vars ,a)))) (fb (eval `(function (lambda ,vars ,b)))) (n 0))
    (dolist (p pairs n)
      (unless (= (funcall fa (car p) (cdr p)) (funcall fb (car p) (cdr p))) (incf n)))))

(let ((singles (loop repeat 300 collect (cons (sample-single) (sample-single))))
      (doubles (loop repeat 300 collect (cons (sample-double) (sample-double)))))
  ;; the samples' signs, so a generator that gives one sign shows
  (format t "negative samples: ~D and ~D of 300 singles, ~D and ~D of 300 doubles~%"
          (count-if (lambda (p) (logbitp 31 (car p))) singles) (count-if (lambda (p) (logbitp 31 (cdr p))) singles)
          (count-if (lambda (p) (logbitp 63 (car p))) doubles) (count-if (lambda (p) (logbitp 63 (cdr p))) doubles))
  (dolist (rm '(:rtz :rup :rdn :rne))
    (format t "product in ~(~A~) = in rne, widened singles: ~D of 300 differ~%" rm
            (count-differences `(fmul :f64 ,rm ,*wide-x* ,*wide-y*) `(fmul :f64 :rne ,*wide-x* ,*wide-y*)
                               singles '(x y))))
  (format t "  plain doubles, toward zero (the condition broken): ~D of 300 differ~%"
          (count-differences '(fmul :f64 :rtz d e) '(fmul :f64 :rne d e) doubles '(d e)))
  (dolist (rm '(:rtz :rup))
    (format t "sum in ~(~A~) = TwoSum's step, widened singles: ~D of 300 differ~%" rm
            (count-differences `(fadd :f64 ,rm ,*wide-x* ,*wide-y*) (fexact-step-sum *wide-x* *wide-y* rm)
                               singles '(x y))))
  (format t "  the step toward +inf used for toward zero (wrong): ~D of 300 differ~%"
          (count-differences `(fadd :f64 :rtz ,*wide-x* ,*wide-y*) (fexact-step-sum *wide-x* *wide-y* :rup)
                             singles '(x y)))
  (format t "  no step at all (wrong): ~D of 300 differ~%"
          (count-differences `(fadd :f64 :rtz ,*wide-x* ,*wide-y*) `(fadd :f64 :rne ,*wide-x* ,*wide-y*)
                             singles '(x y))))
