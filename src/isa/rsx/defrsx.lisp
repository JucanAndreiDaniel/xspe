;;;; defrsx.lisp - the RSX as an ISA: DEFMETHOD-RSX, the method table, RSX enumerations.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A method is the RSX's instruction: the FIFO writes a 32-bit value to a
;;;; method address (a register of one of the classes bound to the channel).
;;;; DEFMETHOD-RSX gives a method's semantics as effects on the abstract
;;;; graphics state (src/core/gfx.lisp), spelled as Vulkan's DEFVK spells
;;;; them, so that ctil can match RSX state changes against Vulkan commands:
;;;;
;;;;   (defmethod-rsx NV4097_SET_DEPTH_FUNC #x0A6C (value)
;;;;     (setf (gs depth compare) (rsx->gfx compare-op value)))
;;;;
;;;;   (defmethod-rsx NV4097_SET_VERTEX_DATA_ARRAY_FORMAT (#x1740 16 4) (value i)
;;;;     ...)                                      ; 16 methods, 4 bytes apart; I is 0..15
;;;;
;;;; * NAME is the method's name in the GCM spelling; the class is its
;;;;   prefix (NV4097, NV406E, NV0039, NV3062, NV308A, NV3089, GCM).
;;;; * ADDRESS is the byte address in the 64 KiB method space, or (BASE
;;;;   COUNT STRIDE) for an arrayed method; STRIDE is a power of two.
;;;; * The parameters name the value written and, for arrayed methods, the
;;;;   element index. The body sees RSX (the machine, state.lisp) and GFX
;;;;   (its abstract state, for GS). (mreg NAME [i]) reads a method's
;;;;   register as last written: every write is stored before the body runs.
;;;; * (rsx->gfx kind x) turns an RSX enumerant into the canonical code.
;;;; * Options before the body: a docstring.
;;;;
;;;; The body is static Lisp (docs/lisp.md). DEFMETHOD-RSX records it
;;;; unexpanded (RSX-SEM-BODY) for the matcher, with the fields it assigns
;;;; (RSX-WRITES), including those of the DEFRSX-DERIVE helpers it calls; and
;;;; it defines RSX/NAME (rsx value index). DEFINE-RSX-REGISTERS names
;;;; methods that only store their value (read later with REG). The
;;;; dispatcher (dispatch.lisp) is generated from the table.

(in-package :isa.rsx)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defstruct (rsx-method-info (:conc-name rmi-))
    name class          ; symbol; class string ("NV4097")
    base count stride   ; byte address of element 0, element count, bytes between elements
    params body doc     ; as written
    fn                  ; RSX/NAME, or nil for a plain register
    writes)             ; ((group field) ...) of the abstract state

  (defvar *rsx-methods* nil "every method, in definition order")
  (defvar *rsx-helpers* nil "((name . writes) ...): the DEFRSX-DERIVE helpers")
  (defvar *rsx-enum-maps* nil "((kind (rsx-value . code) ...) ...)")

  (defun rsx-find-method (name &optional (errorp t))
    (or (find (string name) *rsx-methods* :key (lambda (m) (symbol-name (rmi-name m))) :test #'string=)
        (and errorp (error "no RSX method ~A" name))))

  (defun rsx-method-at (address)
    "the method that ADDRESS (a byte address) belongs to, and the element index; or nil"
    (dolist (m *rsx-methods* nil)
      (let ((d (- address (rmi-base m))))
        (when (and (>= d 0) (< d (* (rmi-count m) (rmi-stride m))) (= (mod d (rmi-stride m)) 0))
          (return (values m (floor d (rmi-stride m))))))))

  (defun rsx-method-name-at (address)
    "NAME or (NAME i) for the method at ADDRESS, or the address"
    (multiple-value-bind (m i) (rsx-method-at address)
      (cond ((null m) address)
            ((= (rmi-count m) 1) (rmi-name m))
            (t (list (rmi-name m) i)))))

  (defun rsx-class-of (name)
    (let* ((s (symbol-name name)) (u (position #\_ s)))
      (if u (subseq s 0 u) s)))

  (defun rsx-word-index (m i)
    "the register number (word index) of element I of method M"
    (+ (ash (rmi-base m) -2) (* i (ash (rmi-stride m) -2))))

  (defun rsx-collect-writes (body)
    "the fields BODY assigns, with those of the DEFRSX-DERIVE helpers it calls"
    (let ((out (reverse (gfx-collect-writes body))))
      (labels ((walk (x)
                 (when (consp x)
                   (let ((h (and (symbolp (car x)) (assoc (car x) *rsx-helpers*))))
                     (when h
                       (dolist (w (cdr h)) (pushnew w out :test #'equal))))
                   (mapc #'walk x))))
        (walk body))
      (reverse out)))

  (defun rsx-register-method (name base count stride params body doc fn)
    (unless (and (integerp base) (= (mod base 4) 0) (< base #x10000))
      (error "~A: ~S is not a method address" name base))
    (unless (and (integerp stride) (>= stride 4) (= (logcount stride) 1))
      (error "~A: the stride ~S is not a power of two" name stride))
    (unless (<= (+ base (* (- count 1) stride)) #xFFFC)
      (error "~A: elements beyond the method space" name))
    (dotimes (i count)
      (let ((m (rsx-method-at (+ base (* i stride)))))
        (when (and m (not (string= (symbol-name (rmi-name m)) (symbol-name name))))
          (error "~A overlaps ~A at ~X" name (rmi-name m) (+ base (* i stride))))))
    (let ((m (make-rsx-method-info :name name :class (rsx-class-of name) :base base :count count
                                   :stride stride :params params :body body :doc doc :fn fn
                                   :writes (rsx-collect-writes body)))
          (old (rsx-find-method name nil)))
      (setq *rsx-methods* (if old
                              (substitute m old *rsx-methods*)
                              (append *rsx-methods* (list m))))
      m)))

(defun rsx-sem-body (name)
  "the semantics of method NAME as DEFMETHOD-RSX recorded it: (params . body)"
  (let ((m (rsx-find-method name)))
    (cons (rmi-params m) (rmi-body m))))

(defun rsx-writes (name)
  "the (group field) pairs of the abstract state that method NAME assigns"
  (rmi-writes (rsx-find-method name)))

;;; ---- the forms -------------------------------------------------------------------------------------

(defmacro mreg (name &optional (i 0))
  "the register of method NAME (element I) of the machine RSX"
  (let ((m (rsx-find-method name)))
    `(aref (rsx-regs rsx) ,(if (integerp i)
                               (progn (unless (< -1 i (rmi-count m)) (error "~A has no element ~D" name i))
                                      (rsx-word-index m i))
                               `(+ ,(ash (rmi-base m) -2) (* ,i ,(ash (rmi-stride m) -2)))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun rsx-fn-name (name)
    (intern (concatenate 'string "RSX/" (symbol-name name)) :isa.rsx))

  (defun rsx-address-spec (address)
    "ADDRESS or (BASE COUNT STRIDE) -> (base count stride)"
    (if (consp address)
        (destructuring-bind (base &optional (count 1) (stride 4)) address (list base count stride))
        (list address 1 4))))

(defmacro defmethod-rsx (name address params &body body)
  (destructuring-bind (base count stride) (rsx-address-spec address)
    (let* ((doc (and (stringp (car body)) (cdr body) (pop body)))
           (fn (rsx-fn-name name))
           (value (first params))
           (index (or (second params) (intern "INDEX" :isa.rsx))))
      (when (and (> count 1) (null (second params)))
        (error "~A is arrayed: name its index" name))
      `(progn
         (eval-when (:compile-toplevel :load-toplevel :execute)
           (rsx-register-method ',name ,base ,count ,stride ',params ',body ,doc ',fn))
         (defun ,fn (rsx ,value ,index)
           ,@(and doc (list doc))
           (declare (type rsx rsx) (type u32 ,value) (type u16 ,index) (ignorable rsx ,value ,index))
           (let ((gfx (rsx-gfx rsx)))
             (declare (ignorable gfx))
             ,@body)
           nil)
         ',name))))

(defmacro defmethods-rsx (methods params &body body)
  "one body for several methods: METHODS is ((name address) ...)"
  `(progn ,@(mapcar (lambda (m) `(defmethod-rsx ,(first m) ,(second m) ,params ,@body)) methods)))

(defmacro define-rsx-registers (&rest methods)
  "methods that only store their value: (name address [doc]) ..., address as for DEFMETHOD-RSX"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     ,@(mapcar (lambda (m)
                 (destructuring-bind (base count stride) (rsx-address-spec (second m))
                   `(rsx-register-method ',(first m) ,base ,count ,stride nil nil ,(third m) nil)))
               methods)))

(defmacro defrsx-derive (name params &body body)
  "a helper that derives abstract state from registers, shared by methods: (NAME rsx args...).
   PARAMS are ((arg type) ...). Its writes count as the writes of every method that calls it."
  (let ((doc (and (stringp (car body)) (cdr body) (pop body))))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setq *rsx-helpers* (cons (cons ',name (rsx-collect-writes ',body))
                                   (remove ',name *rsx-helpers* :key #'car))))
       (defun ,name (rsx ,@(mapcar #'first params))
         ,@(and doc (list doc))
         (declare (type rsx rsx) ,@(mapcar (lambda (p) `(type ,(second p) ,(first p))) params))
         (let ((gfx (rsx-gfx rsx)))
           (declare (ignorable gfx))
           ,@body)
         nil))))

;;; ---- RSX enumerants -> canonical codes ---------------------------------------------------------------

;; (define-rsx-enum kind (name rsx-value...) ...): the RSX values of each
;; canonical enumerant NAME of KIND (src/core/gfx.lisp)
(defmacro define-rsx-enum (kind &rest pairs)
  (let ((map nil))
    (dolist (p pairs)
      (let ((code (gfx-enum-code kind (first p))))
        (dolist (v (rest p)) (push (cons v code) map))))
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (setq *rsx-enum-maps* (cons '(,kind ,@(nreverse map)) (remove ',kind *rsx-enum-maps* :key #'car)))
       ',kind)))

(defmacro rsx->gfx (kind x)
  "the canonical code of the RSX value X of enumeration KIND (0 for a value the RSX does not define)"
  (let ((m (or (cdr (assoc (symbol-name kind) *rsx-enum-maps* :key #'symbol-name :test #'string=))
               (error "no RSX map for ~S" kind))))
    `(case ,x ,@(mapcar (lambda (p) `(,(car p) ,(cdr p))) m) (otherwise 0))))

;; GL-style values, as NV40 takes them
(define-rsx-enum topology
  (point-list 1) (line-list 2) (line-loop 3) (line-strip 4) (triangle-list 5) (triangle-strip 6)
  (triangle-fan 7) (quad-list 8) (quad-strip 9) (polygon 10))
(define-rsx-enum compare-op
  (never #x200) (less #x201) (equal #x202) (less-or-equal #x203) (greater #x204) (not-equal #x205)
  (greater-or-equal #x206) (always #x207))
(define-rsx-enum stencil-op
  (zero 0) (keep #x1E00) (replace #x1E01) (increment-and-clamp #x1E02) (decrement-and-clamp #x1E03)
  (invert #x150A) (increment-and-wrap #x8507) (decrement-and-wrap #x8508))
(define-rsx-enum blend-factor
  (zero 0) (one 1) (src-color #x300) (one-minus-src-color #x301) (src-alpha #x302)
  (one-minus-src-alpha #x303) (dst-alpha #x304) (one-minus-dst-alpha #x305) (dst-color #x306)
  (one-minus-dst-color #x307) (src-alpha-saturate #x308) (constant-color #x8001)
  (one-minus-constant-color #x8002) (constant-alpha #x8003) (one-minus-constant-alpha #x8004))
(define-rsx-enum blend-op
  (add #x8006) (min #x8007) (max #x8008) (subtract #x800A) (reverse-subtract #x800B)
  (reverse-subtract-signed #xF005) (add-signed #xF006) (reverse-add-signed #xF007))
(define-rsx-enum logic-op
  (clear #x1500) (and #x1501) (and-reverse #x1502) (copy #x1503) (and-inverted #x1504) (no-op #x1505)
  (xor #x1506) (or #x1507) (nor #x1508) (equivalent #x1509) (invert #x150A) (or-reverse #x150B)
  (copy-inverted #x150C) (or-inverted #x150D) (nand #x150E) (set #x150F))
(define-rsx-enum cull-mode (front #x404) (back #x405) (front-and-back #x408))
(define-rsx-enum front-face (clockwise #x900) (counter-clockwise #x901))
(define-rsx-enum polygon-mode (point #x1B00) (line #x1B01) (fill #x1B02))
(define-rsx-enum shade-model (flat #x1D00) (smooth #x1D01))

;;; ---- RSX formats ---------------------------------------------------------------------------------

;; Texture, vertex and surface formats are core texel formats (format.lisp);
;; the abstract state holds their codes, and a host derives its formats from
;; them (src/isa/vk/format.lisp).

;;; ---- guest memory fields -> host objects -------------------------------------------------------------

;; The RSX names memory (ADDRESS and PITCH fields of the abstract state);
;; a host API names objects that a run-time cache creates for that memory.
;; A change of a memory field is a change of the host fields it resolves
;; to: this is the input a matcher (vk-state-change-plan) takes.
(defparameter *rsx-memory-fields*
  '(((vertex-buffer address) (vertex-buffer buffer) (vertex-buffer offset))
    ((index address) (index buffer) (index offset))
    ((attachment address) (attachment view))
    ((attachment pitch) (attachment view))
    ((depth-attachment address) (depth-attachment view) (depth-attachment stencil-view))
    ((depth-attachment pitch) (depth-attachment view) (depth-attachment stencil-view))))

(defun rsx-host-fields (fields)
  "FIELDS ((group field) ...) with each guest-memory field replaced by the host fields it resolves to"
  (let ((out nil))
    (dolist (f fields (nreverse out))
      (let ((m (assoc (mapcar #'symbol-name f) *rsx-memory-fields*
                      :key (lambda (k) (mapcar #'symbol-name k)) :test #'equal)))
        (dolist (h (if m (cdr m) (list f)))
          (pushnew h out :test (lambda (a b) (equal (mapcar #'symbol-name a) (mapcar #'symbol-name b)))))))))
