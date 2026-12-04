;;;; defmx.lisp - the engines' methods as an ISA's instructions: DEFMETHOD-MX, the table, the dispatch of a class.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A method call is the GPU's instruction: a 32-bit value to a register
;;;; of the class bound to a subchannel. DEFMETHOD-MX gives the semantics of
;;;; a method that does more than store its value, as DEFMETHOD-RSX does for
;;;; the RSX (src/isa/rsx/defrsx.lisp):
;;;;
;;;;   (defmethod-mx :3d load-mme-instruction #x46 (ch v i last)
;;;;     ...)                                     ; one method
;;;;   (defmethod-mx :3d macro-call (#xE00 512) (ch v i last)
;;;;     ...)                                     ; 512 methods, I is 0..511
;;;;
;;;; * The engine is :3D (MAXWELL_B), :COMPUTE (KEPLER_COMPUTE_B), :I2M
;;;;   (KEPLER_INLINE_TO_MEMORY_B), :2D (FERMI_TWOD_A) or :DMA
;;;;   (MAXWELL_DMA_COPY_A). The address is a method index, or (BASE COUNT).
;;;; * The body sees CH (the channel), V (the value, already stored in its
;;;;   register), I (the element) and LAST (1 for the last word of its
;;;;   command header's data).
;;;; * DEFINE-MX-UNRUN names the methods that act on the hardware but are
;;;;   not described yet: a call to one is counted (*MX-UNRUN*) and each is
;;;;   named once. Every other method only stores its value.
;;;; * DEFINE-MX-DISPATCH (dispatch.lisp) makes each class's dispatch from
;;;;   the table: the store, then the body.

(in-package :isa.maxwell)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defstruct (mx-method-info (:conc-name mxm-))
    engine name base count fn)          ; FN nil: a method DEFINE-MX-UNRUN names

  (defvar *mx-method-table* nil "every method, in definition order")

  (defparameter *mx-engine-list* '(:3d :compute :i2m :2d :dma) "the engines, by their number in messages")

  (defun mx-engine-code (engine)
    (or (position engine *mx-engine-list*) (error "~S is no Maxwell engine" engine)))

  (defun mx-engine-methods (engine)
    (remove-if-not (lambda (m) (eq (mxm-engine m) engine)) *mx-method-table*))

  (defun mx-register-method (engine name base count fn)
    (mx-engine-code engine)
    (unless (and (integerp base) (integerp count) (>= base 0) (> count 0) (<= (+ base count) #x1000))
      (error "~S ~A: ~S ~S is not a method range" engine name base count))
    (dolist (m (mx-engine-methods engine))
      (when (and (not (string= (symbol-name (mxm-name m)) (symbol-name name)))
                 (< base (+ (mxm-base m) (mxm-count m))) (< (mxm-base m) (+ base count)))
        (error "~S ~A overlaps ~A" engine name (mxm-name m))))
    (let ((m (make-mx-method-info :engine engine :name name :base base :count count :fn fn)))
      (setq *mx-method-table*
            (append (remove-if (lambda (o) (and (eq (mxm-engine o) engine)
                                                (string= (symbol-name (mxm-name o)) (symbol-name name))))
                               *mx-method-table*)
                    (list m)))
      m))

  (defun mx-address-spec (address)
    (if (consp address) (list (first address) (or (second address) 1)) (list address 1))))

(defmacro defmethod-mx (engine name address (ch v i last) &body body)
  (destructuring-bind (base count) (mx-address-spec address)
    (let ((doc (and (stringp (car body)) (cdr body) (pop body)))
          (fn (intern (format nil "MX/~A/~A" (symbol-name engine) (symbol-name name)) :isa.maxwell)))
      `(progn
         (eval-when (:compile-toplevel :load-toplevel :execute)
           (mx-register-method ,engine ',name ,base ,count ',fn))
         (defun ,fn (,ch ,v ,i ,last)
           ,@(and doc (list doc))
           (declare (type (unsigned-byte 32) ,ch ,v ,i) (type (unsigned-byte 8) ,last) (ignorable ,ch ,v ,i ,last))
           ,@body
           nil)
         ',name))))

(defmacro define-mx-unrun (engine &rest methods)
  "methods that act but are not described yet: (name address) ..., address as for DEFMETHOD-MX"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     ,@(mapcar (lambda (m)
                 (destructuring-bind (base count) (mx-address-spec (second m))
                   `(mx-register-method ,engine ',(first m) ,base ,count nil)))
               methods)))

;;; ---- what the kit does not do: counted, each named once ------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 8) (20480)) *mx-said-method*)
         (type (unsigned-byte 64) *mx-past* *mx-noclass* *mx-refused*))
