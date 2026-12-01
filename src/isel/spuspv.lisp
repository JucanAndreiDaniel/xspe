;;;; spuspv.lisp - SPU -> SPIR-V: the SPU's lane maps matched and covered by SPIR-V operations.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The pair front-end of the SPU (src/isa/spu) as a guest and SPIR-V
;;;; (src/isa/spirv) as a host, over the generic matcher (match.lisp,
;;;; tile.lisp):
;;;;
;;;;  - a v128 register is a uvec4: an SPU instruction whose semantics is a
;;;;    32-bit lane map (VMAP) is matched lane-wise;
;;;;  - SPU-MATCHES finds one SPIR-V operation with the same meaning;
;;;;  - SPU-TILINGS covers it with several: a tile is one SPIR-V operation
;;;;    instance on uvec4 or bvec4 (its lane body from SPV-SEM-LAMBDA), with a
;;;;    lane kind for its result and each operand, :u32 (a 32-bit lane) or
;;;;    :bool (a boolean lane, 0 or 1), priced by the GPU cost model;
;;;;  - every covering is checked against the SPU on random inputs
;;;;    (PRINT-SPU-TILINGS with samples).
;;;;
;;;; SPIR-V's SPV-VMAP, a vmap of any lane count and widths, counts as
;;;; vocabulary: it is a core candidate.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(spu-matches print-spu-matches spu-tilings print-spu-tilings))

  (pushnew "SPV-VMAP" *vocabulary-macros* :test #'string=)

  (defun spv-tile-cost (op kind)
    "the build-time GPU cost model (docs/cost.md), in cost units, of SPIR-V
     operation OP with result lane KIND; an operation the model cannot run is
     priced out"
    (let ((f (find-symbol "SPV-OP-COST-UNITS" :isa.spirv)))
      (if (and f (fboundp f))
          (or (funcall f op (if (eq kind :bool) 'isa.spirv::v4bool 'isa.spirv::v4i32)) 1000000)
          1)))

  (defun spirv-int-ops ()
    "(name . lambda) of the SPIR-V operations with integer lane semantics on a
     uvec4, sorted by name"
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

  (defun fpscr-write-p (form)
    "a write of the SPU's FPSCR (the float instructions' status flags): the
     register (:rf fpscr) as CANON reads it"
    (and (consp form) (eq (car form) 'setf) (consp (second form))
         (eq (car (second form)) :rf) (string= (symbol-name (second (second form))) "FPSCR")))

  (defun spu-lane-map-body (insn)
    "INSN's body canonical, progns flattened, without its FPSCR flag writes:
     a covering here gives the lane values, the status flags of the
     extended-range float instructions (fa, csflt, frest ...) are not
     modelled on the GPU"
    (labels ((flat (f) (if (and (consp f) (eq (car f) 'progn)) (mapcan #'flat (cdr f)) (list f))))
      (remove-if #'fpscr-write-p (mapcan #'flat (insn-canon insn)))))

  (defun spu-matches ()
    "for each SPU instruction: (name kind detail): :match with (op operands...),
     :none when no single operation fits, :skip when not a 32-bit lane map"
    (let ((ops (spirv-int-ops)) (out nil))
      (dolist (insn (isa-insn-list 'isa.spu::spu))
        (let* ((body (spu-lane-map-body insn))
               (fields (mapcar #'first (insn-fields insn)))
               (form (and (= (length body) 1) (car body))))
          (when (and (consp form) (eq (car form) 'setf) (equal (car (second form)) :reg)
                     (bitwise-as-lanes (third form)))
            (setq form (list 'setf (second form) (bitwise-as-lanes (third form)))))
          (if (not (and (consp form) (eq (car form) 'setf)
                        (equal (car (second form)) :reg)
                        (vmap-parts (third form))
                        (= (first (vmap-parts (third form))) 32)))
              (push (list (insn-name insn) :skip nil) out)
              (let* ((subject (lift-immediates (third form) fields
                                               (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))))
                     (hit (loop for (name . pat) in ops
                                for m = (match-vmap pat subject)
                                unless (eq m :fail) return (cons name m))))
                (push (list (insn-name insn) (if hit :match :none) hit) out)))))
      (nreverse out)))

  (defun print-spu-matches ()
    (let ((m (spu-matches)) (*print-pretty* nil))
      (dolist (x m)
        (when (eq (second x) :match)
          (format t "~(~A~) -> ~A~{ ~S~}~%" (first x) (car (third x)) (cdr (third x)))))
      (format t "spu: ~D instructions, ~D 32-bit lane maps, ~D matched to one SPIR-V operation~%"
              (length m) (count-if-not (lambda (x) (eq (second x) :skip)) m)
              (count :match m :key #'second))
      (format t "unmatched lane maps:~{ ~(~A~)~}~%"
              (mapcar #'first (remove :none m :key #'second :test-not #'eq)))))
  (defun make-tile (op rtype ops rkind okinds)
    (let ((l (canon (isa.spirv:spv-sem-lambda op rtype :ops ops))))
      (multiple-value-bind (params body) (lane-lambda (car (last (cddr l))))
        (and params (list :op op :rkind rkind :params params :okinds okinds :body body)))))

  (defvar *tiles* nil)

  (defun spv-tiles ()
    "the tile set: integer operations on uvec4, comparisons to bvec4, selects
     and logical operations on bvec4"
    (or *tiles*
        (setq *tiles*
              (remove nil
                      (append
                       (mapcar (lambda (o)
                                 (multiple-value-bind (params body) (lane-lambda (car (last (cddr (cdr o)))))
                                   (and params (list :op (car o) :rkind :u32 :params params
                                                     :okinds (mapcar (constantly :u32) params) :body body))))
                               (spirv-int-ops))
                       (mapcar (lambda (op) (make-tile op 'isa.spirv::v4bool '(isa.spirv::v4i32 isa.spirv::v4i32)
                                                       :bool '(:u32 :u32)))
                               '("OpIEqual" "OpINotEqual" "OpUGreaterThan" "OpUGreaterThanEqual"
                                 "OpULessThan" "OpULessThanEqual" "OpSGreaterThan" "OpSGreaterThanEqual"
                                 "OpSLessThan" "OpSLessThanEqual"))
                       (list (make-tile "OpSelect" 'isa.spirv::v4i32
                                        '(isa.spirv::v4bool isa.spirv::v4i32 isa.spirv::v4i32)
                                        :u32 '(:bool :u32 :u32))
                             (make-tile "OpLogicalNot" 'isa.spirv::v4bool nil :bool '(:bool))
                             (make-tile "OpLogicalAnd" 'isa.spirv::v4bool nil :bool '(:bool :bool))
                             (make-tile "OpLogicalOr" 'isa.spirv::v4bool nil :bool '(:bool :bool))))))))


  (defun spu-tilings ()
    "for each SPU 32-bit lane map: (name cost ssa) or (name nil nil)"
    (let ((*tile-source* #'spv-tiles) (*tile-cost* #'spv-tile-cost) (*leaf-p* nil) (*leaf-cost* nil)
          (*alternatives* nil) (*bind-target* nil) (*uwidth-leaf* nil)
          (out nil))
      (dolist (insn (isa-insn-list 'isa.spu::spu))
        (let* ((body (spu-lane-map-body insn))
               (fields (mapcar #'first (insn-fields insn)))
               (form (and (= (length body) 1) (car body))))
          (when (and (consp form) (eq (car form) 'setf) (equal (car (second form)) :reg)
                     (bitwise-as-lanes (third form)))
            (setq form (list 'setf (second form) (bitwise-as-lanes (third form)))))
          (when (and (consp form) (eq (car form) 'setf) (equal (car (second form)) :reg)
                     (vmap-parts (third form)) (= (first (vmap-parts (third form))) 32))
            (destructuring-bind (w params body args)
                (vmap-parts (lift-immediates (third form) fields
                                             (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))))
              (declare (ignore w))
              (multiple-value-bind (cost plan)
                  (cover (explicit-conditions body) :u32 params (make-hash-table :test 'equal))
                (let ((ssa (and cost (plan-ssa plan))))
                  ;; lane variables back to the guest operands
                  (push (list (insn-name insn) cost
                              (sublis (mapcar #'cons params args) ssa)
                              (and cost (sublis-leaves (mapcar #'cons params args) plan)))
                        out)))))))
      (nreverse out)))


  (defun kind-type (k) (if (eq k :bool) 'isa.spirv::v4bool 'isa.spirv::v4i32))

  (defvar *op-fns* nil)
  (defun op-fn (op rkind okinds)
    (let ((key (list op rkind okinds)))
      (or (cdr (assoc key *op-fns* :test #'equal))
          (let ((f (eval (list 'function
                               (isa.spirv:spv-sem-lambda op (kind-type rkind)
                                                          :ops (mapcar #'kind-type okinds))))))
            (push (cons key f) *op-fns*)
            f))))

  (defun eval-leaf (x regs fields)
    (cond ((integerp x) (vsplat 32 x))
          ((and (consp x) (eq (car x) :reg)) (cdr (assoc (cdr (assoc (second x) fields)) regs)))
          (t (eval `(let ,(mapcar (lambda (f) (list (car f) (cdr f))) fields) ,x)))))

  (defun eval-plan (plan regs fields)
    (if (eq (car plan) :leaf)
        (eval-leaf (second plan) regs fields)
        (apply (op-fn (second plan) (third plan) (fourth plan))
               (mapcar (lambda (p) (eval-plan p regs fields)) (cddddr plan)))))

  (defun verify-spu (name plan samples)
    "the number of SAMPLES on which PLAN computes what SPU instruction NAME does"
    (let* ((insn (find-insn 'isa.spu::spu name)) (ok 0))
      (dotimes (s samples ok)
        (let* ((fields (mapcar (lambda (f)
                                 (cons (first f)
                                       (let ((nm (symbol-name (first f))))
                                         (cond ((string= nm "RT") 3) ((string= nm "RA") 1)
                                               ((string= nm "RB") 2) ((string= nm "RC") 4)
                                               (t (rnd (third f)))))))
                               (insn-fields insn)))
               (regs (loop for r from 1 to 4 collect (cons r (rnd 128))))
               ;; every other sample, rb = ra: equal operands (compares, carries)
               (regs (if (oddp s)
                         (mapcar (lambda (r) (if (= (car r) 2) (cons 2 (cdr (assoc 1 regs))) r)) regs)
                         regs))
               (cpu (isa.spu:make-spu)))
          (dolist (r regs) (setf (aref (isa.spu:spu-gpr cpu) (car r)) (cdr r)))
          (funcall (insn-fn insn) cpu
                   (apply #'isa-encode 'isa.spu::spu name
                          (loop for f in fields
                                append (list (intern (symbol-name (car f)) :keyword) (cdr f)))))
          (when (= (aref (isa.spu:spu-gpr cpu) 3) (eval-plan plan regs fields))
            (incf ok))))))

  (defun print-spu-tilings (&optional (samples 0))
    "the coverings; with SAMPLES, each is also checked against the SPU on
     that many random inputs"
    (let ((ts (spu-tilings)) (*print-pretty* nil))
      (dolist (x ts)
        (when (second x)
          (format t "~(~A~) [~D]~{ ~S~}~@[ verified ~A~]~%" (first x) (second x) (third x)
                  (and (> samples 0) (format nil "~D/~D" (verify-spu (first x) (fourth x) samples) samples)))))
      (format t "spu: ~D 32-bit lane maps, ~D covered by SPIR-V operations~%"
              (length ts) (count-if #'second ts))
      (format t "not covered:~{ ~(~A~)~}~%" (mapcar #'first (remove-if #'second ts))))))
