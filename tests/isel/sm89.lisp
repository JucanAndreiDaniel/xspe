;;;; sm89.lisp - SM89 -> SM89 identity pair covering, proof-gated, and SM89-LANE-STEP verification.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

;; the coverings a proof does not refute (SM89-PAIR-TILINGS), each then run on samples
(let* ((h (sm89-insn-host))
       (ts (sm89-pair-tilings h)))
  (print-pair-tilings 'isa.nvsass::sm89 ts
                      :header (format nil "sm89 tiles: ~D (DocumentSASS nvsass-sm89 cost model)"
                                      (length (sm89-insn-tiles)))
                      :verify-fn (lambda (name plan dest traps samples)
                                   (verify-insn-pair 'isa.nvsass::sm89 h name plan dest traps samples))
                      :traps-p nil
                      :samples 50
                      :not-covered-p nil
                      :summary-fn (lambda (rows)
                                    (format t "sm89: ~D instructions covered of ~D single-result candidates~%"
                                            (count-if #'second rows) (length rows))))
  (dolist (x ts)
    (when (second x)
      (let ((ok (verify-insn-pair 'isa.nvsass::sm89 h (first x) (third x) (fourth x) (sixth x) 50)))
        (unless (= ok 50)
          (error "isel_sm89 FAILED: ~S verified ~D/50" (first x) ok)))))
  ;; F2I64 of a double to 32 bits, the form F2I (opcode 0x105) does not have: about one of 16 samples above,
  ;; so each rounding mode and sign alone here, on random operands and, for the immediate (a double's high
  ;; word), on one that saturates (2^32, -2^33), a tiny one that rounds to 0 or 1 (2^-30, -2^-30) and a NaN
  (dolist (name '(isa.nvsass::f2i64-ir isa.nvsass::f2i64-cr))
    (let* ((x (find name ts :key #'first))
           (insn (find-insn 'isa.nvsass::sm89 name))
           (ok 0) (total 0))
      (unless (third x) (error "isel_sm89 FAILED: ~S has no plan" name))
      (dolist (imm (if (eq name 'isa.nvsass::f2i64-ir)
                       '(nil #x41F00000 #xC2000000 #x3E100000 #xBE100000 #x7FF80000)
                       '(nil)))
        (dotimes (rnd 4)
          (dotimes (signed 2)
            (let ((n (if imm 1 10)))
              (incf total n)
              (incf ok (verify-plans insn (list (cons (dest-target (fourth x)) (third x))) n
                                     :host h :traps (sixth x) :guards (insn-pair-guards insn)
                                     :assume (append `((isa.nvsass::srcfmt . 3) (isa.nvsass::dstfmt-hi . 2)
                                                       (isa.nvsass::dstfmt-lo . ,signed) (isa.nvsass::rnd . ,rnd))
                                                     (and imm `((isa.nvsass::imm . ,imm)))
                                                     (guest-assumptions insn))))))))
      (format t "~(~A~) of a double to 32 bits: ~D/~D verified~%" name ok total)
      (unless (= ok total)
        (error "isel_sm89 FAILED: ~S of a double to 32 bits verified ~D/~D" name ok total)))))
(multiple-value-bind (passed total) (verify-sm89-scalar-tiles 20)
  (format t "sm89 scalar tiles encoded+executed: ~D/~D passed~%" passed total)
  (unless (= passed total)
    (error "isel_sm89 FAILED: ~D/~D scalar tiles passed" passed total)))
