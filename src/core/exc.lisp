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
;;;; An interrupt comes between two instructions. When the CPU would take one,
;;;; the ISA says once too, a condition over CPU for each line,
;;;;
;;;;     :interrupts ((:nmi (= (sh-nmi cpu) 1)) (:irq (> (sh-irq cpu) (reg-field sr imask))))
;;;;
;;;; and (interrupt-p) is true when one of them holds, (interrupt-p :nmi ...)
;;;; one of those named: the step asks it before it runs an instruction, and a
;;;; recompiler before it runs a block (src/rec/guest.lisp).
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
    kinds          ; ((kind code) | (kind (access code) ...) ...)
    interrupts)    ; ((line condition) ...): when the CPU would take one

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

(defmacro defexceptions (state &key place record exit kinds interrupts)
  "declare how the ISA of state type STATE raises each kind, and when it takes an interrupt (see the header)"
  (loop for (l . more) on interrupts
        do (unless (and (consp l) (keywordp (first l)) (= (length l) 2)) (error "defexceptions ~S: ~S is no (LINE CONDITION)" state l))
           (when (assoc (first l) more) (error "defexceptions ~S: the interrupt line ~S comes twice" state (first l))))
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ',state *exceptions*)
           (make-exc-table :place ',place :record ',record :exit ',exit :kinds ',kinds
                           :interrupts ',interrupts))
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

(defmacro interrupt-p (&rest lines &environment env)
  "would CPU take an interrupt of LINES (of any, with none named) before its next instruction? (DEFEXCEPTIONS :interrupts)"
  (let* ((isa (isa-in-scope env '(interrupt-p))) (all (exct-interrupts (find-exceptions isa))))
    (unless all (error "interrupt-p: ~S declares no :interrupts (DEFEXCEPTIONS)" isa))
    `(or ,@(mapcar (lambda (n) (second (or (assoc n all) (error "interrupt-p: ~S is no interrupt line of ~S: ~S" n isa (mapcar #'car all)))))
                   (or lines (mapcar #'car all))))))
