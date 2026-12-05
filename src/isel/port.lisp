;;;; port.lisp - unified superoptimization search coordinator for isel plan search.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Connects the five ported ucas engines into isel's plan search entry points
;;;; (cover-strategy, normal-cover-strategy, lane-tilings, synth-cover):
;;;;   - Piece 1 (mca.lisp): host MCA cost model (*plan-cost*)
;;;;   - Piece 2 (feg.lisp, fuse.lisp, rules.lisp): demanded bits, flat C e-graph, Ruler rules
;;;;   - Piece 3 (poly.lisp, prove.lisp): modular polynomial identity + AIG/CDCL SAT proof
;;;;   - Piece 4 (holes.lisp): constant-hole templates, GF(2) affine, O(1) snippet DB
;;;;   - Piece 5 (stoke.lisp): STOKE MCMC (CPU reference or Vulkan GPU when :stoke-gpu is on)
;;;;
;;;; Every candidate proposed by any engine must be proved equivalent to the
;;;; original expression by PROVE-SAME (or PROVE-STORE-SAME for stores) before it
;;;; can win, and wins only when the active cost model says it is strictly cheaper
;;;; (or covers an expression baseline COVER left uncovered). Controlled by the
;;;; build switch XSPE_ISEL_SUPEROPT (:isel-superopt, default ON) and XSPE_STOKE_GPU
;;;; (:stoke-gpu, default OFF).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(isel-superopt-enabled-p isel-stoke-backend isel-stoke-chains
            port-reset-stats port-stats port-wrap-arith port-prove-plan
            port-select-cheaper port-improve-cover port-stoke-synth-candidates
            *isel-superopt-enabled* *isel-stoke-backend* *isel-stoke-steps*
            *isel-stoke-nchains* *isel-stoke-gpu-chains* *synth-stoke-enabled*
            *port-cover-memo* *isel-port-stats*))

  (defvar *isel-superopt-enabled* t
    "Dynamic switch for the ported superoptimization engines; ANDed with the
     build model's :isel-superopt switch when a build model is loaded.")
  (defvar *isel-stoke-backend* nil
    "Explicit override for STOKE backend (:cpu, :gpu, :auto); NIL uses :gpu
     when the build has :stoke-gpu, else :cpu.")
  (defvar *isel-stoke-steps* 2000
    "Default MCMC proposals per chain when STOKE runs during isel plan search.")
  (defvar *isel-stoke-nchains* 8
    "Default CPU chain count when STOKE runs during isel plan search.")
  (defvar *isel-stoke-gpu-chains* 64
    "Default Vulkan GPU chain count when :stoke-gpu is active.")
  (defvar *synth-stoke-enabled* t
    "When non-nil (and ISEL-SUPEROPT-ENABLED-P), SYNTH-COVER also asks STOKE
     to propose candidates alongside enumeration and constant holes.")
  (defvar *port-cover-memo* nil
    "Optional hash table caching PORT-IMPROVE-COVER results across a search.")
  (defvar *isel-port-stats* nil
    "Telemetry plist: (:feg-wins N :fuse-wins N :holes-wins N :stoke-wins N
     :cost-rejected N :proof-rejected N :stoke-calls N).")

  (defun port-reset-stats ()
    (setq *isel-port-stats*
          (list :feg-wins 0 :fuse-wins 0 :holes-wins 0 :stoke-wins 0
                :cost-rejected 0 :proof-rejected 0 :stoke-calls 0)))

  (defun port-stats ()
    (or *isel-port-stats* (port-reset-stats)))

  (defun port-bump-stat (key)
    (unless *isel-port-stats* (port-reset-stats))
    (setf (getf *isel-port-stats* key) (1+ (or (getf *isel-port-stats* key) 0))))

  ;; ---- Build switch queries ----

  (defun isel-superopt-enabled-p ()
    "True when the ported superoptimization engines are enabled for plan search.
     Honors both *ISEL-SUPEROPT-ENABLED* and, when a build model (cmake/switch.cmake)
     is loaded, its :isel-superopt switch."
    (and *isel-superopt-enabled*
         (let ((bm (core::find-model 'core::build nil)))
           (or (null bm) (not (null (member :isel-superopt (core::build-features))))))))

  (defun isel-stoke-backend ()
    "STOKE backend for plan search: *ISEL-STOKE-BACKEND* if set, else :gpu
     when the build model has :stoke-gpu, else :cpu."
    (or *isel-stoke-backend*
        (let ((bm (core::find-model 'core::build nil)))
          (if (and bm (member :stoke-gpu (core::build-features))) :gpu :cpu))))

  (defun isel-stoke-chains (&optional (backend (isel-stoke-backend)))
    (if (or (eq backend :gpu) (eq backend :vulkan))
        *isel-stoke-gpu-chains*
        *isel-stoke-nchains*))

  (defun port-active-slots ()
    "Return *PPU-SLOTS* when bound, without introducing a static reference for
     tests that load XSPE_ISEL_CORE without ppcx86.lisp."
    (let ((s (find-symbol "*PPU-SLOTS*" :isel)))
      (and s (boundp s) (symbol-value s))))

  ;; ---- Expression formatting for host tile matching ----

  (defun port-wrap-arith (expr width)
    "Left-nest n-ary arithmetic/bitwise ops and wrap +, -, *, lognot at WIDTH
     bits while keeping logand, logior, logxor unwrapped, matching lane hosts
     such as SPIR-V :u32."
    (labels ((nest-bin (op args wrap-p)
               (let ((acc (fmt (first args))))
                 (dolist (a (cdr args) acc)
                   (let ((call (list op acc (fmt a))))
                     (setq acc (if wrap-p (list 'wrap width call) call))))))
             (fmt (x)
               (cond
                 ((atom x) x)
                 ((member (car x) '(quote byte)) x)
                 ((and (eq (car x) 'wrap) (= (length x) 3) (eql (second x) width))
                  (fmt (third x)))
                 ((and (member (car x) '(+ *)) (>= (length (cdr x)) 2))
                  (nest-bin (car x) (cdr x) t))
                 ((and (eq (car x) '-) (= (length x) 2))
                  (list 'wrap width (list '- (fmt (second x)))))
                 ((and (eq (car x) '-) (>= (length (cdr x)) 2))
                  (nest-bin '- (cdr x) t))
                 ((and (eq (car x) 'lognot) (= (length x) 2))
                  (list 'wrap width (list 'lognot (fmt (second x)))))
                 ((and (member (car x) '(logand logior logxor)) (>= (length (cdr x)) 2))
                  (nest-bin (car x) (cdr x) nil))
                 (t (cons (car x) (mapcar #'fmt (cdr x)))))))
      (fmt expr)))

  ;; ---- Proof and cost gates (shared by every engine) ----

  (defun port-plan-cost (plan raw-cost kind)
    "Cost of PLAN under *PLAN-COST* when bound, else RAW-COST."
    (if (and plan *plan-cost*)
        (funcall *plan-cost* plan kind)
        raw-cost))

  (defun port-unstatic (x)
    "Convert (:static test a b) choices back to (if test a b) for PROVE-SAME."
    (cond
      ((atom x) x)
      ((member (car x) '(quote byte)) x)
      ((and (eq (car x) :static) (= (length x) 4))
       (list 'if (port-unstatic (second x)) (port-unstatic (third x)) (port-unstatic (fourth x))))
      (t (cons (car x) (mapcar #'port-unstatic (cdr x))))))

  (defun port-prove-plan (orig-expr kind width cand-plan &key fields reg-width slots isa guards-fn)
    "Prove CAND-PLAN's host semantics equal to ORIG-EXPR via PROVE-SAME (or
     PROVE-STORE-SAME for :effect). Returns T iff proved."
    (when (and cand-plan *isel-host*)
      (let ((h (catch 'unprovable (host-plan-expr cand-plan *isel-host*))))
        (unless (and (consp h) (eq (car h) :unsupported))
          (let ((rw (or reg-width width))
                (orig (port-unstatic orig-expr)))
            (if (eq kind :effect)
                (let ((pr (prove-store-same orig h :fields fields :slots slots
                                            :isa isa :reg-width rw)))
                  (cond
                    ((eq (car pr) :proved) t)
                    ((and guards-fn (eq (car pr) :refuted))
                     (let ((gs (funcall guards-fn)))
                       (and gs
                            (eq (car (prove-store-same orig h :fields fields :slots slots
                                                       :isa isa :reg-width rw
                                                       :assume (cons 'and gs)))
                                :proved))))
                    (t nil)))
                (let* ((spec (list 'wrap width orig))
                       (got (list 'wrap width h))
                       (pr (prove-same spec got :fields fields :reg-width rw
                                       :slots slots :isa isa)))
                  (cond
                    ((eq (car pr) :proved) t)
                    ((and guards-fn (eq (car pr) :refuted))
                     (let ((gs (funcall guards-fn)))
                       (and gs
                            (eq (car (prove-same spec got :fields fields :reg-width rw
                                                 :slots slots :isa isa
                                                 :assume (cons 'and gs)))
                                :proved))))
                    (t nil)))))))))

  (defun port-select-cheaper (orig-expr kind width best-c best-p cand-expr engine
                              &key memo cover-leaves fields reg-width slots isa guards-fn)
    "Cover CAND-EXPR, check strict cost improvement against BEST-C under the
     active cost model, and prove equivalence via PORT-PROVE-PLAN before accepting.
     Returns (values new-cost new-plan won-p)."
    (let ((try-forms
            (cond
              ((eq kind :u32)
               (let ((w (port-wrap-arith cand-expr width)))
                 (if (equal w cand-expr) (list cand-expr) (list w cand-expr))))
              ((eq kind :i64)
               (let ((s (static-split (simp cand-expr))))
                 (if (equal s cand-expr) (list cand-expr) (list s cand-expr))))
              (t (list cand-expr))))
          (cur-c best-c)
          (cur-p best-p)
          (won nil))
      (dolist (f try-forms (values cur-c cur-p won))
        (multiple-value-bind (rc rp)
            (cover f kind cover-leaves (or memo (make-hash-table :test 'equal)))
          (when rc
            (let ((c (port-plan-cost rp rc kind)))
              (cond
                ((and cur-c (>= c cur-c))
                 (port-bump-stat :cost-rejected))
                ((port-prove-plan orig-expr kind width rp
                                  :fields fields :reg-width reg-width
                                  :slots slots :isa isa :guards-fn guards-fn)
                 (setq cur-c c cur-p rp won t)
                 (case engine
                   (:feg   (port-bump-stat :feg-wins))
                   (:fuse  (port-bump-stat :fuse-wins))
                   (:holes (port-bump-stat :holes-wins))
                   (:stoke (port-bump-stat :stoke-wins))))
                (t
                 (port-bump-stat :proof-rejected)))))))))

  ;; ---- Extended flat e-graph tree rewriter (wrap W and sext W modular cones) ----

  (defun port-feg-op-p (x)
    (and (consp x) (symbolp (car x))
         (or (member (car x) '(+ - * logand logior logxor lognot wrap sext))
             (and (eq (car x) 'ash) (= (length x) 3)
                  (integerp (third x)) (>= (third x) 0) (< (third x) 64)))))

  (defun port-feg-cone-p (x)
    (and (consp x) (member (car x) '(wrap sext)) (= (length x) 3)
         (member (second x) '(8 16 32 64))))

  (defun port-feg-clean-body (body rmemo)
    (cond
      ((or (atom body) (eq (car body) 'quote) (eq (car body) 'byte)) body)
      ((and (eq (car body) :static) (= (length body) 4))
       (list :static (second body)
             (port-feg-rewrite-tree (third body) rmemo)
             (port-feg-rewrite-tree (fourth body) rmemo)))
      ((keywordp (car body)) body)
      ((port-feg-op-p body)
       (cons (car body) (mapcar (lambda (y) (port-feg-clean-body y rmemo)) (cdr body))))
      (t (port-feg-rewrite-tree body rmemo))))

  (defun port-feg-rewrite-tree (expr &optional (rmemo (make-hash-table :test 'equal)))
    "Rewrite explicit modular (wrap W ...) and (sext W ...) subexpressions via
     FEG-REWRITE-ALTS, leaving unwrapped exact-integer regions intact."
    (when (or (atom expr) (member (car expr) '(quote byte let let* lambda)))
      (return-from port-feg-rewrite-tree expr))
    (when (and (keywordp (car expr)) (not (eq (car expr) :static)))
      (return-from port-feg-rewrite-tree expr))
    (multiple-value-bind (hit found) (gethash expr rmemo)
      (when found (return-from port-feg-rewrite-tree hit)))
    (let ((res
            (cond
              ((and (eq (car expr) :static) (= (length expr) 4))
               (list :static (second expr)
                     (port-feg-rewrite-tree (third expr) rmemo)
                     (port-feg-rewrite-tree (fourth expr) rmemo)))
              ((port-feg-cone-p expr)
               (let* ((cone (car expr))
                      (w (second expr))
                      (cleaned (port-feg-clean-body (third expr) rmemo))
                      (alts (if (port-feg-op-p cleaned)
                                (feg-rewrite-alts cleaned :width w :rounds 4 :max-nodes 4096 :max-alts 4)
                                (list cleaned))))
                 (list cone w (or (first alts) cleaned))))
              (t
               (cons (car expr) (mapcar (lambda (y) (port-feg-rewrite-tree y rmemo)) (cdr expr)))))))
      (setf (gethash expr rmemo) res)
      res))

  (defun port-feg-candidates (expr)
    "Candidate rewritten forms of EXPR from the flat C e-graph (including sext W cones)."
    (let ((out nil)
          (rec (port-feg-rewrite-tree expr)))
      (unless (equal rec expr) (push rec out))
      (cond
        ((and (port-feg-cone-p rec) (port-feg-op-p (third rec)))
         (let ((cone (car rec)) (w (second rec)))
           (dolist (a (feg-rewrite-alts (third rec) :width w :rounds 4 :max-nodes 4096 :max-alts 4))
             (let ((wa (list cone w a)))
               (unless (or (equal wa expr) (member wa out :test #'equal))
                 (push wa out))))))
        ((and (consp rec) (eq (car rec) :static) (= (length rec) 4))
         (let ((test (second rec)) (ta (third rec)) (tb (fourth rec)))
           (dolist (aa (port-feg-candidates ta))
             (let ((s (list :static test aa tb)))
               (unless (or (equal s expr) (member s out :test #'equal))
                 (push s out))))
           (dolist (bb (port-feg-candidates tb))
             (let ((s (list :static test ta bb)))
               (unless (or (equal s expr) (member s out :test #'equal))
                 (push s out)))))))
      (nreverse out)))

  ;; ---- Pure integer eligibility & subterm collection (for Pieces 4 & 5) ----

  (defparameter *port-impure-heads*
    '(mem-read mem-write x86-mem x86-store :static quote
      fadd fsub fmul fdiv fsqrt ffma fcmp f2i i2f fneg fabs
      fzero-p fnan-p finf-p fsign fdefault-nan fbits float-bits
      truncate floor ceiling round mod rem / undefined undefined-behavior
      let let* lambda progn setf))

  (defun port-pure-int-leaves (expr cover-leaves fields)
    "If EXPR is a pure integer expression over 1..3 dynamic leaves (and no fields,
     memory, floats, or partial division), return (values leaves t); else (values nil nil)."
    (let ((leaves nil) (ok t))
      (labels ((walk (x)
                 (when ok
                   (cond
                     ((integerp x))
                     ((null x) (setq ok nil))
                     ((eq x t) (setq ok nil))
                     ((symbolp x)
                      (cond
                        ((member x cover-leaves) (pushnew x leaves :test #'equal))
                        ((assoc x fields) (setq ok nil))
                        ;; a format or a rounding mode: the operand of a float primitive, whatever its name
                        ((keywordp x) (setq ok nil))
                        ((and (constantp x) (boundp x)))
                        (t (setq ok nil))))
                     ((not (consp x)) (setq ok nil))
                     ((member (car x) '(:reg :slot :fpr))
                      (if cover-leaves
                          (setq ok nil)
                          (pushnew x leaves :test #'equal)))
                     ((keywordp (car x)) (setq ok nil))
                     ;; a byte specifier's size and position are operands too (a field's place: (byte 4 (- 28 (* 4 bf))))
                     ((eq (car x) 'byte) (mapc #'walk (cdr x)))
                     ((member (car x) *port-impure-heads*) (setq ok nil))
                     ((and (symbolp (car x))
                           (or (string= (symbol-name (car x)) "X86-MEM")
                               (string= (symbol-name (car x)) "X86-STORE")))
                      (setq ok nil))
                     (t (mapc #'walk (cdr x)))))))
        (walk expr))
      (let ((ls (nreverse leaves)))
        (if (and ok (<= 1 (length ls) 3))
            (values ls t)
            (values nil nil)))))

  ;; a test is no integer: the snippet search and STOKE take a value of WIDTH bits, and (wrap W test) has none
  (defun port-test-p (expr)
    (and (consp expr)
         (member (car expr) '(= /= < > <= >= and or not null logbitp logtest zerop plusp minusp oddp evenp eql))
         t))

  (defun port-collect-subterms (expr)
    (let ((out nil))
      (labels ((walk (x)
                 (when (and (consp x) (not (member (car x) '(:reg :slot :fpr quote byte))))
                   (dolist (a (cdr x)) (walk a))
                   (pushnew x out :test #'equal))))
        (walk expr))
      (nreverse out)))

  (defun port-stoke-threshold (kind)
    "Cost threshold above which STOKE runs to try to beat an already-covered plan."
    (if (eq kind :u32) 4100 500))

  (defun port-try-subterm-synth (orig-expr kind width cover-leaves memo fields reg-width slots isa guards-fn)
    "When baseline COVER fails on a pure integer expression, try synthesizing
     uncovered 1-2 leaf subterms via Piece 4 O(1) snippet DB + constant holes
     (fast, <0.1ms) and substituting them back, returning rewritten candidate
     expressions for the caller to cover and SAT-prove."
    (let ((subs nil))
      (dolist (st (port-collect-subterms orig-expr))
        (unless (equal st orig-expr)
          (multiple-value-bind (sc sp) (cover st kind cover-leaves memo)
            (declare (ignore sp))
            (unless sc
              (multiple-value-bind (sleaves pure) (port-pure-int-leaves st cover-leaves fields)
                (when (and pure (<= 1 (length sleaves) 2) (not (port-test-p st)))
                  (let* ((sfields (if cover-leaves
                                      (mapcar (lambda (p) (cons p width)) sleaves)
                                      fields))
                         (hits (synth-snip-candidates (list 'wrap width st) sleaves width
                                                      :max-cost 2 :max-hits 4)))
                    (dolist (h hits)
                      (let* ((cand (first h))
                             (fmt (if (eq kind :u32) (port-wrap-arith cand width) cand)))
                        (multiple-value-bind (cc cp) (cover fmt kind cover-leaves memo)
                          (when (and cc (port-prove-plan st kind width cp
                                                         :fields sfields :reg-width reg-width
                                                         :slots slots :isa isa :guards-fn guards-fn))
                            (push (cons st fmt) subs)
                            (return))))))))))))
      (when subs
        (let ((rewritten (sublis subs orig-expr :test #'equal)))
          (unless (equal rewritten orig-expr)
            (list rewritten))))))

  ;; ---- Main unified cover improver (Pieces 1-5) ----

  (defun port-improve-cover (orig-expr kind width best-c best-p
                             &key memo cover-leaves fields reg-width slots isa
                                  guards-fn (allow-stoke t))
    "Run the ported superoptimization engines (Pieces 2, 4, 5) to propose
     candidates for ORIG-EXPR, accepting a candidate ONLY if it is strictly
     cheaper under the host cost model (Piece 1) and proved equivalent by
     PROVE-SAME (Piece 3). Returns (values best-c best-p)."
    (unless (isel-superopt-enabled-p)
      (return-from port-improve-cover (values best-c best-p)))
    (let* ((pure-cacheable (or (null guards-fn)
                               (multiple-value-bind (ls pure)
                                   (port-pure-int-leaves orig-expr cover-leaves fields)
                                 (declare (ignore ls))
                                 pure)))
           (mkey (and *port-cover-memo* pure-cacheable (list orig-expr kind width best-c)))
           (mhit (and mkey (gethash mkey *port-cover-memo*))))
      (when mhit
        (return-from port-improve-cover (values (car mhit) (cdr mhit))))
      (let ((cur-c best-c)
            (cur-p best-p)
            (use-memo (or memo (make-hash-table :test 'equal)))
            (pfields (if (and cover-leaves (null fields))
                         (mapcar (lambda (p) (cons p width)) cover-leaves)
                         fields))
            (rw (or reg-width width)))
        (flet ((offer (cand engine)
                 (unless (equal cand orig-expr)
                   (multiple-value-bind (nc np won)
                       (port-select-cheaper orig-expr kind width cur-c cur-p cand engine
                                            :memo use-memo :cover-leaves cover-leaves
                                            :fields pfields :reg-width rw
                                            :slots slots :isa isa :guards-fn guards-fn)
                     (when won
                       (setq cur-c nc cur-p np))))))
          ;; 1. Piece 2: demanded-bit simplification + flat C e-graph + Ruler rules
          (let ((dexpr (fuse-simplify-demanded orig-expr)))
            (offer dexpr :fuse)
            (dolist (cand (port-feg-candidates (if (eq kind :effect) dexpr (list 'wrap width dexpr))))
              (offer cand :feg)))
          ;; 2. Piece 4: O(1) snippet DB + constant-hole templates (for pure modular exprs)
          (when (and (not (eq kind :effect)) (member width '(8 16 32 64)))
            (multiple-value-bind (leaves pure) (port-pure-int-leaves orig-expr cover-leaves fields)
              (when (and pure (not (port-test-p orig-expr)))
                (when (<= (length leaves) 2)
                  (dolist (h (synth-snip-candidates (list 'wrap width orig-expr) leaves width
                                                    :max-cost 2 :max-hits 6))
                    (offer (first h) :holes)))
                ;; Uncovered expression: try fast Piece 4 subterm decomposition
                (when (null cur-c)
                  (dolist (sub-rew (port-try-subterm-synth orig-expr kind width cover-leaves
                                                           use-memo pfields rw slots isa guards-fn))
                    (offer sub-rew :holes)))
                ;; 3. Piece 5: STOKE MCMC (CPU reference or Vulkan GPU when :stoke-gpu is on)
                ;; Runs when uncovered or multi-instruction (> threshold).
                (when (and allow-stoke
                           (or (null cur-c) (> cur-c (port-stoke-threshold kind))))
                  (port-bump-stat :stoke-calls)
                  (let* ((backend (isel-stoke-backend))
                         (nchains (isel-stoke-chains backend))
                         (op-costs (when (eq kind :u32)
                                     '((:shl . 8) (:shr . 8) (:sar . 8)))))
                    (multiple-value-bind (cand sc stats)
                        (stoke-search (list 'wrap width orig-expr) leaves width
                                      :len 6 :steps *isel-stoke-steps* :nchains nchains
                                      :bmi1 (eq kind :i64) :cmp-ops (eq kind :u32)
                                      :op-costs op-costs :backend backend :max-cegis 3
                                      :reg-width rw :fields pfields :slots slots :isa isa)
                      (declare (ignore sc stats))
                      (when cand
                        (offer cand :stoke)))))))))
        (when mkey
          (setf (gethash mkey *port-cover-memo*) (cons cur-c cur-p)))
        (values cur-c cur-p))))

  ;; ---- Piece 5 STOKE candidate proposer for SYNTH-COVER (src/isel/synth.lisp) ----

  (defun port-stoke-synth-candidates (spec leaves fields leaf-rows target width bound)
    "Propose host-covered (cost . plan) pairs for SYNTH-COVER via STOKE MCMC
     (CPU or Vulkan GPU when :stoke-gpu is on) evaluated on LEAF-ROWS/TARGET.
     Caller (SYNTH-COVER) proves every candidate via PROVE-SAME."
    (when (and (null fields)
               (<= 1 (length leaves) 3)
               (member width '(8 16 32 64))
               (multiple-value-bind (ls pure) (port-pure-int-leaves spec nil nil)
                 (declare (ignore ls))
                 pure))
      #+ctil
      (let* ((np (length leaves))
             (ovec (coerce leaves 'vector))
             (tests (loop for row in leaf-rows for y in target
                          collect (cons (mapcar (lambda (v) (ldb (byte width 0) v)) row)
                                        (ldb (byte width 0) y))))
             (backend (isel-stoke-backend))
             (nchains (isel-stoke-chains backend))
             (raw (%stoke-search width np tests nil 5 *isel-stoke-steps* nchains
                                 1 #x570CE999 t nil nil backend))
             (hits (first raw))
             (out nil)
             (seen (make-hash-table :test 'equal)))
        (port-bump-stat :stoke-calls)
        (dolist (h hits (stable-sort out #'< :key #'car))
          (let* ((body (stoke-decode (first h) ovec width))
                 (ex (list 'wrap width body))
                 (dex (fuse-simplify-demanded ex)))
            (dolist (e (if (equal dex ex) (list ex) (list dex ex)))
              (multiple-value-bind (rc plan) (cover e :i64 nil (make-hash-table :test 'equal))
                (when rc
                  (let ((c (port-plan-cost plan rc :i64)))
                    (when (and (< c bound) (not (gethash plan seen)))
                      (setf (gethash plan seen) t)
                      (push (cons c plan) out)))))))))
      #-ctil
      (progn
        (declare (ignore leaf-rows target bound))
        nil))))
