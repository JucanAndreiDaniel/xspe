;;;; defa.lisp - AArch32 encodings (generated, gen/enc.lisp) and DEFA32, DEFT32, DEFT16: an instruction's semantics on its encoding.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; tools/sailscaf --arm32 writes gen/enc.lisp from the decode clauses of
;;;; sail-arm's instrs32.sail, one line per encoding:
;;;;
;;;;   (defa32enc add-i-a1 "cond:4 0010100 s:1 rn:4 rd:4 imm12:12" :set a32 :sail "decode_...")
;;;;
;;;; The clause's fixed bits, and the fields it slices, by the Sail's names
;;;; (the Arm ARM's) in lower case; :set is the instruction set. A T32
;;;; encoding is two halfwords, the first one the high bits of the word.
;;;;
;;;; The Sail runs a decode function's body only where ConditionPassed()
;;;; (an instruction whose condition fails does nothing, its UNPREDICTABLE
;;;; cases included), and DEFA32, DEFT32 and DEFT16 say it once:
;;;;
;;;; * DEFA32: an encoding with a cond field runs its body where the
;;;;   condition holds; cond 1111 is the unconditional space, which the
;;;;   clauses' guard (cond != 1111) leaves to the more specific encodings
;;;;   there, so a word none of them takes is UNDEFINED.
;;;; * DEFT32, DEFT16: the body runs where the IT block's condition holds
;;;;   (AL outside one). (:own-cond t) leaves the test to the body (B<c>'s T1
;;;;   and T3 encodings, which carry their own).

(in-package :isa.a32)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *a32-encodings* nil "((name encoding set sail) ...), the last defined first")

  (defun a32-encoding (name)
    (or (rest (assoc name *a32-encodings*))
        (error "no AArch32 encoding ~S in src/isa/a32/gen" name)))

  (defun a32-encodings () (reverse *a32-encodings*))

  (defun split-own-cond (body)
    "BODY without its (:own-cond t) option, and whether it had one"
    (let ((own (find :own-cond body :key (lambda (x) (and (consp x) (car x))))))
      (values (remove own body) (and own (second own)))))

  (defun %defarm (isa name options-and-body)
    (destructuring-bind (encoding set sail) (a32-encoding name)
      (declare (ignore sail))
      (unless (eq set isa) (error "~S is a ~S encoding, not ~S" name set isa))
      (multiple-value-bind (body own-cond) (split-own-cond options-and-body)
        (let* ((options (loop while (and (consp (car body)) (keywordp (caar body))) collect (pop body)))
               (has-cond (search "cond:4" encoding))
               (guarded (cond ((eq isa 'a32)
                               (if has-cond
                                   `((if (= cond 15) (raise :illegal) (when (condition-holds cond) ,@body)))
                                   body))
                              (own-cond body)
                              (t `((when (it-condition-passed) ,@body))))))
          `(definsn ,isa ,name ,encoding ,@options ,@guarded))))))

(defmacro defa32enc (name encoding &key set sail)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *a32-encodings* (cons (list ',name ,encoding ',set ,sail)
                                 (remove ',name *a32-encodings* :key #'first)))
     ',name))

(defmacro defa32 (name &rest options-and-body) (%defarm 'a32 name options-and-body))
(defmacro deft32 (name &rest options-and-body) (%defarm 't32 name options-and-body))
(defmacro deft16 (name &rest options-and-body) (%defarm 't16 name options-and-body))
