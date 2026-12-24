;;;; osnums.lisp - a Unix system's numbers, constants, layouts and call functions as a C header, for a kit on it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ctil --eval, after tools/isagen/core (package, text), tools/ostrap/trapc.lisp and the system's area
;;;; (src/os/<os>), with --set unix_system=NAME (linux-x86-64, freebsd-a64 ...). To standard output:
;;;;   XSPE_NR_write, XSPE_ARGS_write   each declared call's number and argument count, by the system's own name
;;;;   XSPE_EPERM, XSPE_O_CREAT ...     the system's constants
;;;;   XSPE_SIZEOF_stat, XSPE_OFFSETOF_stat_st_size   its declared layouts
;;;;   xspe_write(...)                  the call itself (tools/ostrap's trap), where the convention gives a
;;;;                                    failure in the result and gcc names its registers
;;;; The same declarations answer a guest's calls (src/os/unix/serve.lisp).

(defpackage :osnums
  (:use :cl)
  (:import-from :isagen #:need-setting)
  (:import-from :ostrap #:emit-trap))

(in-package :osnums)

(defun c-name (symbol)
  (substitute #\_ #\- (string-downcase (symbol-name symbol))))

(let* ((wanted (need-setting "unix_system"))
       (entry (or (assoc wanted os.unix::*unix-systems* :test (lambda (a b) (string-equal a (symbol-name b))))
                  (error "osnums: no system ~A" wanted)))
       (system (car entry))
       (numbering (os.unix:unix-system-fact system :numbers))
       (conv (os.unix:unix-system-fact system :conv))
       (regs (mapcar #'string-downcase (os.unix:unix-conv-fact conv :args)))
       (trap (and (eq (os.unix:unix-conv-fact conv :error) :negated)
                  (member (string-downcase (symbol-name conv)) '("linux-x86-64" "linux-a64" "linux-rv64")
                          :test #'string=))))
  (format t "/* made by tools/osgen/osnums.lisp for ~A: do not edit. */~%#include <stdint.h>~%" wanted)
  (when (eq (os.unix:unix-conv-fact conv :from) :libc)
    (format t "#define XSPE_SYSCALL_FROM_LIBC 1 /* the kernel refuses a trap outside libc */~%"))
  (dolist (set os.unix::*unix-constants*)
    (when (string= (symbol-name (first set)) (symbol-name numbering))
      (dolist (c (cddr set))
        (format t "#define XSPE_~A (~D)~%" (first c) (second c)))))
  (dolist (s (os.unix:unix-system-fact system :structs))
    (let ((layout (gethash (symbol-name (second s)) lib::*guest-structs*)))
      (format t "#define XSPE_SIZEOF_~A ~D~%" (first s) (car layout))
      (dolist (f (cdr layout))
        (format t "#define XSPE_OFFSETOF_~A_~A ~D~%" (first s) (c-name (first f)) (third f)))))
  (dolist (d (os.unix:unix-declared system))
    (let* ((number (first d))
           (own (second d))
           (call (assoc (third d) os.unix::*unix-calls* :test #'string=))
           (argc (+ (length (getf (cdr call) :args)) (length (os.unix:unix-pads system own)))))
      (format t "#define XSPE_NR_~A ~D~%#define XSPE_ARGS_~A ~D~%" own number own argc)
      (when (and trap (<= argc (length regs)))
        (let* ((number-reg (string-downcase (os.unix:unix-conv-fact conv :number)))
               (result-reg (string-downcase (os.unix:unix-conv-fact conv :result)))
               (names (loop for i below argc collect (format nil "a~D" i))))
          (emit-trap :name (format nil "xspe_~A" own) :ret "long"
                     :params (mapcar (lambda (a) (format nil "long ~A" a)) names)
                     :ins (cons (cons number-reg (format nil "XSPE_NR_~A" own))
                                (loop for a in names
                                      for r in regs
                                      collect (cons r a)))
                     :outs (list (cons result-reg "return"))
                     :insn (os.unix:unix-conv-fact conv :insn)
                     :clobbers (os.unix:unix-conv-fact conv :clobbers)))))))
