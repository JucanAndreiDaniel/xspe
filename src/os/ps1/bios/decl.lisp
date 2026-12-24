;;;; decl.lisp - the HLE BIOS's functions declared in the shared hook grammar (src/core/hook.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The BIOS's functions are syscall-like hooks: a program loads the
;;;; function's number into t1 (R9) and jumps to one of three entries, A0h,
;;;; B0h, C0h ([PSXSPX] "BIOS Function Summary"); each function is a
;;;; :via :address declaration keyed by (entry, number):
;;;;
;;;;   (defbios :a "memcpy" body)
;;;;
;;;; TABLE :a :b :c names the entry (*BIOS-ENTRIES*), the names are one or a
;;;; list (functions that share a body; the body reads the number as N). The
;;;; numbers and the prototype are those of the declaration
;;;; (src/os/ps1/svc.lisp) in the ABI mips-o32, the arguments bound by
;;;; HOOK-LAYOUT. A body returns to the caller itself (RET,
;;;; RET-VOID; kernel.lisp) or ends otherwise (a jump, a guest call it
;;;; starts), and its outcome for the machine's loop is :go; one that waits
;;;; declares :outcomes (:blocked) and says (BLOCKED). :ended is the
;;;; program's end (the trap exit jumps to). DEFINE-BIOS-DISPATCH, after the
;;;; last declaration, makes CALL-A, CALL-B and CALL-C from core's table
;;;; (HOOK-SYSCALLS): a number no declaration takes is counted
;;;; (UNKNOWN-CALL). The jump stubs at A0h/B0h/C0h and the program-patchable
;;;; tables they read stay the kernel's (kernel.lisp, files.lisp).

(in-package :sys.ps1.bios)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *bios-entries* '((:a #xA0 #xA) (:b #xB0 #xB) (:c #xC0 #xC))
    "(TABLE ENTRY LETTER): each table's entry address and the number UNKNOWN-CALL says it by")
  (defparameter *bios-outcomes* '(:go :blocked :ended) "the outcomes a BIOS function's body may have, :go its return")
  (defparameter *bios-outcome-codes* '((:go 0) (:blocked 1) (:ended 2)) "the machine loop's codes for them")

  (defun bios-handler (table numbers)
    (intern (format nil "BIOS/~A-~2,'0X" (symbol-name table) (first numbers)) :sys.ps1.bios))

  (defun bios-arg-form (place)
    (ecase (first place)
      (:r (list 'reg (list '+ 'r-a0 (second place))))
      (:stack (list 'rd32 (list '+ (list 'reg 'r-sp) (second place)))))))

(defmacro %defbios (table numbers name &rest proto-and-body)
  "declare the BIOS function NAME, number(s) NUMBERS of TABLE's entry (header), and define its body"
  (multiple-value-bind (plist body) (hook-split proto-and-body)
    (let* ((nums (if (listp numbers) numbers (list numbers)))
           (entry (or (second (assoc table *bios-entries*)) (error "defbios ~A: no table ~S" name table)))
           (where (format nil "~A (~A ~{~2,'0X~^ ~})" name table nums))
           (h (bios-handler table nums))
           (args (getf plist :args))
           (full (hook-declare-syscall where name :mips-o32 entry (cons "R9" nums) h plist
                                       :selector-mask #xFF :outcomes *bios-outcomes*))
           (blocks (member :blocked (getf full :outcomes))))
      `(defun ,h (n)
         (declare (type u32 n) (ignorable n))
         (let ,(loop for a in args for place in (hook-layout :mips-o32 args)
                     collect (list (first a) (bios-arg-form place)))
           (declare (type u32 ,@(mapcar #'first args)) (ignorable ,@(mapcar #'first args)))
           (macrolet (,@(and blocks `((blocked () '(return-from ,h ,(second (assoc :blocked *bios-outcome-codes*)))))))
             ,@body))
         ,(second (assoc :go *bios-outcome-codes*))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun bios-decls (table names)
    "the declarations of the functions NAMES (one, or a list) in TABLE's entry (:sys: SYSCALL's), os/ps1/svc.lisp"
    (let ((base (if (eq table :sys) 0 (ash (third (assoc table *bios-entries*)) 8))))
      (loop for name in (if (listp names) names (list names))
            append (or (remove-if-not (lambda (d) (and (= (logandc2 (first d) #xFF) base) (string= (third d) name)))
                                      os.ps1:*svc-decls*)
                       (error "~S ~S: not declared in os/ps1/svc.lisp" table name)))))

  (defun bios-proto (plist)
    "a declaration's :ret, :args and :variadic, the argument names as this package's symbols"
    (list* :ret (getf plist :ret)
           :args (loop for (name type) in (getf plist :args)
                       collect (list (intern (symbol-name name) :sys.ps1.bios) type))
           (and (getf plist :variadic) (list :variadic (getf plist :variadic))))))

(defmacro defbios (table names &rest body)
  "the body of the BIOS function(s) NAMES of TABLE's entry: the numbers and the prototype are the declaration's"
  (multiple-value-bind (more forms) (hook-split body)
    (let* ((decls (bios-decls table names))
           (label (format nil "~{~A~^/~}" (remove-duplicates (mapcar #'third decls) :test #'string= :from-end t))))
      `(%defbios ,table ,(mapcar (lambda (d) (logand (first d) #xFF)) decls) ,label
         ,@(bios-proto (fourth (first decls))) ,@more ,@forms))))

(defmacro define-bios-refusal (name)
  "(NAME table n): the call, by its declared name where it has one, of those no body answers"
  `(defun ,name (table n)
     (declare (type u32 table n))
     (case (logior (ash table 8) n)
       ,@(loop for d in os.ps1:*svc-decls*
               when (and (>= (first d) #xA00) (not (getf (fourth d) :ret)))
                 collect (let ((v (first d)))
                           `((,v) (say-on 0 "bios: no "
                                          ,(format nil "~X(~2,'0X) ~A" (ash v -8) (logand v #xFF) (third d))))))
       (t (say-on 0 "bios: no " (hex table 1) "(" (hex n 2) ")")))))

(defmacro define-bios-dispatch ()
  "CALL-A, CALL-B, CALL-C: the declared function for a number, UNKNOWN-CALL for the others (header)"
  `(progn
     ,@(loop for (table entry letter) in *bios-entries*
             collect `(defun ,(intern (format nil "CALL-~A" (symbol-name table)) :sys.ps1.bios) (n)
                        (declare (type u32 n))
                        (the u8
                             (case n
                               ,@(loop for (v nil p) in (hook-syscalls :mips-o32 entry)
                                       collect `((,v) (,(getf p :handler) n)))
                               (t (unknown-call ,letter n) 0)))))))
