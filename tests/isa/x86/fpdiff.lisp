;;;; fpdiff.lisp - x86's float semantics against this machine's CPU.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The cases fpdiff.c had the host CPU compute (fpcases.lisp, loaded before
;;;; this file) run through the generated forms (core's IEEE primitives under
;;;; fp.lisp's MXCSR rules): the operands in registers 0, 1, 2 (vector or
;;;; general-purpose as the form's operands are), the immediate, MXCSR as the
;;;; case says; the result (COMISD's: ZF, PF, CF) and the MXCSR after are
;;;; compared. Prints the cases per form and the differences (at most 20).

(in-package :isa.x86)

(defun fp-run (name csr a b c imm)
  "run the form NAME on a fresh state: its result and MXCSR after"
  (let* ((f (find-x86-form (intern name :isa.x86))) (cpu (make-x86))
         (ops (remove-if-not #'x86-explicit-p (x86f-operands f)))
         (regs (remove-if (lambda (o) (eq (third o) 'imm)) ops))
         (dest (first ops))
         ;; the sources from register 1, or 0 when the destination is no source of three registers
         (next (if (and (eq (fifth dest) :w) (= (length regs) 3)) 0 1))
         (args nil))
    (dolist (o ops)
      (cond ((eq (third o) 'imm) (push imm args))
            ((eq o dest) (push 0 args))
            (t (push next args) (setq next (+ next 1)))))
    (setq args (reverse args))
    (loop for v in (list a b c) for k from 0
          do (setf (aref (x86-gprs cpu) k) (ldb (byte 64 0) v) (aref (x86-xmm cpu) k) v))
    (setf (x86-mxcsr cpu) csr)
    (apply (x86f-fn f) cpu args)
    (values (cond ((search "COMIS" name)
                   (logior (ash (x86-zf cpu) 2) (ash (x86-pf cpu) 1) (x86-cf cpu)
                           (ash (logior (x86-of cpu) (x86-af cpu) (x86-sf cpu)) 3)))
                  ((eq (third dest) 'gpr) (aref (x86-gprs cpu) 0))
                  (t (aref (x86-xmm cpu) 0)))
            (x86-mxcsr cpu))))

(let ((bad 0) (shown 0) (seen nil))
  (dolist (c (reverse *fp-cases*))
    (destructuring-bind (name csr a b c3 imm r after) c
      (multiple-value-bind (got mx) (fp-run name csr a b c3 imm)
        (let ((e (assoc name seen :test #'string=)))
          (if e (incf (cdr e)) (push (cons name 1) seen)))
        (unless (and (= got r) (= mx after))
          (incf bad)
          (when (< shown 20)
            (incf shown)
            (format t "~A mxcsr ~X a ~32,'0X b ~32,'0X c ~32,'0X imm ~D: ~32,'0X ~X, the CPU ~32,'0X ~X~%"
                    name csr a b c3 imm got mx r after))))))
  (dolist (e (reverse seen))
    (format t "~A ~D~%" (car e) (cdr e)))
  (format t "~D cases, ~D differ~%" (length *fp-cases*) bad))
