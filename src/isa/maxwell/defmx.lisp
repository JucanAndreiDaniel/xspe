;;;; defmx.lisp - the engines' methods as an ISA's instructions: the class tables, DEFMETHOD-MX, the dispatch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The classes' methods come from NVIDIA's class headers ([OPENGPUDOC]):
;;;; tools/mxgen writes them as DEFINE-MX-CLASS forms in gen/methods.lisp,
;;;; which is committed and made again only with XSPE_REGEN. Each method
;;;; has its number (an index: the header's byte offset divided by 4), the
;;;; strides of its indices, and its fields with their named values. The
;;;; descriptions use the names, never the numbers:
;;;;
;;;;   (mxr :3d launch-dma)                   the method's number
;;;;   (mxr :3d set-color-target-format 2)    element 2 of an array method
;;;;   (mxf :3d set-color-target-format v x)  field V of value X
;;;;   (mxv :3d set-mme-shadow-ram-control mode method-replay)   a named value
;;;;
;;;; A method that a program sends but no header names (the 3D engine's
;;;; DRAW_TEXTURE registers, which MAXWELL_B's header leaves as a hole) is
;;;; declared with DEFINE-MX-EXTRA, with its source.
;;;;
;;;; A method call is the GPU's instruction: a 32-bit value to a register
;;;; of the class bound to a subchannel. DEFMETHOD-MX gives the semantics of
;;;; a method that does more than store its value, as DEFMETHOD-RSX does for
;;;; the RSX (src/isa/rsx/defrsx.lisp):
;;;;
;;;;   (defmethod-mx :3d load-mme-instruction-ram (ch v i last)
;;;;     ...)                                     ; one method
;;;;   (defmethod-mx :3d (call-mme-macro 512) (ch v i last)
;;;;     ...)                                     ; 512 methods from it, I is 0..511
;;;;
;;;; * The engine is :3D (MAXWELL_B), :COMPUTE (MAXWELL_COMPUTE_B), :I2M
;;;;   (KEPLER_INLINE_TO_MEMORY_B), :2D (FERMI_TWOD_A) or :DMA
;;;;   (MAXWELL_DMA_COPY_A). The address is a method's name, or (NAME COUNT):
;;;;   COUNT methods from it, or (NAME COUNT INDEX...): from that element of
;;;;   an array method.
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

  ;; the class tables: "ENGINE/METHOD" -> (index strides fields), fields ((name hi lo (value n) ...) ...)
  (defvar *mx-class-methods* (make-hash-table :test 'equal))

  (defun mx-key (engine name) (concatenate 'string (symbol-name engine) "/" (symbol-name name)))

  (defun mx-class-register (engine methods)
    (dolist (m methods)
      (setf (gethash (mx-key engine (first m)) *mx-class-methods*) (rest m))))

  (defun mx-method-find (engine name)
    (or (gethash (mx-key engine name) *mx-class-methods*)
        (error "~S has no method ~A in its class table (gen/methods.lisp)" engine name)))

  (defun mx-method-index (engine name &rest idx)
    "the number of method NAME of ENGINE, with the indices IDX of an array method (integers)"
    (destructuring-bind (base strides fields) (mx-method-find engine name)
      (declare (ignore fields))
      (unless (<= (length idx) (length strides))
        (error "~S ~A has ~D indices, not ~D" engine name (length strides) (length idx)))
      (+ base (reduce #'+ (mapcar #'* idx strides)))))

  (defun mx-field-find (engine method field)
    (or (find (symbol-name field) (third (mx-method-find engine method))
              :key (lambda (f) (symbol-name (first f))) :test #'string=)
        (error "~S ~A has no field ~A" engine method field)))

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

  (defun mx-address-spec (engine address)
    "(base count) of ADDRESS: a method's name, or (NAME COUNT INDEX...): COUNT methods from element INDEX... of
     an array method"
    (if (consp address)
        (list (apply #'mx-method-index engine (first address) (cddr address)) (or (second address) 1))
        (list (mx-method-index engine address) 1)))

  (defun mx-address-name (address)
    "the name an address registers: the method's, with the element's indices"
    (if (and (consp address) (cddr address))
        (intern (format nil "~A~{-~D~}" (symbol-name (first address)) (cddr address)) :isa.maxwell)
        (if (consp address) (first address) address))))

(defmacro define-mx-class (engine class name header &rest methods)
  "a class's methods, as tools/mxgen writes them from NVIDIA's header (gen/methods.lisp)"
  (declare (ignore class name header))
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (mx-class-register ,engine ',methods)))

(defmacro define-mx-extra (engine &rest methods)
  "methods a program sends that the class's header does not name: (name index (strides) fields), as in
   DEFINE-MX-CLASS; each with its source where it is used"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (dolist (m ',methods)
       (when (gethash (mx-key ,engine (first m)) *mx-class-methods*)
         (error "~S ~A is in the class's header already" ,engine (first m))))
     (mx-class-register ,engine ',methods)))

(defmacro mxr (engine name &rest idx)
  "the number of method NAME of ENGINE; IDX are the indices of an array method (forms)"
  (destructuring-bind (base strides fields) (mx-method-find engine name)
    (declare (ignore fields))
    (unless (<= (length idx) (length strides))
      (error "~S ~A has ~D indices, not ~D" engine name (length strides) (length idx)))
    (if (every #'integerp idx)
        (apply #'mx-method-index engine name idx)
        `(+ ,base ,@(mapcar (lambda (x s) `(* ,x ,s)) idx strides)))))

(defmacro mxf (engine method field value)
  "field FIELD of a value of method METHOD"
  (destructuring-bind (hi lo &rest values) (rest (mx-field-find engine method field))
    (declare (ignore values))
    `(ldb (byte ,(+ 1 (- hi lo)) ,lo) ,value)))

(defmacro mxw (engine method &rest fields)
  "a value of METHOD with each (FIELD VALUE) in its place: VALUE a name of the field's values or a number"
  (let ((w 0))
    (dolist (f fields w)
      (destructuring-bind (hi lo &rest values) (rest (mx-field-find engine method (first f)))
        (let ((v (if (integerp (second f))
                     (second f)
                     (or (second (find (symbol-name (second f)) values :key (lambda (x) (symbol-name (first x)))
                                       :test #'string=))
                         (error "~S ~A ~A has no value ~A" engine method (first f) (second f))))))
          (unless (< v (ash 1 (+ 1 (- hi lo)))) (error "~S ~A ~A: ~D does not fit" engine method (first f) v))
          (setq w (dpb v (byte (+ 1 (- hi lo)) lo) w)))))))

(defmacro mxv (engine method field name)
  "the value NAME of field FIELD of method METHOD"
  (let ((v (find (symbol-name name) (cdddr (mx-field-find engine method field))
                 :key (lambda (x) (symbol-name (first x))) :test #'string=)))
    (unless v (error "~S ~A ~A has no value ~A" engine method field name))
    (second v)))

;; the fields of a compute class's launch descriptor (the QMD), as tools/mxgen --qmd writes them (gen/qmd.lisp):
;; NAME -> (hi lo (stride) (value n)...), bits of the descriptor's words (bit 32 w + b is bit b of word w)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *mx-qmd-fields* (make-hash-table :test 'equal))
  (defun mx-qmd-find (name)
    (or (gethash (symbol-name name) *mx-qmd-fields*)
        (error "the QMD has no field ~A (gen/qmd.lisp)" name))))

(defmacro define-mx-qmd (engine header prefix &rest fields)
  "a compute class's QMD fields, as tools/mxgen --qmd writes them from NVIDIA's header (gen/qmd.lisp)"
  (declare (ignore engine header prefix))
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (dolist (f ',fields) (setf (gethash (symbol-name (first f)) *mx-qmd-fields*) (rest f)))))

(defmacro mxq (words name &rest idx)
  "field NAME (of element IDX of an array field) of the QMD in WORDS, a (simple-array (unsigned-byte 32) (64))"
  (destructuring-bind (hi lo strides &rest values) (mx-qmd-find name)
    (declare (ignore values))
    (let ((w (+ 1 (- hi lo))))
      (unless (= (length idx) (length strides)) (error "the QMD field ~A has ~D indices" name (length strides)))
      (if (null strides)
          `(ldb (byte ,w ,(mod lo 32)) (aref ,words ,(floor lo 32)))
          ;; each element in one word: one bit, or a stride of whole words
          (progn
            (unless (or (= w 1) (= (mod (first strides) 32) 0))
              (error "the QMD field ~A's elements cross words" name))
            `(let ((b (+ ,lo (* ,(first idx) ,(first strides)))))
               (declare (type (unsigned-byte 32) b))
               (logand (ash (aref ,words (ash b -5)) (- (logand b 31))) ,(- (ash 1 w) 1))))))))

(defmacro mxqv (name value)
  "the value VALUE of the QMD's field NAME"
  (let ((v (find (symbol-name value) (cdddr (mx-qmd-find name)) :key (lambda (x) (symbol-name (first x)))
                 :test #'string=)))
    (unless v (error "the QMD field ~A has no value ~A" name value))
    (second v)))

;; a register of channel CH by its method's name: (reg-3d ch load-constant-buffer-offset), (reg-3d ch
;; set-color-target-format rt); places for SETF
(defmacro reg-3d (ch name &rest idx) `(mx-r3d ,ch (mxr :3d ,name ,@idx)))
(defmacro reg-comp (ch name &rest idx) `(mx-rcomp ,ch (mxr :compute ,name ,@idx)))
(defmacro reg-i2m (ch name &rest idx) `(mx-ri2m ,ch (mxr :i2m ,name ,@idx)))
(defmacro reg-2d (ch name &rest idx) `(mx-r2d ,ch (mxr :2d ,name ,@idx)))
(defmacro reg-dma (ch name &rest idx) `(mx-rdma ,ch (mxr :dma ,name ,@idx)))

(defmacro mx-is (engine method field name value)
  "does field FIELD of VALUE, a value of METHOD, hold the value NAME?"
  `(= (mxf ,engine ,method ,field ,value) (mxv ,engine ,method ,field ,name)))

(defmacro defmethod-mx (engine address (ch v i last) &body body)
  (destructuring-bind (base count) (mx-address-spec engine address)
    (let ((doc (and (stringp (car body)) (cdr body) (pop body)))
          (name (mx-address-name address))
          (fn (intern (format nil "MX/~A/~A" (symbol-name engine) (symbol-name (mx-address-name address)))
                      :isa.maxwell)))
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
  "methods that act but are not described yet: each an address, as for DEFMETHOD-MX"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     ,@(mapcar (lambda (m)
                 (destructuring-bind (base count) (mx-address-spec engine m)
                   `(mx-register-method ,engine ',(mx-address-name m) ,base ,count nil)))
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
      (2 (say 0 "maxwell: a 2D blit with a step of 256 pixels or more, an origin past 2^25 pixels or a destination"
              " past 2^20 pixels is refused: nothing is written"))
      (3 (say 0 "maxwell: an inline-to-memory launch to blocks of more than 32 GOBs is refused: nothing is written"))
      (4 (say 0 "maxwell: a DMA copy of a block linear operand whose block the GM20B does not use (not one GOB wide,"
              " or more than 32 GOBs) is refused: nothing is copied"))
      (otherwise (say 0 "maxwell: a launch is refused"))))
  nil)

(defun mx-counts-reset ()
  "the engines' counts as at power on (maxwell-reset)"
  (dotimes (k 20480) (setf (aref *mx-said-method* k) 0))
  (setq *mx-past* 0 *mx-noclass* 0 *mx-refused* 0 *mme-illegal* 0 *mme-alu-zero* 0 *mme-cut* 0)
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
