;;;; rv64rv64.lisp - RV64 -> RV64: one description in both roles, covered and verified.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The identity pair: RV64 (src/isa/rv64) as the guest and as the host.
;;;; Nobody would recompile RV64 to itself for speed; the pair shows that
;;;; one description serves both roles (docs/isa.md): the guest side
;;;; reads each instruction's semantics as an expression to cover, the host
;;;; side (rv64.lisp) reads the same semantics as tiles, the generic matcher
;;;; covers the one with the other, and VERIFY-RV64 runs the guest
;;;; instruction (its interpreter function) and the plan (the tiles' bodies)
;;;; on random registers, fields and memory and compares what they write.
;;;; A plan that differs would mean the description reads differently in
;;;; its two roles.
;;;;
;;;; The guest side, like the PowerPC's (ppcx86.lisp): an instruction that
;;;; writes exactly one GPR, or guest memory and nothing else, with rd, rs1,
;;;; rs2 nonzero and distinct, gives the expression to cover; RV64-GUARDS
;;;; finds the field tests the plan needs by changing each assumption in
;;;; turn ((/= rd 0): a write to x0 is dropped).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(rv64-rv64-tilings verify-rv64 print-rv64-rv64))

  (defun rv64-guest-result (insn)
    "-> the register field written and the normal form of its new value, or
     nil and the store; nil when INSN writes anything else"
    (let* ((w (rv64-writes insn)) (key (car (first w))) (e (cdr (first w))))
      (when (and (= (length w) 1) (not (eq e :unknown)) (consp key))
        (cond ((eq (car key) :reg) (values (second key) (rv64-normal e insn)))
              ((and (eq (car key) :effect) (eq (second key) 'mem-write) (consp e))
               (values nil (rv64-normal e insn)))))))

  (defun rv64-guards (insn)
    "GUEST-GUARDS of INSN's RV64-WRITES"
    (guest-guards insn #'rv64-writes))

  (defun rv64-rv64-tilings ()
    "for each RV64 instruction with one GPR result, or a store and nothing
     else: (name cost plan dest guards), cost and plan nil when no covering
     exists"
    (let ((*tile-source* #'rv64-tiles) (*leaf-p* #'rv64-leaf-p) (out nil))
      (dolist (insn (isa-insn-list 'isa.rv64::rv64) (nreverse out))
        (multiple-value-bind (dest e) (rv64-guest-result insn)
          (when e
            (multiple-value-bind (cost plan)
                (cover e (if dest :i64 :effect)
                       (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))
                       (make-hash-table :test 'equal))
              (push (list (insn-name insn) cost plan dest (and plan (rv64-guards insn))) out)))))))

  ;; ---- verification ------------------------------------------------------------------

  (defun rv64-subst (x regs fields)
    "X with (:reg f) as the value of register (field f) in REGS and each field as its value"
    (sublis (append (loop for f in fields collect (cons (list :reg (car f)) (cdr (assoc (cdr f) regs))))
                    fields)
            x :test #'equal))

  (defun rv64-eval-plan (plan regs fields)
    (if (eq (car plan) :leaf)
        (eval (rv64-subst (second plan) regs fields))
        (let ((tile (find (second plan) (rv64-tiles) :key (lambda (x) (getf x :op)))))
          (apply (eval `(function (lambda ,(getf tile :params) ,(getf tile :body))))
                 (mapcar (lambda (p) (rv64-eval-plan p regs fields)) (cddddr plan))))))

  (defun rv64-accesses (x)
    "the (mem-read n a) and (mem-write n a v) forms of X"
    (cond ((atom x) nil)
          ((member (car x) '(mem-read mem-write)) (list x))
          (t (mapcan #'rv64-accesses (cdr x)))))

  (defun verify-rv64 (name plan dest samples)
    "how many of SAMPLES random runs of RV64 instruction NAME give, by its
     interpreter function and by PLAN, the same value of register field DEST
     or (DEST nil) the same bytes in memory; loads read random bytes"
    (let* ((insn (find-insn 'isa.rv64::rv64 name)) (ok 0)
           (accesses (rv64-accesses (nth-value 1 (rv64-guest-result insn)))))
      (dotimes (s samples ok)
        (let* ((fields (mapcar (lambda (f)
                                 (let ((a (assoc (first f) (guest-assumptions insn))))
                                   (cons (first f) (if a (cdr a) (rnd (third f))))))
                               (insn-fields insn)))
               ;; x2 (rs1) an address in the first 4 GiB; x3 (rs2) equal to it every other time
               (regs (list (cons 1 (rnd 64)) (cons 2 (+ #x100000 (* 8 (rnd 16)))) (cons 3 (rnd 64))))
               (regs (if (oddp s) (list (first regs) (second regs) (cons 3 (cdr (second regs)))) regs))
               (spans (mapcar (lambda (m) (cons (ldb (byte 32 0) (eval (rv64-subst (third m) regs fields)))
                                                (floor (second m) 8)))
                              accesses))
               (cpu (isa.rv64:make-rv64)))
          (flet ((fill-spans (random)
                   (dolist (sp spans)
                     (dotimes (i (cdr sp)) (mem-write 8 (+ (car sp) i) (if random (rnd 8) 0)))))
                 (span-bytes ()
                   (mapcar (lambda (sp) (loop for i below (cdr sp) collect (mem-read 8 (+ (car sp) i))))
                           spans)))
            (fill-spans t)
            (dolist (r regs) (setf (aref (isa.rv64:rv64-x cpu) (car r)) (cdr r)))
            (funcall (insn-fn insn) cpu
                     (apply #'isa-encode 'isa.rv64::rv64 name
                            (loop for f in fields append (list (intern (symbol-name (car f)) :keyword) (cdr f)))))
            (if dest
                (when (= (aref (isa.rv64:rv64-x cpu) (cdr (assoc dest fields))) (rv64-eval-plan plan regs fields))
                  (incf ok))
                (let ((want (span-bytes)))
                  (fill-spans nil)
                  (rv64-eval-plan plan regs fields)
                  (when (equal (span-bytes) want) (incf ok)))))))))

  (defun print-rv64-rv64 (&optional (samples 0))
    (let ((ts (rv64-rv64-tilings)) (*print-pretty* nil))
      (format t "rv64 tiles: ~D (no rv64 cost model: each costs 1)~%" (length (rv64-tiles)))
      (dolist (x ts)
        (when (second x)
          (format t "~(~A~) [~D]~{ ~(~A~)~}~@[ when~{ ~(~A~)~}~]~@[ verified ~A~]~%" (first x) (second x)
                  (plan-ssa (third x)) (fifth x)
                  (and (> samples 0)
                       (format nil "~D/~D" (verify-rv64 (first x) (third x) (fourth x) samples) samples)))))
      (format t "rv64: ~D instructions with one GPR result or a store, ~D covered~%"
              (length ts) (count-if #'second ts))
      (format t "not covered:~{ ~(~A~)~}~%" (mapcar #'first (remove-if #'second ts)))
      (format t "no result to cover (control flow...):~{ ~(~A~)~}~%"
              (loop for i in (isa-insn-list 'isa.rv64::rv64)
                    unless (find (insn-name i) ts :key #'first) collect (insn-name i))))))
