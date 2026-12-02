;;;; sx.lisp - integer shader expressions: Lisp forms written as SPIR-V instructions when a shader is built.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The presenter's compute shaders (raster.lisp) are integer arithmetic on
;;;; 32-bit signed values; SX writes such a form as the SPIR-V instructions
;;;; that compute it, into the module *PRESENT-SPV* (shader.lisp), at
;;;; expansion time: the form becomes a nest of SPV-OP calls that run when
;;;; the shader is built, each returning its result id.
;;;;
;;;;   (sx (+ (* a 3) (ash b -4)))        ; a, b: Lisp variables holding ids of i32 values
;;;;   (sx (if (< x 0) 0 x))              ; OpSelect: both arms are computed
;;;;   (sx (let ((d (- x x0))) (* d d)))  ; a value named once
;;;;
;;;; Forms: integers (i32 constants), symbols (ids), + - * (two's complement),
;;;; logand logior logxor lognot, (ash x k) with a literal K (left, or right
;;;; arithmetic), (shl x n) (shr x n) (lsr x n) by an id, comparisons < <= >
;;;; >= = /= (bool), and or not, (if c a b), min max (clamp x lo hi), let,
;;;; (param k) a word of the dispatch's parameters (an id, or a keyword named
;;;; by DEFINE-SX-PARAMS), (mem x y) a halfword of the rasterizer's memory
;;;; (both wrapped to its size), and the forms DEFINE-SX defines in these
;;;; terms. A form whose head is none of these is evaluated as Lisp: it must
;;;; give an id.

(in-package :present)

(declaim (type u32 *sx-void* *sx-i32* *sx-u32* *sx-bool* *sx-f32* *sx-v2i* *sx-v3u* *sx-v4u* *sx-v4f*
               *sx-p-param* *sx-params* *sx-mem-type* *sx-mem* *sx-mem-image* *sx-out-type* *sx-out*
               *sx-gid* *sx-mem-w* *sx-mem-h*))
(defparameter *sx-void* 0)
(defparameter *sx-i32* 0)
(defparameter *sx-u32* 0)
(defparameter *sx-bool* 0)
(defparameter *sx-f32* 0)
(defparameter *sx-v2i* 0)
(defparameter *sx-v3u* 0)
(defparameter *sx-v4u* 0)
(defparameter *sx-v4f* 0)
(defparameter *sx-p-param* 0)       ; pointer to an i32 of the parameters
(defparameter *sx-params* 0)        ; the parameters: binding 1
(defparameter *sx-mem-type* 0)      ; the rasterizer's memory, binding 0: R16ui
(defparameter *sx-mem* 0)
(defparameter *sx-mem-image* 0)     ; loaded in the function
(defparameter *sx-out-type* 0)      ; the output picture, binding 2: Rgba8
(defparameter *sx-out* 0)           ; loaded where a pixel is written, so only the shader that
                                    ; shows reads binding 2, which is set once that picture exists
