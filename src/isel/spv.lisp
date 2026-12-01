;;;; spv.lisp - the SPIR-V host layer: SPIR-V operations on four 32-bit lanes as tiles, for every guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A pair onto SPIR-V (spuspv.lisp, rsxspv.lisp) covers a guest's lane
;;;; body (one lane of a VMAP: LANE-MAP, guest.lisp) with these tiles. A tile
;;;; is one SPIR-V operation instance on a four-lane vector, its lane body
;;;; taken from the operation's DEFSPV semantics (SPV-SEM-LAMBDA), with a
;;;; lane kind for its result and each operand:
;;;;
;;;;   :u32   a 32-bit integer lane (uvec4)
;;;;   :f32   a 32-bit float lane, as its bits (vec4)
;;;;   :bool  a boolean lane, 0 or 1 (bvec4)
;;;;
;;;; priced by the build's GPU cost model (docs/cost.md), an operation it
;;;; cannot run priced out. The integer set (SPV-INT-TILES) and the float set
;;;; (SPV-FLOAT-TILES, under the float environment a pair's modules declare)
;;;; come from the one builder (SPV-TILE). SPV-OPERAND-VALUE is how a tile
;;;; sees an operand (PLAN-EXPR's OPERAND).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(spv-lane-type spv-tile spirv-int-ops spv-int-tiles spv-float-tiles spv-tile-cost
            spv-operand-value *spv-float-rules* spv-float-body spv-float-leaf-p spv-emit-step spv-float-host))

  ;; SPIR-V's SPV-VMAP, a vmap of any lane count and widths, counts as
  ;; vocabulary: it is a core candidate
  (pushnew "SPV-VMAP" *vocabulary-macros* :test #'string=)

  (defun spv-lane-type (kind)
    "the SPIR-V vector type of lane KIND"
    (ecase kind (:u32 'isa.spirv::v4i32) (:f32 'isa.spirv::v4f32) (:bool 'isa.spirv::v4bool)))

  (defparameter *spv-float-rules*
    `((precision (w n x) (isa.spirv::spv-ulp w n x) x)
      (inherited (w x) (isa.spirv::spv-inexact w x) x)
      ;; a guard whose result is the operation's own (x / 0, 1 / sqrt(0))
      (same-result (c x) (if c x x) x)
      (square-root (x) (if (and (= (fsign :f32 x) 1) (not (fzero-p :f32 x))) (fdefault-nan :f32) (fsqrt :f32 :rne x))
       (fsqrt :f32 :rne x)))
    "(name vars pattern replacement): the SPIR-V float semantics under a
     module's float environment (denormals and NaNs preserved) in the
     spelling of the plain primitive; each is an IEEE identity (checked by
     tests/isel/rsxspv.lisp)")

  (defun apply-float-rules (x)
    (let ((x (if (and (consp x) (not (eq (car x) 'quote))) (mapcar #'apply-float-rules x) x)))
      (dolist (r *spv-float-rules* x)
        (destructuring-bind (name vars pattern replacement) r
          (declare (ignore name))
          (let ((b (unify pattern x vars nil)))
            (unless (eq b :fail)
              (return (apply-float-rules (sublis b replacement)))))))))

  (defun spv-float-body (op rtype ops fenv)
    "-> params and the lane body of SPIR-V operation OP, under the float
     environment FENV, as the matcher sees it: *SPV-FLOAT-RULES* applied,
     float constants as their bits"
    (let* ((l (isa.spirv:spv-sem-lambda op rtype :ops ops :fenv fenv))
           (l (canon (apply-float-rules l))))
      (multiple-value-bind (params body) (lane-lambda (car (last (cddr l))))
        (and params (values params (float-literals body))))))

  (defun spv-tile (op rkind okinds &key fenv (ops (mapcar #'spv-lane-type okinds)))
    "the tile of SPIR-V operation OP with result lane RKIND and operand
     lanes OKINDS (nil: as many RKIND lanes as its lane body takes; OPS: the
     operand types its semantics is instantiated with, nil for the result's;
     FENV: the float environment, for a float operation), or nil when its
     lane body is not one form or, for a float operation, is undefined"
    (multiple-value-bind (params body)
        (if fenv
            (spv-float-body op (spv-lane-type rkind) ops fenv)
            (lane-lambda (car (last (cddr (canon (isa.spirv:spv-sem-lambda op (spv-lane-type rkind) :ops ops)))))))
      (and params (not (and fenv (mentions-p body '(undefined undefined-behavior))))
           (list :op op :rkind rkind :params params
                 :okinds (or okinds (mapcar (constantly rkind) params)) :body body))))

  (defun spirv-int-ops ()
    "(name . lambda) of the SPIR-V operations with integer lane semantics on
     a uvec4, one type for operands and result, sorted by name"
    (let ((r nil))
      (dolist (i isa.spirv::*spv-inst-list*)
        (let ((sem (isa.spirv::spvi-sem i)))
          (when (and sem (null (isa.spirv::spvi-set i))
                     (assoc :int (isa.spirv::spvs-clauses sem))
                     (null (isa.spirv::spvs-expander sem))
                     ;; comparisons yield bool vectors, not a uvec4
                     (not (search "Relational" (isa.spirv::spvi-class i)))
                     ;; one type for operands and result (conversions need two)
                     (not (eq (third (assoc :int (isa.spirv::spvs-clauses sem))) :require))
                     (not (mentions-p (isa.spirv::spvs-clauses sem)
                                      (list (find-symbol "SPV-MEMBERS" :isa.spirv))))
                     (every (lambda (p) (and (not (isa.spirv::spv-literal-kind-p (second p)))
                                             (not (eq (third p) :rest))))
                            (isa.spirv::spvs-params sem)))
            (push (cons (isa.spirv::spvi-name i)
                        (canon (isa.spirv:spv-sem-lambda (isa.spirv::spvi-name i) 'isa.spirv::v4i32)))
                  r))))
      (sort r #'string< :key #'car)))

  (defvar *spv-int-tiles* nil)

  (defun spv-int-tiles ()
    "integer operations on uvec4, comparisons to bvec4, selects and logical
     operations on bvec4"
    (or *spv-int-tiles*
        (setq *spv-int-tiles*
              (remove nil
                      (append
                       (mapcar (lambda (o)
                                 (multiple-value-bind (params body) (lane-lambda (car (last (cddr (cdr o)))))
                                   (and params (list :op (car o) :rkind :u32 :params params
                                                     :okinds (mapcar (constantly :u32) params) :body body))))
                               (spirv-int-ops))
                       (mapcar (lambda (op) (spv-tile op :bool '(:u32 :u32)))
                               '("OpIEqual" "OpINotEqual" "OpUGreaterThan" "OpUGreaterThanEqual"
                                 "OpULessThan" "OpULessThanEqual" "OpSGreaterThan" "OpSGreaterThanEqual"
                                 "OpSLessThan" "OpSLessThanEqual"))
                       (list (spv-tile "OpSelect" :u32 '(:bool :u32 :u32))
                             (spv-tile "OpLogicalNot" :bool '(:bool) :ops nil)
                             (spv-tile "OpLogicalAnd" :bool '(:bool :bool) :ops nil)
                             (spv-tile "OpLogicalOr" :bool '(:bool :bool) :ops nil)))))))

  (defvar *spv-float-tiles* nil "((fenv . tiles) ...)")

  (defun spv-float-tiles (fenv)
    "float operations on vec4, ordered comparisons to bvec4, the select,
     under the float environment FENV"
    (or (cdr (assoc fenv *spv-float-tiles* :test #'equal))
        (let ((tiles (remove nil
                             (append
                              (mapcar (lambda (op) (spv-tile op :f32 '(:f32 :f32) :fenv fenv))
                                      '("OpFAdd" "OpFSub" "OpFMul" "OpFDiv" (glsl "Pow")))
                              (mapcar (lambda (op) (spv-tile op :f32 '(:f32) :fenv fenv))
                                      '("OpFNegate" (glsl "FAbs") (glsl "Floor") (glsl "Sqrt") (glsl "InverseSqrt")
                                        (glsl "Exp2") (glsl "Log2") (glsl "Sin") (glsl "Cos")))
                              (mapcar (lambda (op) (spv-tile op :bool '(:f32 :f32) :fenv fenv))
                                      '("OpFOrdEqual" "OpFOrdNotEqual" "OpFUnordNotEqual" "OpFOrdLessThan"
                                        "OpFOrdGreaterThan" "OpFOrdLessThanEqual" "OpFOrdGreaterThanEqual"))
                              (list (spv-tile "OpSelect" :f32 '(:bool :f32 :f32) :fenv fenv))))))
          (push (cons fenv tiles) *spv-float-tiles*)
          tiles)))

  (defun spv-tile-cost (op kind)
    "the build-time GPU cost model (docs/cost.md), in cost units, of SPIR-V
     operation OP with result lane KIND; an operation the model cannot run
     is priced out"
    (let ((f (find-symbol "SPV-OP-COST-UNITS" :isa.spirv)))
      (if (and f (fboundp f))
          (or (funcall f op (spv-lane-type kind)) 1000000)
          1)))

  (defun spv-operand-value (kind x)
    "operand X as a tile sees it, for an operand of lane KIND (PLAN-EXPR's
     OPERAND): a 32-bit lane its 32 bits, a boolean lane its 0 or 1"
    (if (member kind '(:u32 :f32)) `(wrap 32 ,x) x))

  (defun spv-float-leaf-p (expr kind leaves)
    "a free operand of a float lane: a lane variable or a constant's bits"
    (and (eq kind :f32) (or (member expr leaves) (integerp expr))))

  (defun spv-emit-step (step type-of)
    "the form writing one SSA step (%n op args...) of a plan in the SPIR-V
     module of SH (a shade builder), its result type (TYPE-OF op)"
    (destructuring-bind (var op &rest args) step
      (declare (ignore var))
      (let ((type (funcall type-of op)))
        (if (consp op)
            `(isa.spirv::sps-glsl sh ,(intern (string-upcase (second op)) :isel) ,type ,@args)
            `(isa.spirv:spv-op (isa.spirv::sps-m sh) ,(intern (string-upcase op) :isa.spirv) ,type :new ,@args)))))

  ;; the host tables (tile.lisp): the integer set, and the float set under a
  ;; module's float environment
  (define-isel-host :spv-int
    :tiles spv-int-tiles :cost spv-tile-cost :operand spv-operand-value :emitter spv-emit-step)

  (defun spv-float-host (fenv)
    "the host table of the float tiles under the float environment FENV"
    (list :tiles (lambda () (spv-float-tiles fenv)) :leaf-p #'spv-float-leaf-p :cost #'spv-tile-cost
          :operand #'spv-operand-value :emitter #'spv-emit-step)))
