;;;; rsxspv.lisp - RSX programs -> SPIR-V: each RSX shader operation covered by SPIR-V operations, as emitters.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The pair front-end of the RSX's vertex and fragment programs
;;;; (src/isa/rsx/vp.lisp, fp.lisp) as a guest and SPIR-V (src/isa/spirv)
;;;; as a host, over the generic matcher (match.lisp, tile.lisp), as
;;;; spuspv.lisp is for the SPU. Both sides are written in the vocabulary of
;;;; src/core/shade.lisp: a vec4 is a v128 of four f32 lanes, and lane-wise
;;;; float operations are VMAPs (FMAP) on both sides.
;;;;
;;;; At build time, for every RSX operation whose semantics is a result
;;;; written from a lane map of its sources,
;;;;   (vp-vec-write (fmap (a b) (* a b) (vp-src 0) (vp-src 1)))
;;;; the lane body is covered by tiles: SPIR-V operations on v4f32 (a lane
;;;; kind :f32) and v4bool (:bool), instantiated from their DEFSPV semantics,
;;;; priced by the GPU cost model. The cheapest cover becomes a branch of a
;;;; generated emitter (DEFINE-RSXSPV-EMITTERS): C, after ctil, that writes
;;;; those SPIR-V instructions for one decoded instruction at run time.
;;;; Leaves are the sources (and their x components splatted) and float
;;;; constants (splatted constant vectors).
;;;;
;;;; Both sides are written with the same IEEE primitives on lane bits
;;;; (src/core/float.lisp: (fmul :f32 :rne a b) on either side), so a lane
;;;; body matches as it is; float constants (FCONST) are their bits. On the
;;;; SPIR-V side, under the float environment the module declares
;;;; (*RSXSPV-FENV*: denormals and NaNs preserved), the guards that spell
;;;; IEEE behaviour out are the behaviour of the primitive itself: x / 0 is
;;;; FDIV's signed infinity (or NaN), the square root of a negative number
;;;; FSQRT's NaN (*RSXSPV-TILE-RULES*, checked by tests/isel/rsxspv.lisp).
;;;; Pair policy (docs/shade.md): the precision Vulkan allows an operation
;;;; (spv-ulp, spv-inexact: division within 2.5 ULP, transcendentals) is
;;;; accepted for the RSX's, which is itself not exact; the GPU tests compare
;;;; within a tolerance. An undefined host result still never matches (FMin,
;;;; Pow: NaN or negative operands), so those are covered by compares and
;;;; selects, or by the operations the RSX computes them with.
;;;;
;;;; What no tile set covers is written by hand in rsxspvt.lisp, which also
;;;; holds the run-time translator (operands, writeback, control flow, the
;;;; stage interface), and is listed in docs/shade.md.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(rsxspv-plans print-rsxspv-plans *rsxspv-tile-rules* rsxspv-tile-body rsxspv-normalise))

  (pushnew "SPV-VMAP" *vocabulary-macros* :test #'string=)
  (dolist (m '("VP-SRC" "VP-SRCX" "FP-SRC" "FP-SRCX" "VP-VEC-WRITE" "VP-SCA-WRITE" "FP-WRITE"))
    (pushnew m *vocabulary-macros* :test #'string=))

  (defparameter *rsxspv-fenv* '(:denorm :preserve :nan :preserve)
    "the float environment the translated modules are matched under")

  ;; ---- normalisation ------------------------------------------------------------------------------

  (defun expand-fmap (form)
    "FMAP forms (core vocabulary written for people) as the VMAP they are"
    (cond ((atom form) form)
          ((eq (car form) 'quote) form)
          ((eq (car form) 'fmap) (expand-fmap (macroexpand-1 form)))
          (t (mapcar #'expand-fmap form))))

  (defun float-literals (x)
    "float constants (FCONST) as their bits"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          ((eq (car x) 'fconst) (macroexpand-1 x))
          (t (mapcar #'float-literals x))))

  (defun rsxspv-normalise (body)
    "a lane body (either side) in the one spelling the matcher compares"
    (float-literals body))

  ;; ---- the SPIR-V side: IEEE identities that drop guards (applied before CANON) ------------------

  (defparameter *rsxspv-tile-rules*
    `((precision (w n x) (isa.spirv::spv-ulp w n x) x)
      (inherited (w x) (isa.spirv::spv-inexact w x) x)
      ;; a guard whose result is the operation's own (x / 0, 1 / sqrt(0))
      (same-result (c x) (if c x x) x)
      (square-root (x) (if (and (= (fsign :f32 x) 1) (not (fzero-p :f32 x))) (fdefault-nan :f32) (fsqrt :f32 :rne x))
       (fsqrt :f32 :rne x)))
    "(name vars pattern replacement): the SPIR-V float semantics under
     *RSXSPV-FENV* in the spelling of the plain primitive; each is an IEEE
     identity (checked by tests/isel/rsxspv.lisp)")

  (defun apply-tile-rules (x)
    (let ((x (if (and (consp x) (not (eq (car x) 'quote))) (mapcar #'apply-tile-rules x) x)))
      (dolist (r *rsxspv-tile-rules* x)
        (destructuring-bind (name vars pattern replacement) r
          (declare (ignore name))
          (let ((b (unify pattern x vars nil)))
            (unless (eq b :fail)
              (return (apply-tile-rules (sublis b replacement)))))))))

  (defun rsxspv-tile-body (op rtype ops)
    "-> params and the lane body of SPIR-V operation OP as the matcher sees it"
    (let* ((l (isa.spirv:spv-sem-lambda op rtype :ops ops :fenv *rsxspv-fenv*))
           (l (canon (apply-tile-rules l))))
      (multiple-value-bind (params body) (lane-lambda (car (last (cddr l))))
        (and params (values params (rsxspv-normalise body))))))

  (defun rsxspv-tile (op rkind okinds)
    (flet ((ty (k) (if (eq k :bool) 'isa.spirv::v4bool 'isa.spirv::v4f32)))
      (multiple-value-bind (params body) (rsxspv-tile-body op (ty rkind) (mapcar #'ty okinds))
        (and params (not (mentions-p body '(isa.spirv::spv-undef isa.spirv::spv-ub)))
             (list :op op :rkind rkind :params params :okinds okinds :body body)))))

  (defvar *rsxspv-tiles* nil)

  (defun rsxspv-tiles ()
    "float operations on v4f32, ordered comparisons to v4bool, the select"
    (or *rsxspv-tiles*
        (setq *rsxspv-tiles*
              (remove nil
                      (append
                       (mapcar (lambda (op) (rsxspv-tile op :f32 '(:f32 :f32)))
                               '("OpFAdd" "OpFSub" "OpFMul" "OpFDiv" (glsl "Pow")))
                       (mapcar (lambda (op) (rsxspv-tile op :f32 '(:f32)))
                               '("OpFNegate" (glsl "FAbs") (glsl "Floor") (glsl "Sqrt") (glsl "InverseSqrt")
                                 (glsl "Exp2") (glsl "Log2") (glsl "Sin") (glsl "Cos")))
                       (mapcar (lambda (op) (rsxspv-tile op :bool '(:f32 :f32)))
                               '("OpFOrdEqual" "OpFOrdNotEqual" "OpFUnordNotEqual" "OpFOrdLessThan"
                                 "OpFOrdGreaterThan" "OpFOrdLessThanEqual" "OpFOrdGreaterThanEqual"))
                       (list (rsxspv-tile "OpSelect" :f32 '(:bool :f32 :f32))))))))

  (defun rsxspv-tile-cost (op kind)
    (let ((f (find-symbol "SPV-OP-COST-UNITS" :isa.spirv)))
      (if (and f (fboundp f))
          (or (funcall f op (if (eq kind :bool) 'isa.spirv::v4bool 'isa.spirv::v4f32)) 1000000)
          1)))

  ;; ---- the guest side -----------------------------------------------------------------------------

  (defparameter *rsxspv-isas* '(isa.rsx::rsx-vpv isa.rsx::rsx-vps isa.rsx::rsx-fp))

  (defun source-leaf-p (x)
    (and (consp x) (member (symbol-name (car x)) '("VP-SRC" "VP-SRCX" "FP-SRC" "FP-SRCX") :test #'string=)))

  (defun rsxspv-lane-map (insn)
    "-> lane params, the normalised lane body, the source forms; or nil when
     the semantics is not a result written from a lane map of sources"
    (let* ((body (insn-body insn)) (form (and (= (length body) 1) (car body))))
      (when (and (consp form) (member (symbol-name (car form)) '("VP-VEC-WRITE" "VP-SCA-WRITE" "FP-WRITE")
                                      :test #'string=))
        (let ((v (canon (expand-fmap (second form)))))
          (let ((parts (vmap-parts v)))
            (when (and parts (= (first parts) 32) (every #'source-leaf-p (fourth parts)))
              (values (second parts) (rsxspv-normalise (third parts)) (fourth parts))))))))

  (defun rsxspv-leaf-p (expr kind leaves)
    (and (eq kind :f32) (or (member expr leaves) (integerp expr))))

  (defun rsxspv-plans ()
    "for each RSX shader operation: (isa name cost ssa sources) with the SSA
     plan over lane leaves (sources, integer constants), or cost nil"
    (let ((*tile-source* #'rsxspv-tiles) (*tile-cost* #'rsxspv-tile-cost) (*leaf-p* #'rsxspv-leaf-p)
          (*leaf-cost* nil) (*alternatives* nil) (*bind-target* nil) (*uwidth-leaf* nil) (out nil))
      (dolist (isa *rsxspv-isas*)
        (dolist (insn (isa-insn-list isa))
          (multiple-value-bind (params body sources) (rsxspv-lane-map insn)
            (if params
                (multiple-value-bind (cost plan)
                    (cover (explicit-conditions body) :f32 params (make-hash-table :test 'equal))
                  (push (list isa (insn-name insn) cost
                              (and cost (if (eq (car plan) :leaf) (list (list :leaf (second plan))) (plan-ssa plan)))
                              (mapcar #'cons params sources))
                        out))
                (push (list isa (insn-name insn) nil nil nil) out)))))
      (nreverse out)))

  (defun print-rsxspv-plans ()
    (let ((ps (rsxspv-plans)) (*print-pretty* nil))
      (dolist (p ps)
        (when (third p)
          (format t "~(~A ~A~) [~D]~{ ~S~}~%" (first p) (second p) (third p)
                  (sublis (mapcar (lambda (s) (cons (car s) (list* (intern (string-downcase (symbol-name (car (cdr s)))) :keyword)
                                                                  (cddr s))))
                                  (fifth p))
                          (fourth p)))))
      (dolist (isa *rsxspv-isas*)
        (let ((mine (remove isa ps :key #'first :test-not #'eq)))
          (format t "~(~A~): ~D operations, ~D covered by SPIR-V operations; by hand:~{ ~(~A~)~}~%"
                  isa (length mine) (count-if #'third mine)
                  (mapcar #'second (remove-if #'third mine))))))))

;;; ---- the generated emitters ------------------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun ssa-emit-form (step type-of)
    "the form writing one SSA step (%n op args...) in the SPIR-V module of SH"
    (destructuring-bind (var op &rest args) step
      (declare (ignore var))
      (let ((type (funcall type-of op)))
        (if (consp op)
            `(isa.spirv::sps-glsl sh ,(intern (string-upcase (second op)) :isel) ,type ,@args)
            `(isa.spirv:spv-op (isa.spirv::sps-m sh) ,(intern (string-upcase op) :isa.spirv) ,type :new ,@args)))))

  (defun rsxspv-case-body (ssa sources)
    "the emitter branch: the source and constant leaves bound, the SSA steps, the last value"
    (let* ((leaf-vars nil)
           (ssa (if (eq (car (first ssa)) :leaf)
                    (let ((x (second (first ssa)))) (return-from rsxspv-case-body (leaf-form x sources)))
                    ssa)))
      (declare (ignore leaf-vars))
      (labels ((arg (a) (if (and (symbolp a) (char= (char (symbol-name a) 0) #\%)) a (leaf-form a sources))))
        `(let* (,@(mapcar (lambda (step)
                            (list (first step)
                                  (ssa-emit-form (list* (first step) (second step) (mapcar #'arg (cddr step)))
                                                 (lambda (op)
                                                   (if (and (stringp op) (search "OpF" op) (search "rd" op))
                                                       '(isa.spirv::sps-t-v4bool sh)
                                                       '(isa.spirv::sps-t-v4f32 sh))))))
                          ssa))
           ,(first (car (last ssa)))))))

  (defun leaf-form (x sources)
    "a plan leaf at run time: a source id (or its x splatted), a constant vector"
    (if (integerp x)
        `(isa.spirv::sps-const sh 1 ,x)
        (let* ((src (cdr (assoc x sources))) (name (symbol-name (car src))) (k (second src)))
          (if (or (string= name "VP-SRCX") (string= name "FP-SRCX"))
              `(isa.spirv::sps-swizzle sh ,(nth k '(s0 s1 s2)) 0)
              (nth k '(s0 s1 s2)))))))

;; (define-rsxspv-emitters): for each ISA of the pair, (RSXSPV-PLAN-<ISA> sh
;; index s0 s1 s2) -> the id of the result of instruction INDEX (its decoder's
;; number) on the source ids, or 0 when it has no plan; and
;; (RSXSPV-USES-<ISA> index) -> a mask of the sources its semantics reads.
(defmacro define-rsxspv-emitters ()
  (let ((plans (rsxspv-plans)) (forms nil))
    (dolist (isa *rsxspv-isas*)
      (let ((fn (intern (format nil "RSXSPV-PLAN-~A" (symbol-name isa)) :isel))
            (uses (intern (format nil "RSXSPV-USES-~A" (symbol-name isa)) :isel))
            (cases nil) (use-cases nil))
        (dolist (insn (isa-insn-list isa))
          (let ((p (find-if (lambda (p) (and (eq (first p) isa) (eq (second p) (insn-name insn)))) plans))
                (mask 0))
            (labels ((walk (x)
                       (when (consp x)
                         (if (and (symbolp (car x))
                                  (member (symbol-name (car x)) '("VP-SRC" "VP-SRCX" "FP-SRC" "FP-SRCX") :test #'string=))
                             (setq mask (logior mask (ash 1 (second x))))
                             (mapc #'walk x)))))
              (walk (insn-body insn)))
            (push `(,(insn-index insn) ,mask) use-cases)
            (when (third p)
              (push `(,(insn-index insn) ,(rsxspv-case-body (fourth p) (fifth p))) cases))))
        (push `(defun ,fn (sh index s0 s1 s2)
                 ,(format nil "the matched SPIR-V of ~(~A~) instruction INDEX on the source ids -> the result id, 0 for none" isa)
                 (declare (type isa.spirv::spv-shader sh) (type s32 index) (type u32 s0 s1 s2) (ignorable sh s0 s1 s2))
                 (case index ,@(reverse cases) (otherwise 0)))
              forms)
        (push `(defun ,uses (index)
                 ,(format nil "the sources ~(~A~) instruction INDEX reads (bit k: source k)" isa)
                 (declare (type s32 index))
                 (case index ,@(reverse use-cases) (otherwise 0)))
              forms)))
    `(progn ,@(reverse forms))))

(define-rsxspv-emitters)
