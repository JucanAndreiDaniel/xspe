;;;; trapc.lisp - C for a system call by a trap instruction, from where each value goes. No system's own.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A kit that runs on a system makes its calls from the same declarations as the kernel that answers them
;;;; (src/os/svcdef.lisp). A system's generator (tools/horizon/hzgen.lisp) reads its table and says, for each call that
;;;; the kit's C asks for, the instruction, the register of each value and what the instruction clobbers; this file
;;;; writes the C function, and finds what the C asks for.

(defpackage :ostrap
  (:use :cl)
  (:import-from :isagen #:need-setting #:file-lines #:split #:prefixp)
  (:export #:asked #:emit-trap))

(in-package :ostrap)

(defun asked (tag setting)
  "the arguments, strings apart by commas, of each line TAG(...) of the files that the setting SETTING names, once each
   and in their order: what the C asks for is what it declares"
  (let ((out nil) (open (concatenate 'string tag "(")))
    (dolist (path (split (need-setting setting) ","))
      (dolist (line (file-lines path))
        (when (prefixp open line)
          (let ((end (position #\) line)))
            (unless end (error "~A: no ) in ~A" path line))
            (let ((args (mapcar (lambda (a) (string-trim " \"" a))
                                (split (subseq line (length open) end) ","))))
              (unless (member args out :test #'equal)
                (setq out (append out (list args)))))))))
    out))

(defun emit-trap (&key name ret params ins outs insn clobbers)
  "a function NAME of PARAMS (C declarations) that answers RET (a C type, \"void\" for none). INS is ((register .
   expression) ...), the registers set before the instruction INSN; OUTS ((register . lvalue) ...), those read after it,
   the lvalue \"return\" for the answer. CLOBBERS are the registers lost beside them"
  (format t "~%static inline __attribute__((always_inline)) ~A ~A(~{~A~^, ~})~%{~%" ret name (or params (list "void")))
  (let ((regs nil))
    (dolist (i ins) (pushnew (car i) regs :test #'string=))
    (dolist (o outs) (pushnew (car o) regs :test #'string=))
    (setq regs (reverse regs))
    (dolist (r regs)
      (let ((in (assoc r ins :test #'string=)))
        (format t "	register uint64_t r_~A __asm__(\"~A\")~@[ = ~A~];~%" r r
                (when in (format nil "(uint64_t)(~A)" (cdr in))))))
    (format t "	__asm__ __volatile__(\"~A\" : " insn)
    ;; every named register is read and written: one that is only an output starts with what was there
    (format t "~{~A~^, ~} : : " (mapcar (lambda (r) (format nil "\"+r\"(r_~A)" r)) regs))
    (format t "~{\"~A\"~^, ~});~%" (append (remove-if (lambda (c) (member c regs :test #'string=)) clobbers)
                                           (list "memory" "cc")))
    (let ((answer nil))
      (dolist (o outs)
        (if (string= (cdr o) "return")
            (setq answer (car o))
            (format t "	~A = (__typeof__(~A))r_~A;~%" (cdr o) (cdr o) (car o))))
      (when answer (format t "	return (~A)r_~A;~%" ret answer))))
  (format t "}~%"))
