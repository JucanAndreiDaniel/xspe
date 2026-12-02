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
;;;; the lane body (guest.lisp's LANE-MAP) is covered by the SPIR-V host
;;;; layer's float tiles (spv.lisp): operations on v4f32 (a lane kind :f32)
;;;; and v4bool (:bool), priced by the GPU cost model. The cheapest cover becomes a branch of a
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
;;;; FSQRT's NaN (spv.lisp's *SPV-FLOAT-RULES*, checked by tests/isel/rsxspv.lisp).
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
  (export '(rsxspv-plans print-rsxspv-plans *rsxspv-fenv* rsxspv-tiles))

  (dolist (m '("VP-SRC" "VP-SRCX" "FP-SRC" "FP-SRCX" "VP-VEC-WRITE" "VP-SCA-WRITE" "FP-WRITE"))
    (pushnew m *vocabulary-macros* :test #'string=))

  (defparameter *rsxspv-fenv* '(:denorm :preserve :nan :preserve)
    "the float environment the translated modules are matched under")

  (defun expand-fmap (form)
    "FMAP forms (core vocabulary written for people) as the VMAP they are"
    (cond ((atom form) form)
          ((eq (car form) 'quote) form)
          ((eq (car form) 'fmap) (expand-fmap (macroexpand-1 form)))
          (t (mapcar #'expand-fmap form))))

  (defun rsxspv-tiles ()
    "the SPIR-V host layer's float tiles (spv.lisp) under *RSXSPV-FENV*"
    (spv-float-tiles *rsxspv-fenv*))

  ;; ---- the guest side -----------------------------------------------------------------------------

  (defparameter *rsxspv-isas* '(isa.rsx::rsx-vpv isa.rsx::rsx-vps isa.rsx::rsx-fp))

  (defun source-leaf-p (x)
    (and (consp x) (member (symbol-name (car x)) '("VP-SRC" "VP-SRCX" "FP-SRC" "FP-SRCX") :test #'string=)))

  (defun rsxspv-flat (form)
    "FORM with its LET and LET* bindings put in place and its COND as IFs, as a cover reads it"
    (cond ((atom form) form)
          ((eq (car form) 'quote) form)
          ((member (car form) '(let let*))
           (let ((body (car (last form))) (env nil))
             (dolist (b (second form))
               (push (cons (first b) (rsxspv-flat (if (eq (car form) 'let*) (sublis env (second b)) (second b))))
                     env))
             (rsxspv-flat (sublis env body))))
          ((eq (car form) 'cond)
           (let ((clauses (rest form)))
             (cond ((null clauses) (error "rsxspv: a COND with no clause that always holds"))
                   ((eq (first (first clauses)) t) (rsxspv-flat (second (first clauses))))
                   (t `(if ,(rsxspv-flat (first (first clauses))) ,(rsxspv-flat (second (first clauses)))
                           ,(rsxspv-flat (cons 'cond (rest clauses))))))))
          (t (mapcar #'rsxspv-flat form))))

  (defun rsxspv-lane-map (insn)
    "-> lane params, the lane body, the source forms (LANE-MAP of its one
     write, its LET and COND as a cover reads them); a constant written to
     every component (VEC4-SPLAT of a constant) is a lane body of no source;
     or nil when the semantics is not a result written from a lane map of
     sources"
    (let ((v (lane-write (insn-body insn) '("VP-VEC-WRITE" "VP-SCA-WRITE" "FP-WRITE"))))
      (cond ((null v) nil)
            ((and (consp v) (string= (symbol-name (car v)) "VEC4-SPLAT")
                  (or (integerp (second v)) (and (consp (second v)) (eq (car (second v)) 'fconst))))
             (values '(constant) (if (integerp (second v)) (second v) (f32-bits (float (third (second v)) 1.0))) '(nil)))
            (t (multiple-value-bind (params body sources)
                   (lane-map (canon (expand-fmap v)) (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))
                             :operand-p #'source-leaf-p)
                 (and params (values params (rsxspv-flat body) sources)))))))

  (defun plan-ssa-shared (plan)
    "PLAN as SSA (PLAN-SSA's form), a step that appears again in the plan its first variable"
    (let ((out nil) (n 0) (seen nil))
      (labels ((emit (p)
                 (cond ((eq (car p) :leaf) (second p))
                       ((cdr (assoc p seen :test #'equal)))
                       (t (let ((args (mapcar #'emit (cddddr p)))
                                (v (intern (format nil "%~D" (incf n)) :isel)))
                            (push (list* v (second p) args) out)
                            (push (cons p v) seen)
                            v)))))
        (emit plan)
        (nreverse out))))

  (defun rsxspv-plans ()
    "for each RSX shader operation: (isa name cost ssa sources) with the SSA
     plan over lane leaves (sources, integer constants), or cost nil
     (LANE-TILINGS on the float tiles)"
    (loop for isa in *rsxspv-isas*
          append (let ((ts (lane-tilings (isa-insn-list isa) #'rsxspv-lane-map (spv-float-host *rsxspv-fenv*) :f32)))
                   (mapcar (lambda (insn)
                             (let ((x (assoc insn ts)))
                               (if x
                                   (destructuring-bind (i cost plan params sources) x
                                     (declare (ignore i))
                                     (list isa (insn-name insn) cost
                                           (and cost (if (eq (car plan) :leaf) (list (list :leaf (second plan))) (plan-ssa-shared plan)))
                                           (mapcar #'cons params sources)))
                                   (list isa (insn-name insn) nil nil nil))))
                           (isa-insn-list isa)))))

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
                                  (funcall (host-entry (spv-float-host *rsxspv-fenv*) :emitter)
                                           (list* (first step) (second step) (mapcar #'arg (cddr step)))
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

;;; ---- the lane functions ---------------------------------------------------------------------------
;;; The translator's lane-wise steps that are no operation of their own (a
;;; source's modifiers, a result's scale and precision: fp.lisp's DEFLANEs)
;;; covered the same way, by the float tiles together with the integer ones
;;; and the bitcasts between their lanes (a lane is the float's bits), and
;;; GLSL Trunc. A parameter but the lane is the instruction's choice, made
;;; when it is translated: a test on those alone is static, and the emitter
;;; branches on it. (RSXSPV-LANE-<NAME> sh x choice...) -> the id of the
;;; v4f32 the lane function gives on the v4f32 X, its steps written once
;;; each.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(rsxspv-lane-tiles rsxspv-lane-plan rsxspv-lane-plan-value rsxspv-lane-uncovered *rsxspv-lanes*))

  (defparameter *rsxspv-lanes* '(isa.rsx::fp-operand-lane isa.rsx::fp-scale-lane isa.rsx::fp-half-if
                                  isa.rsx::fp-result-precision)
    "the lane functions the translator emits (FP-RESULT-LANE as its three steps, each its own
     emitter: one emitter of all their choices together would repeat the steps under each)")

  (defvar *rsxspv-lane-tiles* nil)

  (defun rsxspv-lane-tiles ()
    "the float tiles under *RSXSPV-FENV*, the integer tiles, GLSL Trunc, and the bitcasts between a
     float lane and its bits"
    (or *rsxspv-lane-tiles*
        (setq *rsxspv-lane-tiles*
              (append (spv-float-tiles *rsxspv-fenv*) (spv-int-tiles)
                      (remove nil (list (spv-tile '(glsl "Trunc") :f32 '(:f32) :fenv *rsxspv-fenv*)))
                      (list (list :op "OpBitcast" :rkind :u32 :params '(b) :okinds '(:f32) :body 'b)
                            (list :op "OpBitcast" :rkind :f32 :params '(b) :okinds '(:u32) :body 'b))))))

  (defun rsxspv-lane-leaf-p (expr kind leaves)
    "a lane variable as the float it is, a constant as either kind"
    (or (and (eq kind :f32) (member expr leaves)) (and (member kind '(:f32 :u32)) (integerp expr))))

  (defun rsxspv-lane-body (name)
    "-> the parameters and the body of lane function NAME, the lane functions it calls inlined and
     float constants as their bits"
    (let ((entry (or (assoc name *shade-lanes*) (error "rsxspv: ~S is no lane function (DEFLANE)" name))))
      (labels ((walk (x)
                 (cond ((atom x) x)
                       ((eq (car x) 'quote) x)
                       ((eq (car x) 'fconst) (f32-bits (float (third x) 1.0)))
                       ((assoc (car x) *shade-lanes*)
                        (destructuring-bind (params body) (rest (assoc (car x) *shade-lanes*))
                          (walk (sublis (mapcar #'cons params (mapcar #'walk (rest x))) body))))
                       (t (mapcar #'walk x)))))
        (values (second entry) (walk (third entry))))))

  (defun rsxspv-lane-plan (name)
    "-> cost and plan of lane function NAME: its body covered as a v4f32 lane, its first parameter
     the lane, the others static"
    (multiple-value-bind (params body) (rsxspv-lane-body name)
      (let ((lane (list (first params))))
        (with-isel-host ((list :tiles #'rsxspv-lane-tiles :leaf-p #'rsxspv-lane-leaf-p :cost #'spv-tile-cost
                               :operand #'spv-operand-value :emitter #'spv-emit-step))
          (let ((*alternatives* nil) (*uwidth-leaf* nil) (*cover-retry-cycles* t)
                (*static-p* (lambda (test) (not (mentions-p test lane)))))
            (cover (explicit-conditions (canon body)) :f32 lane (make-hash-table :test 'equal)))))))

  (defun rsxspv-lane-uncovered (plan &optional path)
    "the static tests on the way to the first choice of PLAN with no cover, or nil"
    (cond ((null plan) (or (reverse path) '(t)))
          ((eq (car plan) :leaf) nil)
          ((eq (car plan) :static) (or (rsxspv-lane-uncovered (third plan) (cons (second plan) path))
                                       (rsxspv-lane-uncovered (fourth plan) (cons (list 'not (second plan)) path))))
          (t (some (lambda (p) (rsxspv-lane-uncovered p path)) (cddddr plan)))))

  (defun rsxspv-lane-plan-value (plan bindings)
    "PLAN's value on BINDINGS ((variable value) ...): each step the body of its tile (the tiles'
     bodies are the SPIR-V semantics: isel_rsxspv), a static test evaluated"
    (labels ((value (p)
               (case (car p)
                 (:leaf (let ((x (second p))) (if (integerp x) x (second (assoc x bindings)))))
                 (:static (if (eval `(let ,bindings (declare (ignorable ,@(mapcar #'first bindings))) ,(second p)))
                              (value (third p))
                              (value (fourth p))))
                 (t (let ((op (second p)) (kind (third p)) (okinds (fourth p)) (subs (cddddr p)))
                      (let ((tile (find-if (lambda (tl) (and (equal (getf tl :op) op) (eq (getf tl :rkind) kind)
                                                             (equal (getf tl :okinds) okinds)))
                                           (rsxspv-lane-tiles))))
                        (eval `(let ,(mapcar (lambda (v s) (list v (value s))) (getf tile :params) subs)
                                 (declare (ignorable ,@(getf tile :params)))
                                 ,(getf tile :body)))))))))
      (value plan)))

  (defun rsxspv-lane-type (kind)
    (ecase kind (:f32 '(isa.spirv::sps-t-v4f32 sh)) (:u32 '(isa.spirv::sps-t-v4i32 sh))
      (:bool '(isa.spirv::sps-t-v4bool sh))))

  (defun rsxspv-lane-form (plan lane &optional (kind :f32))
    "the form that writes PLAN's steps (its result a lane of KIND) into the module of SH, each step
     once (a step that appears again is its first id), a static choice an IF -> the result's id"
    (let ((done nil) (bindings nil) (n 0))
      (labels ((emit (p kind)
                 (or (cdr (assoc (cons p kind) done :test #'equal))
                     (let ((form
                             (case (car p)
                               (:leaf (let ((x (second p)))
                                        (cond ((eq x lane) x)
                                              ((eq kind :f32) `(isa.spirv::sps-const sh 1 ,x))
                                              ((eq kind :u32) `(isa.spirv::sps-iconst4 sh ,x))
                                              (t (error "rsxspv: a ~S constant leaf ~S" kind x)))))
                               (:static `(if ,(second p) ,(rsxspv-lane-form (third p) lane kind)
                                             ,(rsxspv-lane-form (fourth p) lane kind)))
                               (t (let ((op (second p)) (rkind (third p)) (okinds (fourth p)) (subs (cddddr p)))
                                    (let ((args (mapcar #'emit subs okinds)) (type (rsxspv-lane-type rkind)))
                                      (if (consp op)
                                          `(isa.spirv::sps-glsl sh ,(intern (string-upcase (second op)) :isel) ,type ,@args)
                                          `(isa.spirv:spv-op (isa.spirv::sps-m sh) ,(intern (string-upcase op) :isa.spirv)
                                                             ,type :new ,@args))))))))
                       (if (atom form)
                           form
                           (let ((v (intern (format nil "%~D" (incf n)) :isel)))
                             (push (list v form) bindings)
                             (push (cons (cons p kind) v) done)
                             v))))))
        (let ((result (emit plan kind)))
          (if bindings `(let* ,(reverse bindings) ,result) result))))))

;; (define-rsxspv-lanes): (RSXSPV-LANE-<NAME> sh x choice...) for each of *RSXSPV-LANES*
(defmacro define-rsxspv-lanes ()
  `(progn
     ,@(mapcar (lambda (name)
                 (multiple-value-bind (params body) (rsxspv-lane-body name)
                   (declare (ignore body))
                   (multiple-value-bind (cost plan) (rsxspv-lane-plan name)
                     (unless cost (error "rsxspv: no cover of lane function ~S" name))
                     (let ((miss (rsxspv-lane-uncovered plan)))
                       (when miss (error "rsxspv: lane function ~S has no cover where ~S" name miss)))
                     `(defun ,(intern (format nil "RSXSPV-LANE-~A" (symbol-name name)) :isel) (sh ,@params)
                        ,(format nil "~(~A~) on the v4f32 ~(~A~), as matched (cost ~D)" name (first params) cost)
                        (declare (type isa.spirv::spv-shader sh) (type u32 ,(first params)) (type u8 ,@(rest params))
                                 (ignorable ,@(rest params)))
                        (ldb (byte 32 0) ,(rsxspv-lane-form plan (first params)))))))
               *rsxspv-lanes*)))

(define-rsxspv-lanes)

;;; ---- the vector functions ---------------------------------------------------------------------------
;;; The translator's steps on whole vectors (shade.lisp's DEFVECs: a source's
;;; swizzle and modifiers, a result's masked and conditional write) covered
;;; with a vec4 kind: a vector stays a v4f32 id, its operations the SPIR-V
;;; ones on whole vectors, each priced by the cost model:
;;;   (vec4-swizzle v sel)                       OpVectorShuffle v v, SEL's four components
;;;   (vec4-merge old new mask)                  OpVectorShuffle old new, MASK's lanes from NEW
;;;   (vec4-merge old new (logand mask (shade-cond-mask cc sel a b c)))
;;;       the conditional lanes an OpSelect on the v4bool of SHADE-COND-LANE (a :bool lane cover on
;;;       cc swizzled), merged into OLD under MASK
;;;   (vmap 32 (lambda (x) body) v)              BODY covered as a lane (the lane functions inlined)
;;; and IF over the choices alone, a branch of the emitter. A selector or a mask is the
;;; instruction's choice too: the emitter computes the literals from it. tests/isel/rsxspvvec.lisp
;;; checks the vector operations against SPIR-V's own semantics (every selector, every mask) and
;;; each cover against its DEFVEC. (RSXSPV-VEC-<NAME> sh vec... choice...) -> the v4f32 id.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(rsxspv-vec-plan rsxspv-vec-value *rsxspv-vecs*))

  (defparameter *rsxspv-vecs* '(isa.rsx::vp-operand-value isa.rsx::fp-operand-value core::shade-write-merge)
    "the vector functions the translator emits")

  (defun rsxspv-inline-lanes (x)
    "X with the lane functions it calls inlined and float constants as their bits"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          ((eq (car x) 'fconst) (f32-bits (float (third x) 1.0)))
          ((assoc (car x) *shade-lanes*)
           (destructuring-bind (params body) (rest (assoc (car x) *shade-lanes*))
             (rsxspv-inline-lanes (sublis (mapcar #'cons params (mapcar #'rsxspv-inline-lanes (rest x))) body))))
          (t (mapcar #'rsxspv-inline-lanes x))))

  (defun rsxspv-lane-cover (lane body kind)
    "-> cost and plan of BODY as a lane of KIND on the lane variable LANE, the other variables static"
    (with-isel-host ((list :tiles #'rsxspv-lane-tiles :leaf-p #'rsxspv-lane-leaf-p :cost #'spv-tile-cost
                           :operand #'spv-operand-value :emitter #'spv-emit-step))
      (let ((*alternatives* nil) (*uwidth-leaf* nil) (*cover-retry-cycles* t)
            (*static-p* (lambda (test) (not (mentions-p test (list lane))))))
        (cover (explicit-conditions (canon (rsxspv-inline-lanes body))) kind (list lane) (make-hash-table :test 'equal)))))

  (defun rsxspv-vec-cost (op)
    (spv-tile-cost op :f32))

  (defun rsxspv-vec-cover (x vecs)
    "-> cost and plan of the vec4 expression X over the vec4 parameters VECS (the others static), or nil"
    (labels ((fail () (return-from rsxspv-vec-cover (values nil nil)))
             (sub (e) (multiple-value-bind (c p) (rsxspv-vec-cover e vecs) (unless c (fail)) (values c p)))
             (static-p (e) (not (mentions-p e vecs))))
      (cond
        ((member x vecs) (values 0 (list :vleaf x)))
        ((atom x) (fail))
        ((and (eq (car x) 'if) (static-p (second x)))
         (multiple-value-bind (ca pa) (sub (third x))
           (multiple-value-bind (cb pb) (sub (fourth x))
             (values (max ca cb) (list :vstatic (second x) pa pb)))))
        ((eq (car x) 'vec4-swizzle)
         (unless (static-p (third x)) (fail))
         (multiple-value-bind (c p) (sub (second x))
           (values (+ c (rsxspv-vec-cost "OpVectorShuffle")) (list :shuffle p (third x)))))
        ((and (eq (car x) 'vec4-merge) (static-p (fourth x)))
         (multiple-value-bind (ca pa) (sub (second x))
           (multiple-value-bind (cb pb) (sub (third x))
             (values (+ ca cb (rsxspv-vec-cost "OpVectorShuffle")) (list :merge pa pb (fourth x))))))
        ((and (eq (car x) 'vec4-merge) (consp (fourth x)) (eq (car (fourth x)) 'logand)
              (static-p (second (fourth x))) (consp (third (fourth x)))
              (eq (car (third (fourth x))) 'shade-cond-mask))
         (destructuring-bind (cc sel a b c) (rest (third (fourth x)))
           (unless (static-p `(,sel ,a ,b ,c)) (fail))
           (multiple-value-bind (lcost lplan)
               (rsxspv-lane-cover 'f `(shade-cond-lane f (logior ,a (ash ,b 1) (ash ,c 2))) :bool)
             (unless lcost (fail))
             (multiple-value-bind (ca pa) (sub (second x))
               (multiple-value-bind (cb pb) (sub (third x))
                 (multiple-value-bind (cc0 pc) (sub cc)
                   (values (+ ca cb cc0 lcost (* 2 (rsxspv-vec-cost "OpVectorShuffle")) (rsxspv-vec-cost "OpSelect"))
                           (list :merge pa (list :select (list :lanes lplan (list :shuffle pc sel) 'f) pb pa)
                                 (second (fourth x))))))))))
        ((and (eq (car x) 'vmap) (eql (second x) 32) (consp (third x)) (eq (car (third x)) 'lambda)
              (= (length (second (third x))) 1) (= (length x) 4))
         (let ((lane (first (second (third x)))))
           (multiple-value-bind (lcost lplan) (rsxspv-lane-cover lane (third (third x)) :f32)
             (unless lcost (fail))
             (multiple-value-bind (c p) (sub (fourth x))
               (values (+ c lcost) (list :lanes lplan p lane))))))
        (t (fail)))))

  (defun rsxspv-vec-plan (name)
    "-> cost and plan of vector function NAME (DEFVEC), and its parameters"
    (let ((entry (or (assoc name *shade-vecs*) (error "rsxspv: ~S is no vector function (DEFVEC)" name))))
      (destructuring-bind (params body) (rest entry)
        (let ((vecs (mapcar #'first (remove-if-not (lambda (p) (eq (second p) 'vec4)) params))))
          (multiple-value-bind (cost plan) (rsxspv-vec-cover (rsxspv-flat (canon (expand-fmap body))) vecs)
            (values cost plan params))))))

  (defun rsxspv-vec-value (plan bindings)
    "PLAN's value on BINDINGS ((variable value) ...): the vector operations by their meaning, a lane
     plan by its tiles' bodies (RSXSPV-LANE-PLAN-VALUE) lane by lane, a static test evaluated"
    (labels ((ev (form) (eval `(let ,bindings (declare (ignorable ,@(mapcar #'first bindings))) ,form)))
             (value (p)
               (ecase (car p)
                 (:vleaf (second (assoc (second p) bindings)))
                 (:vstatic (if (ev (second p)) (value (third p)) (value (fourth p))))
                 (:shuffle (vec4-swizzle (value (second p)) (ev (third p))))
                 (:merge (vec4-merge (value (second p)) (value (third p)) (ev (fourth p))))
                 (:select (let ((b (value (second p))) (n (value (third p))) (o (value (fourth p))))
                            (vlanes 32 (k) (if (= (lane 32 b k) 1) (lane 32 n k) (lane 32 o k)))))
                 (:lanes (let ((v (value (third p))) (lane (fourth p)))
                           (vlanes 32 (k) (rsxspv-lane-plan-value (second p)
                                                                  (cons (list lane (lane 32 v k)) bindings))))))))
      (value plan)))

  (defun rsxspv-vec-form (plan)
    "the form writing PLAN into the module of SH -> the v4f32 id (a v4bool for a condition's lanes)"
    (ecase (car plan)
      (:vleaf (second plan))
      (:vstatic `(if ,(second plan) ,(rsxspv-vec-form (third plan)) ,(rsxspv-vec-form (fourth plan))))
      (:shuffle `(let ((%v ,(rsxspv-vec-form (second plan))) (%s ,(third plan)))
                   ;; the identity selector is the vector itself
                   (if (= %s #b11100100)
                       %v
                       (isa.spirv:spv-op (isa.spirv::sps-m sh) isa.spirv::OpVectorShuffle (isa.spirv::sps-t-v4f32 sh)
                                         :new %v %v (ldb (byte 2 0) %s) (ldb (byte 2 2) %s) (ldb (byte 2 4) %s)
                                         (ldb (byte 2 6) %s)))))
      (:merge `(let ((%o ,(rsxspv-vec-form (second plan))) (%m ,(fourth plan)))
                 ;; a full or empty mask is one of the vectors
                 (cond ((= %m 15) ,(rsxspv-vec-form (third plan)))
                       ((= %m 0) %o)
                       (t (isa.spirv:spv-op (isa.spirv::sps-m sh) isa.spirv::OpVectorShuffle (isa.spirv::sps-t-v4f32 sh)
                                            :new %o ,(rsxspv-vec-form (third plan)) (if (logbitp 0 %m) 4 0)
                                            (if (logbitp 1 %m) 5 1) (if (logbitp 2 %m) 6 2) (if (logbitp 3 %m) 7 3))))))
      (:select `(isa.spirv:spv-op (isa.spirv::sps-m sh) isa.spirv::OpSelect (isa.spirv::sps-t-v4f32 sh) :new
                                  ,(rsxspv-vec-form (second plan)) ,(rsxspv-vec-form (third plan))
                                  ,(rsxspv-vec-form (fourth plan))))
      (:lanes (let ((lane (fourth plan)))
                `(let ((,lane ,(rsxspv-vec-form (third plan))))
                   ,(rsxspv-lane-form (second plan) lane (if (eq (caddr (second plan)) :bool) :bool :f32))))))))

;; (define-rsxspv-vecs): (RSXSPV-VEC-<NAME> sh param...) for each of *RSXSPV-VECS*
(defmacro define-rsxspv-vecs ()
  `(progn
     ,@(mapcar (lambda (name)
                 (multiple-value-bind (cost plan params) (rsxspv-vec-plan name)
                   (unless cost (error "rsxspv: no cover of vector function ~S" name))
                   `(defun ,(intern (format nil "RSXSPV-VEC-~A" (symbol-name name)) :isel) (sh ,@(mapcar #'first params))
                      ,(format nil "~(~A~) on v4f32 ids, as matched (cost ~D)" name cost)
                      (declare (type isa.spirv::spv-shader sh)
                               ,@(mapcar (lambda (p) `(type ,(if (eq (second p) 'vec4) 'u32 (second p)) ,(first p))) params)
                               (ignorable ,@(mapcar #'first params)))
                      (ldb (byte 32 0) ,(rsxspv-vec-form plan)))))
               *rsxspv-vecs*)))

(define-rsxspv-vecs)