(defparameter *sx-gid* 0)           ; GlobalInvocationId
(defparameter *sx-mem-w* 1024)      ; the memory's size: powers of two
(defparameter *sx-mem-h* 512)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *sx-param-names* nil "((keyword . word index) ...): DEFINE-SX-PARAMS")
  (defvar *sx-expanders* nil "((name lambda-list body) ...): DEFINE-SX")
  (defparameter *sx-binary*
    '((+ . OpIAdd) (- . OpISub) (* . OpIMul) (logand . OpBitwiseAnd) (logior . OpBitwiseOr)
      (logxor . OpBitwiseXor) (shl . OpShiftLeftLogical) (shr . OpShiftRightArithmetic)
      (lsr . OpShiftRightLogical)))
  (defparameter *sx-compare*
    '((< . OpSLessThan) (<= . OpSLessThanEqual) (> . OpSGreaterThan) (>= . OpSGreaterThanEqual)
      (= . OpIEqual) (/= . OpINotEqual)))

  (defun sx-bool-form-p (f)
    (and (consp f) (or (assoc (car f) *sx-compare*) (member (car f) '(and or not)))))

  (defun sx-compile (f)
    (cond
      ((integerp f) `(sx-const ,(if (>= f #x80000000) (- f #x100000000) f)))
      ((symbolp f) f)
      ((not (consp f)) (error "sx: ~S is not an expression" f))
      (t
       (let ((head (car f)) (args (cdr f)))
         (cond
           ((and (assoc head *sx-binary*) (eq head '-) (null (cdr args)))
            `(isa.spirv:spv-op *present-spv* OpSNegate *sx-i32* :new ,(sx-compile (car args))))
           ((assoc head *sx-binary*)
            (let ((op (cdr (assoc head *sx-binary*))))
              (reduce (lambda (acc x) `(isa.spirv:spv-op *present-spv* ,op *sx-i32* :new ,acc ,(sx-compile x)))
                      (cdr args) :initial-value (sx-compile (car args)))))
           ((eq head 'lognot) `(isa.spirv:spv-op *present-spv* OpNot *sx-i32* :new ,(sx-compile (car args))))
           ((eq head 'ash)
            (let ((k (second args)))
              (unless (integerp k) (error "sx: (ash x k) wants a literal k, not ~S" k))
              (cond ((= k 0) (sx-compile (car args)))
                    ((> k 0) `(isa.spirv:spv-op *present-spv* OpShiftLeftLogical *sx-i32* :new ,(sx-compile (car args))
                                                (sx-const ,k)))
                    (t `(isa.spirv:spv-op *present-spv* OpShiftRightArithmetic *sx-i32* :new ,(sx-compile (car args))
                                          (sx-const ,(- k)))))))
           ((assoc head *sx-compare*)
            `(isa.spirv:spv-op *present-spv* ,(cdr (assoc head *sx-compare*)) *sx-bool* :new
                               ,(sx-compile (first args)) ,(sx-compile (second args))))
           ((member head '(and or))
            (let ((op (if (eq head 'and) 'OpLogicalAnd 'OpLogicalOr)))
              (reduce (lambda (acc x) `(isa.spirv:spv-op *present-spv* ,op *sx-bool* :new ,acc ,(sx-compile x)))
                      (cdr args) :initial-value (sx-compile (car args)))))
           ((eq head 'not) `(isa.spirv:spv-op *present-spv* OpLogicalNot *sx-bool* :new ,(sx-compile (car args))))
           ((eq head 'if)
            `(isa.spirv:spv-op *present-spv* OpSelect ,(if (sx-bool-form-p (second args)) '*sx-bool* '*sx-i32*) :new
                               ,(sx-compile (first args)) ,(sx-compile (second args)) ,(sx-compile (third args))))
           ((member head '(min max))
            (let ((a (gensym "A")) (b (gensym "B")))
              `(let ((,a ,(sx-compile (first args))) (,b ,(sx-compile (second args))))
                 (isa.spirv:spv-op *present-spv* OpSelect *sx-i32* :new
                                   (isa.spirv:spv-op *present-spv* ,(if (eq head 'min) 'OpSLessThan 'OpSGreaterThan)
                                                     *sx-bool* :new ,a ,b)
                                   ,a ,b))))
           ((eq head 'clamp) (sx-compile `(max (min ,(first args) ,(third args)) ,(second args))))
           ((eq head 'let)
            `(let* ,(mapcar (lambda (b) (list (first b) (sx-compile (second b)))) (first args))
               ,@(butlast (cdr args))
               ,(sx-compile (car (last (cdr args))))))
           ((eq head 'param)
            (if (keywordp (first args))
                `(sx-param (sx-const ,(or (cdr (assoc (first args) *sx-param-names*))
                                          (error "sx: no parameter ~S" (first args)))))
                `(sx-param ,(sx-compile (first args)))))
           ((assoc head *sx-expanders*)
            (destructuring-bind (params body) (cdr (assoc head *sx-expanders*))
              (sx-compile (sublis (mapcar #'cons params args) body))))
           ((eq head 'mem) `(sx-mem-read ,(sx-compile (first args)) ,(sx-compile (second args))))
           (t f)))))))

;; (define-sx name (args) form): a form of SX written in SX, its arguments substituted (pure forms:
;; an argument used twice is computed twice; bind it with LET first)
(defmacro define-sx (name params form)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *sx-expanders* (cons '(,name ,params ,form) (remove ',name *sx-expanders* :key #'car)))
     ',name))

;; (define-sx-params :a :b ...): the parameter words' names, from word 0; (n :name) skips to N
(defmacro define-sx-params (&rest names)
  (let ((k 0) (out nil))
    (dolist (n names)
      (if (consp n)
          (progn (setq k (first n)) (push (cons (second n) k) out) (incf k))
          (progn (push (cons n k) out) (incf k))))
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (setq *sx-param-names* (append ',(nreverse out) *sx-param-names*))
       nil)))

(defmacro sx-param-index (name)
  "the word index of parameter NAME"
  (or (cdr (assoc name *sx-param-names*)) (error "no shader parameter ~S" name)))

(defmacro sx (form)
  "the SPIR-V for the integer expression FORM (see the header) -> its id"
  (sx-compile form))

(defun sx-const (v)
  "an i32 constant"
  (declare (type s32 v))
  (isa.spirv:spv-op *present-spv* OpConstant *sx-i32* :new (wrap 32 v)))

(defun sx-param (k)
  "word K (an i32 id) of the dispatch's parameters"
  (declare (type u32 k))
  (isa.spirv:spv-op *present-spv* OpLoad *sx-i32* :new
                    (isa.spirv:spv-op *present-spv* OpAccessChain *sx-p-param* :new *sx-params* (sx-const 0) k)))

(defun sx-mem-read (x y)
  "the halfword at (X, Y) of the memory, both wrapped to its size"
  (declare (type u32 x y))
  (let* ((xx (sx (logand x (sx-const (- *sx-mem-w* 1))))) (yy (sx (logand y (sx-const (- *sx-mem-h* 1)))))
         (c (isa.spirv:spv-op *present-spv* OpCompositeConstruct *sx-v2i* :new xx yy))
         (v (isa.spirv:spv-op *present-spv* OpImageRead *sx-v4u* :new *sx-mem-image* c)))
    (isa.spirv:spv-op *present-spv* OpBitcast *sx-i32* :new
                      (isa.spirv:spv-op *present-spv* OpCompositeExtract *sx-u32* :new v 0))))

(defun sx-mem-write (x y v)
  "the halfword V at (X, Y) of the memory (in range)"
  (declare (type u32 x y v))
  (let* ((c (isa.spirv:spv-op *present-spv* OpCompositeConstruct *sx-v2i* :new x y))
         (u (isa.spirv:spv-op *present-spv* OpBitcast *sx-u32* :new v))
         (texel (isa.spirv:spv-op *present-spv* OpCompositeConstruct *sx-v4u* :new u u u u)))
    (isa.spirv:spv-op *present-spv* OpImageWrite *sx-mem-image* c texel)
    nil))

(defun sx-out-write (x y r g b)
  "the output picture's pixel (X, Y): 8-bit channels R G B, opaque"
  (declare (type u32 x y r g b))
  (let* ((c (isa.spirv:spv-op *present-spv* OpCompositeConstruct *sx-v2i* :new x y))
         (k (isa.spirv:spv-op *present-spv* OpConstant *sx-f32* :new (f32-bits (/ 1.0 255.0))))
         (one (isa.spirv:spv-op *present-spv* OpConstant *sx-f32* :new (f32-bits 1.0)))
         (fr (isa.spirv:spv-op *present-spv* OpFMul *sx-f32* :new
                               (isa.spirv:spv-op *present-spv* OpConvertSToF *sx-f32* :new r) k))
         (fg (isa.spirv:spv-op *present-spv* OpFMul *sx-f32* :new
                               (isa.spirv:spv-op *present-spv* OpConvertSToF *sx-f32* :new g) k))
         (fb (isa.spirv:spv-op *present-spv* OpFMul *sx-f32* :new
                               (isa.spirv:spv-op *present-spv* OpConvertSToF *sx-f32* :new b) k))
         (texel (isa.spirv:spv-op *present-spv* OpCompositeConstruct *sx-v4f* :new fr fg fb one)))
    (isa.spirv:spv-op *present-spv* OpImageWrite (isa.spirv:spv-op *present-spv* OpLoad *sx-out-type* :new *sx-out*)
                      c texel)
    nil))

(defun sx-gid (k)
  "component K (0 x, 1 y) of the invocation's global id, as an i32"
  (declare (type u32 k))
  (isa.spirv:spv-op *present-spv* OpBitcast *sx-i32* :new
                    (isa.spirv:spv-op *present-spv* OpCompositeExtract *sx-u32* :new
                                      (isa.spirv:spv-op *present-spv* OpLoad *sx-v3u* :new *sx-gid*) k)))

(defun sx-begin ()
  "a compute shader's module: types, the three bindings, the entry, its first block -> the
   function's id (for SX-END)"
  (let ((m *present-spv*))
    (present-spv-clear m)
    (isa.spirv:spv-op m OpCapability 'Shader)
    (isa.spirv:spv-op m OpCapability 'StorageImageExtendedFormats)
    (isa.spirv:spv-op m OpMemoryModel 'Logical 'GLSL450)
    (let ((main (isa.spirv::spv-id m)))
      (setq *sx-void* (isa.spirv:spv-op m OpTypeVoid :new)
            *sx-i32* (isa.spirv:spv-op m OpTypeInt :new 32 1)
            *sx-u32* (isa.spirv:spv-op m OpTypeInt :new 32 0)
            *sx-bool* (isa.spirv:spv-op m OpTypeBool :new)
            *sx-f32* (isa.spirv:spv-op m OpTypeFloat :new 32))
      (setq *sx-v2i* (isa.spirv:spv-op m OpTypeVector :new *sx-i32* 2)
            *sx-v3u* (isa.spirv:spv-op m OpTypeVector :new *sx-u32* 3)
            *sx-v4u* (isa.spirv:spv-op m OpTypeVector :new *sx-u32* 4)
            *sx-v4f* (isa.spirv:spv-op m OpTypeVector :new *sx-f32* 4))
      (let* ((fn (isa.spirv:spv-op m OpTypeFunction :new *sx-void*))
             (rt (isa.spirv:spv-op m OpTypeRuntimeArray :new *sx-i32*))
             (st (isa.spirv:spv-op m OpTypeStruct :new rt))
             (pst (isa.spirv:spv-op m OpTypePointer :new 'Uniform st))
             (pgid (isa.spirv:spv-op m OpTypePointer :new 'Input *sx-v3u*)))
        (setq *sx-p-param* (isa.spirv:spv-op m OpTypePointer :new 'Uniform *sx-i32*)
              *sx-mem-type* (isa.spirv:spv-op m OpTypeImage :new *sx-u32* (isa.spirv::spv-enum Dim "2D") 0 0 0 2 'R16ui)
              *sx-out-type* (isa.spirv:spv-op m OpTypeImage :new *sx-f32* (isa.spirv::spv-enum Dim "2D") 0 0 0 2 'Rgba8))
        (let ((pmem (isa.spirv:spv-op m OpTypePointer :new 'UniformConstant *sx-mem-type*))
              (pout (isa.spirv:spv-op m OpTypePointer :new 'UniformConstant *sx-out-type*)))
          (setq *sx-params* (isa.spirv:spv-op-in m :types OpVariable pst :new 'Uniform)
                *sx-mem* (isa.spirv:spv-op-in m :types OpVariable pmem :new 'UniformConstant)
                *sx-out* (isa.spirv:spv-op-in m :types OpVariable pout :new 'UniformConstant)
                *sx-gid* (isa.spirv:spv-op-in m :types OpVariable pgid :new 'Input)))
        (isa.spirv:spv-op m OpDecorate rt 'ArrayStride 4)
        (isa.spirv:spv-op m OpMemberDecorate st 0 'Offset 0)
        (isa.spirv:spv-op m OpDecorate st 'BufferBlock)
        (isa.spirv:spv-op m OpDecorate *sx-mem* 'DescriptorSet 0)
        (isa.spirv:spv-op m OpDecorate *sx-mem* 'Binding 0)
        (isa.spirv:spv-op m OpDecorate *sx-params* 'DescriptorSet 0)
        (isa.spirv:spv-op m OpDecorate *sx-params* 'Binding 1)
        (isa.spirv:spv-op m OpDecorate *sx-out* 'DescriptorSet 0)
        (isa.spirv:spv-op m OpDecorate *sx-out* 'Binding 2)
        (isa.spirv:spv-op m OpDecorate *sx-gid* 'BuiltIn 'GlobalInvocationId)
        (isa.spirv:spv-op m OpEntryPoint 'GLCompute main "main" *sx-gid*)
        (isa.spirv:spv-op m OpExecutionMode main 'LocalSize 8 8 1)
        (isa.spirv:spv-op m OpFunction *sx-void* main 'None fn)
        (isa.spirv:spv-op m OpLabel :new)
        (setq *sx-mem-image* (isa.spirv:spv-op m OpLoad *sx-mem-type* :new *sx-mem*)))
      main)))

(defun sx-when-begin (cond)
  "the instructions that follow run only where COND (a bool id) holds, until SX-WHEN-END -> its merge label"
  (declare (type u32 cond))
  (let* ((m *present-spv*) (then (isa.spirv::spv-id m)) (merge (isa.spirv::spv-id m)))
    (isa.spirv:spv-op m OpSelectionMerge merge 'None)
    (isa.spirv:spv-op m OpBranchConditional cond then merge)
    (isa.spirv:spv-op m OpLabel then)
    merge))

(defun sx-when-end (merge)
  (declare (type u32 merge))
  (isa.spirv:spv-op *present-spv* OpBranch merge)
  (isa.spirv:spv-op *present-spv* OpLabel merge)
  nil)

(defun sx-end ()
  "the end of the shader's function"
  (isa.spirv:spv-op *present-spv* OpReturn)
  (isa.spirv:spv-op *present-spv* OpFunctionEnd)
  nil)
