;;;; exc.lisp - exceptions and traps: raised by meaning, mapped once per ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/norm.md, topic 3. A body raises an exception by what it means,
;;;;
;;;;   (raise :overflow)
;;;;   (raise :address-error :address a :access :store)
;;;;   (raise :cop-unusable :unit 1)
;;;;
;;;; and the ISA says once what that is in its state:
;;;;
;;;;   (defexceptions mips
;;;;     :place (mips-exc cpu)                          ; the pending code
;;;;     :record ((:address (aref (mips-cop0 cpu) 8) 32)) ; written with the code
;;;;     :kinds ((:overflow +exc-overflow+)
;;;;             (:address-error (:fetch +exc-adel+) (:load +exc-adel+) (:store +exc-ades+))))
;;;;
;;;; (raise kind ...) expands to the :record writes of the arguments given
;;;; (each wrapped to its width; a record (key place width pos) writes the
;;;; bits pos .. pos + width - 1 of place, MIPS's Cause.CE), the kind's code
;;;; into :place, then :exit
;;;; when the ISA has one (x86's form family leaves its body). Delivering it
;;;; (vectors, saved pc, cause registers) is the ISA's step-level code.
;;;;
;;;; Precise state: an instruction that raises writes nothing else but what
;;;; :record lists; a body is written (if TEST (raise ...) BODY), all of its
;;;; effects in BODY. isel reads that shape as a trap condition for every ISA
;;;; (SPLIT-TRAPS, src/isel/symexec.lisp).

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defparameter *exception-kinds*
    '(:illegal :privileged :cop-unusable :alignment :address-error :bus-error :page-fault
      :protection :overflow :divide-error :bound :syscall :breakpoint :trap :float :debug
      :machine-check :interrupt)
    "the standard kinds, named by meaning (docs/norm.md); an ISA may declare more")

  (defstruct (exc-table (:conc-name exct-))
    place          ; the place the pending code goes to
    record         ; ((key place width [pos]) ...): what an argument records
    exit           ; a form run after the code is written, or nil
    kinds)         ; ((kind code) | (kind (access code) ...) ...)

  (defvar *exceptions* (make-hash-table :test 'eq) "state type -> its exception table")

  (defun find-exceptions (key &optional (errorp t))
    (or (gethash (isa-key key) *exceptions*)
        (and errorp (error "no exceptions are declared for ~S (DEFEXCEPTIONS)" key))))

  (defun exception-code (table kind access)
    "the code KIND (with ACCESS for a per-access kind) has in TABLE"
    (let ((entry (assoc kind (exct-kinds table))))
      (unless entry (error "~S is not an exception of this ISA (DEFEXCEPTIONS): ~S"
                           kind (mapcar #'car (exct-kinds table))))
      (if (and (consp (second entry)) (keywordp (first (second entry))))
          (let ((a (assoc access (cdr entry))))
            (unless a (error "exception ~S needs :access, one of ~S" kind (mapcar #'car (cdr entry))))
            (second a))
          (second entry))))

  (defun exception-kinds (key)
    "the kinds KEY's ISA raises"
    (mapcar #'car (exct-kinds (find-exceptions key)))))

(defmacro defexceptions (state &key place record exit kinds)
  "declare how the ISA of state type STATE raises each kind (see the header)"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ',state *exceptions*)
           (make-exc-table :place ',place :record ',record :exit ',exit :kinds ',kinds))
     ',state))

(defmacro raise (kind &rest args &key address access unit &environment env)
  (declare (ignore address unit))
  (let* ((table (find-exceptions (isa-in-scope env `(raise ,kind))))
         (code (exception-code table kind access)))
    `(progn
       ,@(loop for (key place width pos) in (exct-record table)
               for v = (getf args key :none)
               unless (eq v :none)
                 collect `(setf ,place ,(cond (pos `(dpb ,v (byte ,width ,pos) ,place))
                                              (width `(wrap ,width ,v))
                                              (t v))))
       (setf ,(exct-place table) ,code)
       ,@(when (exct-exit table) (list (exct-exit table)))
       nil)))