(defparameter *mx-said-method* (make-array 20480 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *mx-past* 0)              ; methods past their class's registers
(defparameter *mx-noclass* 0)           ; methods to a subchannel with no class the kit knows
(defparameter *mx-refused* 0)           ; launches with values no program means (a size past the limits)

(defun mx-class-of-engine (e)
  (declare (type (unsigned-byte 8) e))
  (case e (0 +class-maxwell-b+) (1 +class-kepler-compute-b+) (2 +class-kepler-inline-to-memory-b+)
    (3 +class-fermi-twod-a+) (otherwise +class-maxwell-dma-copy-a+)))

(defun mx-unrun (e m what)
  "method M of engine E acts, but the kit does not describe WHAT it does yet: counted, named once (WHAT: 0 the
   method, 1 a block linear operand)"
  (declare (type (unsigned-byte 8) e what) (type (unsigned-byte 32) m))
  (setq *mx-unrun* (+ *mx-unrun* 1))
  (let ((k (+ (* e #x1000) (logand m #xFFF))))
    (declare (type (unsigned-byte 32) k))
    (when (= (aref *mx-said-method* k) 0)
      (setf (aref *mx-said-method* k) 1)
      (if (= what 0)
          (say 0 "maxwell: method 0x" (hex m 3) " of class 0x" (hex (mx-class-of-engine e) 4)
               " acts, but is not described yet: its calls are counted")
          (say 0 "maxwell: method 0x" (hex m 3) " of class 0x" (hex (mx-class-of-engine e) 4)
               " has a block linear operand, which is not described yet: nothing is written"))))
  nil)

(defun mx-past (e m)
  (declare (type (unsigned-byte 8) e) (type (unsigned-byte 32) m))
  (setq *mx-past* (+ *mx-past* 1))
  (when (= *mx-past* 1)
    (say 0 "maxwell: method 0x" (hex m 3) " is past the registers of class 0x" (hex (mx-class-of-engine e) 4)
         ": it is dropped"))
  nil)

(defun mx-refuse-once (what)
  "a launch refused: counted, the first of each kind said"
  (declare (type (unsigned-byte 8) what))
  (setq *mx-refused* (+ *mx-refused* 1))
  (when (mx-say-once (+ 12 what))
    (case what
      (0 (say 0 "maxwell: an inline-to-memory launch of more than 64 MiB is refused: nothing is written"))
      (1 (say 0 "maxwell: a DMA copy of more than 256 MiB is refused: nothing is copied"))
      (otherwise (say 0 "maxwell: a launch is refused"))))
  nil)

(defun mx-counts-reset ()
  "the engines' counts as at power on (maxwell-reset)"
  (dotimes (k 20480) (setf (aref *mx-said-method* k) 0))
  (setq *mx-past* 0 *mx-noclass* 0 *mx-refused* 0 *mme-illegal* 0 *mme-cut* 0)
  nil)

;;; ---- the dispatch of a class ------------------------------------------------------------------------------------

(defmacro define-mx-dispatch (engine name nregs place)
  "(NAME ch m v last): VALUE stored in (PLACE ch m), then the body of M's method (DEFMETHOD-MX), or the count of
   an undescribed one (DEFINE-MX-UNRUN). Arrays of 32 elements or less get one clause for each element, so that
   each call has a constant index; larger ones a range test"
  (let ((e (mx-engine-code engine)) (clauses nil) (ranges nil))
    (dolist (m (mx-engine-methods engine))
      (let ((b (mxm-base m)) (n (mxm-count m)) (fn (mxm-fn m)))
        (if (or (null fn) (> n 32))
            (push `((and (>= m ,b) (< m ,(+ b n)))
                    ,(if fn `(,fn ch v (- m ,b) last) `(mx-unrun ,e m 0)))
                  ranges)
            (dotimes (i n) (push `(,(+ b i) (,fn ch v ,i last)) clauses)))))
    `(defun ,name (ch m v last)
       (declare (type (unsigned-byte 32) ch m v) (type (unsigned-byte 8) last))
       (if (>= m ,nregs)
           (mx-past ,e m)
           (progn
             (setf (,place ch m) v)
             (case m
               ,@(nreverse clauses)
               (otherwise
                (cond ,@(nreverse ranges))))))
       nil)))
