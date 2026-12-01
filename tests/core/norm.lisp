;; the normalized vocabulary (docs/norm.md) on the test ISA of nisa.lisp:
;; what the forms expand to for the ISA in scope, and a program run

(in-package :core)

(defun tidy-gensyms (x)
  "X with its uninterned symbols named #:G1 #:G2 ... in order of appearance
   (gensym counters depend on what else expanded)"
  (let ((seen nil))
    (labels ((walk (y)
               (cond ((and (symbolp y) y (null (symbol-package y)))
                      (or (cdr (assoc y seen))
                          (let ((g (make-symbol (format nil "G~D" (1+ (length seen))))))
                            (push (cons y g) seen)
                            g)))
                     ((consp y) (cons (walk (car y)) (walk (cdr y))))
                     (t y))))
      (walk x))))

(defun show (form)
  (let ((*isa-context* 'nrm))
    (format t "~S~%  => ~S~%" form (tidy-gensyms (macroexpand-1 form)))))

(format t "~&-- topic 1: register files~%")
(format t "files ~S~%" (regs-files 'nrm))
(show '(reg gpr n))
(show '(reg vi n))
(show '(reg acc))
(show '(set-reg gpr rd v))
(show '(set-reg wide rd v))
(show '(set-reg-ext wide rd 32 v :sign))
(show '(set-reg-ext wide rd 32 v :zero))
(show '(set-reg-ext wide rd 16 v :keep))
(show '(set-reg-ext gpr rd 32 v :sign))

(format t "~&-- topic 2: flags as registers~%")
(show '(reg-field flags z))
(show '(reg-field flags crf 1))
(show '(reg-field flags crf i))
(show '(set-reg-field flags c x))
(show '(set-reg-fields flags c x z y))
(show '(set-reg-field flags (crf i) x))

(format t "~&-- topic 3: exceptions~%")
(show '(raise :overflow))
(show '(raise :address-error :address a :access :store))
(format t "kinds ~S~%" (exception-kinds 'nrm))

(format t "~&-- topic 4: control flow~%")
(show '(branch-to x))
(show '(pc-rel off))
(show '(link-address))
(show '(nullify))
(show '(step-begin))
(show '(step-end))

(format t "~&-- topic 5: lanes~%")
(defparameter *v* #x00112233445566778899AABBCCDDEEFF)
(format t "~{~X~^ ~}~%"
        (list (lane-le 8 *v* 0) (lane-be 8 *v* 0) (lane-le 32 *v* 1) (lane-be 16 *v* 1)
              (lane-be 16 #x1122334455667788 0 64) (lane-le 16 #x1122334455667788 0)))
(format t "~X~%~X~%" (set-lane-le 8 *v* 0 #xAB) (set-lane-be 32 *v* 0 0))
(format t "~X~%~X~%" (vlanes-le 16 4 (i) (+ i 1)) (vlanes-be 32 (i) i))

(format t "~&-- topic 6: undefined values~%")
(show '(model-choice 0 "the Cell gives 0"))
(format t "undefined ~D~%" *undefined*)

(format t "~&-- topic 7: arithmetic helpers~%")
(format t "~{~D~^ ~}~%"
        (list (borrow-out 8 3 5) (borrow-out 8 5 3) (borrow-out 8 5 5 1) (sub-overflow 8 #x80 1)
              (sub-overflow 8 #x7F #xFF) (even-parity 8 #x03) (even-parity 8 #x07)
              (sats 8 300) (sats 8 -300) (sats 8 5) (satu 8 300) (satu 8 -3)
              (sats-p 16 40000) (sats-p 16 -5) (satu-p 8 256)
              (avgr 8 #xFF #x01) (avgr 8 #xFF #x01 :signed) (absdiff 8 3 250) (absdiff 8 3 250 :signed)
              (cls 32 #xFFFF0000) (cls 32 1) (cls 8 0)))
(format t "~{~X~^ ~}~%"
        (list (bitrev 8 #x01) (bitrev 16 #x1234) (mulh 32 #xFFFFFFFF #xFFFFFFFF)
              (mulh 32 #xFFFFFFFF #xFFFFFFFF :signed) (mulh 32 #xFFFFFFFF 2 :signed-unsigned)
              (mulh 64 #x8000000000000000 4)))

(format t "~&-- topic 8: memory~%")
(show '(mem 32 a))
(show '(set-mem 16 a v))
(show '(mem 8 a))
(show '(mem-read 32 a :le))
(show '(mem-read 32 a :be))
(show '(ea x))

(format t "~&-- topic 9: models~%")
(show '(model-value :xw))
(show '(feature-case (:slow 1) (:mul 2) (t 3)))
(show '(model-has :slow))
(show '(set-reg-ext xr n 16 v :sign))
(format t "model ~S features ~S; slow defined ~S; cost and CPU models of nrm ~S~%"
        (isa-model 'nrm) (model-features (isa-model 'nrm)) (and (find 'slow (isa-insns (find-isa 'nrm)) :key #'insn-name) t)
        (family-models 'nrm))

(defun nrm-dump (cpu)
  (format t "gpr ~{~8,'0X~^ ~}~%" (coerce (nrm-gpr cpu) 'list))
  (format t "wide ~{~16,'0X~^ ~}~%" (coerce (nrm-wide cpu) 'list))
  (format t "vi ~{~4,'0X~^ ~} acc ~8,'0X~%" (coerce (nrm-vi cpu) 'list) (nrm-acc cpu))
  (format t "flags ~8,'0X badaddr ~8,'0X~%" (nrm-flags cpu) (nrm-badaddr cpu))
  (format t "xr ~{~16,'0X~^ ~}~%" (coerce (nrm-xr cpu) 'list)))

(let ((cpu (make-nrm)))
  ;; step by pc: the fall-through, the instruction, the chain forward (an
  ;; exception is printed and passed over)
  (let ((prog (coerce *nrm-prog* 'vector)) (steps 0))
    (loop while (and (< (nrm-pc cpu) (length prog)) (< steps 500))
          do (with-isa (nrm) (step-begin))
             (nrm-execute cpu (aref prog (nrm-pc cpu)))
             (unless (= (nrm-exc cpu) 0)
               (format t "exception ~D at ~D~%" (nrm-exc cpu) (nrm-pc cpu))
               (setf (nrm-exc cpu) 0))
             (with-isa (nrm) (step-end))
             (incf steps))
    (format t "steps ~D pc ~D undefined ~D~%" steps (nrm-pc cpu) *undefined*))
  (nrm-dump cpu))
