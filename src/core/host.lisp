;;;; host.lisp - entry points and host interfaces.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The description never touches the platform directly. A DEFHOST declares a
;;;; function the platform provides; ctil resolves each call to the C of the
;;;; selected resolute (tools/ctil/resolute/<name>/). The body of a DEFHOST is
;;;; its reference implementation in Common Lisp: what ECL runs, and the
;;;; behaviour every resolute must reproduce.

(in-package :core)

(defvar *ctil-entries* nil
  "Functions ctil exports to C, with the C name of each: ((lisp-name . c-name) ...).")

(defvar *ctil-hosts* nil
  "Host interfaces: ((name ((param type) ...) result-type) ...).")

;; (define-entry name c-name lambda-list body...): a function the platform
;; calls; ctil emits it as an extern C function named <prefix>_c-name
;; (ctil --prefix, default kit: "main" is kit_main).
(defmacro define-entry (name c-name lambda-list &body body)
  `(progn
     (setq *ctil-entries* (cons (cons ',name ,c-name)
                                (remove ',name *ctil-entries* :key #'car)))
     (defun ,name ,lambda-list ,@body)))

(defvar *ctil-state* nil
  "The machine's state, for save states: package names (strings) and symbols.")
(defvar *ctil-state-except* nil
  "Globals of the state's packages that are not the machine's state (counters for diagnostics).")

;; (define-state :packages (pkg ...) :variables (sym ...) :except (sym ...)):
;; the globals that are the machine's state, every global of the packages and
;; the variables named, less those in :except. ctil lists them for the
;; resolute (<prefix>_state[], name, address and size each), which saves and
;; loads them with guest memory.
(defmacro define-state (&key packages variables except)
  `(setq *ctil-state* (append ',(mapcar #'string packages) ',variables)
         *ctil-state-except* ',except))

;; (defhost name ((param type) ...) result-type body...)
;; result-type NIL: the host function returns nothing.
(defmacro defhost (name params result &body reference)
  `(progn
     (setq *ctil-hosts* (cons (list ',name ',params ',result)
                              (remove ',name *ctil-hosts* :key #'car)))
     (defun ,name ,(mapcar #'car params)
       (declare (ignorable ,@(mapcar #'car params)))
       ,@(or reference
             `((error "host function ~S has no reference implementation" ',name))))))

;; (define-state-mirror copy same type): two functions over TYPE, a DEFSTRUCT
;; of integer slots and arrays of integers (a guest's state): (copy dst src)
;; sets every slot of DST to SRC's, and (same a b) -> t when every slot
;; agrees, else nil after saying the first that does not (its name, the
;; element, both values). What a lockstep check of a recompiler compares
;; with the interpreter: every slot, not a list kept by hand.
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun struct-slot-specs (type)
    "((name type) ...) of TYPE's slots, in order"
    #+ctil (mapcar (lambda (s) (list (first s) (third s))) (get type '%struct-slots))
    #-ctil (mapcar (lambda (s) (list (clos:slot-definition-name s) (clos:slot-definition-type s)))
                   (clos:class-slots (find-class type))))

  (defun int-type-bits (ty)
    "the bits of an integer type spec, or nil"
    (cond ((and (consp ty) (member (car ty) '(unsigned-byte signed-byte))) (second ty))
          ((and (symbolp ty) (string= (symbol-name ty) "BIT")) 1)
          (t nil))))

(defmacro define-state-mirror (copy same type)
  (let ((specs (struct-slot-specs type))
        (conc (concatenate 'string (symbol-name type) "-"))
        (copies nil) (checks nil))
    (unless specs (error "define-state-mirror: ~S has no slots known" type))
    (flet ((acc (name) (intern (concatenate 'string conc (symbol-name name)) (symbol-package type)))
           (say-hex (v bits)
             (if (> bits 64)
                 `(progn (host-write-hex (ldb (byte 64 64) ,v) 16) (host-write-hex (ldb (byte 64 0) ,v) 16))
                 `(host-write-hex ,v ,(ceiling bits 4)))))
      (dolist (s specs)
        (destructuring-bind (name ty) s
          (let ((a (acc name)))
            (cond ((int-type-bits ty)
                   (let ((bits (int-type-bits ty)))
                     (push `(setf (,a dst) (,a src)) copies)
                     (push `(unless (= (,a x) (,a y))
                              (host-write-string ,(format nil "state mirror: slot ~(~A~) " name))
                              ,(say-hex `(,a x) bits) (host-write-string " / ") ,(say-hex `(,a y) bits)
                              (host-newline)
                              (return-from ,same nil))
                           checks)))
                  ((and (consp ty) (eq (car ty) 'simple-array) (int-type-bits (second ty))
                        (consp (third ty)) (= (length (third ty)) 1))
                   (let ((bits (int-type-bits (second ty))) (n (first (third ty))))
                     (push `(let ((d (,a dst)) (s (,a src))) (dotimes (i ,n) (setf (aref d i) (aref s i)))) copies)
                     (push `(let ((p (,a x)) (q (,a y)))
                              (dotimes (i ,n)
                                (unless (= (aref p i) (aref q i))
                                  (host-write-string ,(format nil "state mirror: slot ~(~A~) element " name))
                                  (host-write-udec i) (host-write-string " ")
                                  ,(say-hex '(aref p i) bits) (host-write-string " / ") ,(say-hex '(aref q i) bits)
                                  (host-newline)
                                  (return-from ,same nil))))
                           checks)))
                  (t (error "define-state-mirror: ~S's slot ~S has the type ~S: integers and arrays of them only"
                            type name ty)))))))
    `(progn
       (defun ,copy (dst src)
         (declare (type ,type dst src))
         ,@(nreverse copies)
         nil)
       (defun ,same (x y)
         (declare (type ,type x y))
         ,@(nreverse checks)
         t))))
