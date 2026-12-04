;;;; stoke.lisp - STOKE-style MCMC superoptimizer with CEGIS SAT verification
;;;; (port of ucas src/stoch.c, CPU reference + Vulkan GPU-parallel chains).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ISA-neutral interface to ctil's C/Vulkan STOKE engine (tools/ctil/src/stoke.c
;;;; and stoke_vk.c: %STOKE-GPU-INFO, %STOKE-SEARCH). Every expression returned by
;;;; STOKE-SEARCH, STOKE-OPTIMIZE-EXPR, and STOKE-COVER is proved equivalent to
;;;; the target for all inputs by PROVE-SAME; any spurious distance-0 candidate
;;;; yields a SAT counterexample fed back into the next CEGIS round.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(stoke-gpu-info stoke-encode stoke-decode stoke-initial-tests
            stoke-search stoke-optimize-expr stoke-cover
            *stoke-enabled* *stoke-backend* *stoke-steps* *stoke-nchains*))

  (defvar *stoke-enabled* nil
    "When non-nil, optional passes may invoke STOKE MCMC superoptimization.")
  (defvar *stoke-backend* :cpu
    "Default STOKE execution backend (:cpu, :gpu, or :auto). Never silent.")
  (defvar *stoke-steps* 4000
    "Default MCMC proposals per chain.")
  (defvar *stoke-nchains* 8
    "Default number of parallel MCMC chains.")

  ;; ---- Backend query ----

  (defun stoke-gpu-info ()
    "Return (available-p . info-string) describing the Vulkan compute backend."
    #+ctil (%stoke-gpu-info)
    #-ctil (cons nil "ctil runtime not active"))

  ;; ---- Core <-> STOKE expression codec ----

  (defun stoke-i64-p (x)
    (and (integerp x) (>= x (- (ash 1 63))) (< x (ash 1 64))))

  (defun stoke-simple-leaf-p (x)
    (or (integerp x) (symbolp x)
        (and (consp x) (member (car x) '(:reg :slot :rf :flag :var :tmp)))))

  (defun stoke-encode (expr &optional (width 64) leaves)
    "Encode core expression EXPR into STOKE s-expression syntax -> (values sexpr opaque-vec).
     When LEAVES is given, those leaves are assigned (:var 0), (:var 1), ... in order."
    (let ((opaque nil) (tab (make-hash-table :test 'equal)))
      (dolist (lf leaves)
        (unless (gethash lf tab)
          (let ((id (length opaque)))
            (setf (gethash lf tab) id)
            (push lf opaque))))
      (labels ((intern-opaque (x)
                 (let ((hit (gethash x tab)))
                   (if hit
                       (list :var hit)
                       (let ((id (length opaque)))
                         (setf (gethash x tab) id)
                         (push x opaque)
                         (list :var id)))))
               (nest-left (op args)
                 (let ((acc (enc (first args))))
                   (dolist (a (cdr args) acc)
                     (setq acc (list op acc (enc a))))))
               (wrap-lognot-p (x)
                 (and (consp x) (eq (car x) 'wrap) (= (length x) 3)
                      (consp (third x)) (eq (car (third x)) 'lognot)
                      (= (length (third x)) 2)))
               (enc (x)
                 (cond
                   ((stoke-i64-p x) (ldb (byte width 0) x))
                   ((gethash x tab) (list :var (gethash x tab)))
                   ((or (atom x) (keywordp (car x)) (eq (car x) 'quote))
                    (intern-opaque x))
                   ((and (eq (car x) 'wrap) (= (length x) 3)
                         (integerp (second x)) (= (second x) width))
                    (enc (third x)))
                   ((and (eq (car x) '+) (>= (length (cdr x)) 2))
                    (nest-left :add (cdr x)))
                   ((and (eq (car x) '-) (= (length x) 2))
                    (list :neg (enc (second x))))
                   ((and (eq (car x) '-) (= (length x) 3))
                    (list :sub (enc (second x)) (enc (third x))))
                   ((and (eq (car x) '*) (>= (length (cdr x)) 2))
                    (nest-left :mul (cdr x)))
                   ((and (eq (car x) 'logand) (= (length x) 3) (wrap-lognot-p (second x)))
                    (list :andn (enc (second (third (second x)))) (enc (third x))))
                   ((and (eq (car x) 'logand) (= (length x) 3) (wrap-lognot-p (third x)))
                    (list :andn (enc (second (third (third x)))) (enc (second x))))
                   ((and (eq (car x) 'logand) (>= (length (cdr x)) 2))
                    (nest-left :and (cdr x)))
                   ((and (eq (car x) 'logior) (>= (length (cdr x)) 2))
                    (nest-left :or (cdr x)))
                   ((and (eq (car x) 'logxor) (>= (length (cdr x)) 2))
                    (nest-left :xor (cdr x)))
                   ((and (eq (car x) 'lognot) (= (length x) 2))
                    (list :not (enc (second x))))
                   ((and (eq (car x) 'ash) (= (length x) 3)
                         (integerp (third x)) (>= (third x) 0) (< (third x) width))
                    (list :shl (enc (second x)) (third x)))
                   ((and (eq (car x) 'ash) (= (length x) 3)
                         (integerp (third x)) (< (third x) 0) (< (- (third x)) width))
                    (let ((a (second x)) (k (- (third x))))
                      (cond
                        ((and (consp a) (eq (car a) 'wrap) (= (length a) 3)
                              (eql (second a) width))
                         (list :shr (enc (third a)) k))
                        ((and (consp a) (eq (car a) 'sext) (= (length a) 3)
                              (eql (second a) width))
                         (list :sar (enc (third a)) k))
                        (t (list :shr (enc a) k)))))
                   (t (intern-opaque x)))))
        (let ((se (enc expr)))
          (values se (coerce (nreverse opaque) 'vector))))))

  (defun stoke-simplify-sexpr (x width)
    "Remove trivial 1-op identities emitted by straight-line STOKE programs."
    (let ((mask (1- (ash 1 width))))
      (cond
        ((atom x) x)
        ((member (car x) '(:var :tmp)) x)
        ((eq (car x) :seq) x)
        (t
         (let ((op (car x))
               (args (mapcar (lambda (a) (stoke-simplify-sexpr a width)) (cdr x))))
           (let ((a (first args)) (b (second args)))
             (cond
               ((and (eq op :add) (eql b 0)) a)
               ((and (eq op :add) (eql a 0)) b)
               ((and (eq op :sub) (eql b 0)) a)
               ((and (eq op :sub) (equal a b)) 0)
               ((and (eq op :mul) (eql b 1)) a)
               ((and (eq op :mul) (eql a 1)) b)
               ((and (eq op :mul) (or (eql a 0) (eql b 0))) 0)
               ((and (eq op :or) (or (eql b 0) (equal a b))) a)
               ((and (eq op :or) (eql a 0)) b)
               ((and (eq op :and) (or (eql b mask) (equal a b))) a)
               ((and (eq op :and) (eql a mask)) b)
               ((and (eq op :and) (or (eql a 0) (eql b 0))) 0)
               ((and (eq op :xor) (eql b 0)) a)
               ((and (eq op :xor) (eql a 0)) b)
               ((and (eq op :xor) (equal a b)) 0)
               ((and (member op '(:shl :shr :sar)) (eql b 0)) a)
               (t (cons op args)))))))))

  (defun stoke-tmp-sym (idx)
    (intern (format nil "ST-T-~D" idx) :isel))

  (defun stoke-decode (sexpr opaque-vec &optional (width 64))
    "Decode a STOKE hit s-expression back into core vocabulary at WIDTH bits."
    (let ((sx (stoke-simplify-sexpr sexpr width)))
      (labels ((dec (x)
                 (cond
                   ((integerp x) (ldb (byte width 0) x))
                   ((atom x) x)
                   ((eq (car x) :var) (svref opaque-vec (second x)))
                   ((eq (car x) :tmp) (stoke-tmp-sym (second x)))
                   ((eq (car x) :seq)
                    (let ((binds (mapcar (lambda (pair)
                                           (list (stoke-tmp-sym (first pair))
                                                 (list 'wrap width (dec (second pair)))))
                                         (second x)))
                          (body (dec (third x))))
                      (list 'let* binds body)))
                   ((eq (car x) :add) (list '+ (dec (second x)) (dec (third x))))
                   ((eq (car x) :sub) (list '- (dec (second x)) (dec (third x))))
                   ((eq (car x) :mul) (list '* (dec (second x)) (dec (third x))))
                   ((eq (car x) :and) (list 'logand (dec (second x)) (dec (third x))))
                   ((eq (car x) :or)  (list 'logior (dec (second x)) (dec (third x))))
                   ((eq (car x) :xor) (list 'logxor (dec (second x)) (dec (third x))))
                   ((eq (car x) :neg) (list '- (dec (second x))))
                   ((eq (car x) :not) (list 'wrap width (list 'lognot (dec (second x)))))
                   ((eq (car x) :andn)
                    (list 'logand (list 'wrap width (list 'lognot (dec (second x))))
                          (dec (third x))))
                   ((eq (car x) :blsr)
                    (let ((a (dec (second x))))
                      ;; (src - 1) AND src, the order the manual's BLSR has: the cover matches a
                      ;; tile's body as written, and does not swap a LOGAND's operands
                      (if (stoke-simple-leaf-p a)
                          (list 'logand (list '- a 1) a)
                          (let ((v (intern "ST-BLSR" :isel)))
                            (list 'let (list (list v (list 'wrap width a)))
                                  (list 'logand (list '- v 1) v))))))
                   ((eq (car x) :blsi)
                    (let ((a (dec (second x))))
                      (if (stoke-simple-leaf-p a)
                          (list 'logand (list '- a) a)
                          (let ((v (intern "ST-BLSI" :isel)))
                            (list 'let (list (list v (list 'wrap width a)))
                                  (list 'logand (list '- v) v))))))
                   ((eq (car x) :blsmsk)
                    (let ((a (dec (second x))))
                      (if (stoke-simple-leaf-p a)
                          (list 'logxor (list '- a 1) a)
                          (let ((v (intern "ST-BLSMSK" :isel)))
                            (list 'let (list (list v (list 'wrap width a)))
                                  (list 'logxor (list '- v 1) v))))))
                   ((eq (car x) :shl)
                    (let ((b (dec (third x))))
                      (list 'ash (dec (second x)) (if (integerp b) b (list 'wrap width b)))))
                   ((eq (car x) :shr)
                    (let ((b (dec (third x))))
                      (if (integerp b)
                          (list 'ash (list 'wrap width (dec (second x))) (- b))
                          (list 'ash (list 'wrap width (dec (second x))) (list '- (list 'wrap width b))))))
                   ((eq (car x) :sar)
                    (let ((b (dec (third x))))
                      (if (integerp b)
                          (list 'ash (list 'sext width (dec (second x))) (- b))
                          (list 'ash (list 'sext width (dec (second x))) (list '- (list 'wrap width b))))))
                   ((eq (car x) :ltu)
                    (list 'if (list '< (list 'wrap width (dec (second x)))
                                       (list 'wrap width (dec (third x)))) 1 0))
                   ((eq (car x) :lts)
                    (list 'if (list '< (list 'sext width (dec (second x)))
                                       (list 'sext width (dec (third x)))) 1 0))
                   ((eq (car x) :eq)
                    (list 'if (list '= (list 'wrap width (dec (second x)))
                                       (list 'wrap width (dec (third x)))) 1 0))
                   ((eq (car x) :sel)
                    (list 'if (list '= (list 'wrap width (dec (second x))) 0)
                          (dec (fourth x)) (dec (third x))))
                   (t x))))
        (dec sx))))

  ;; ---- Deterministic point grid & core expression evaluator ----

  (defun stoke-initial-tests (np width &optional (npoints 24))
    "Build deterministic input tuples for NP parameters of WIDTH bits."
    (let ((mask (1- (ash 1 width)))
          (pts (and (<= 1 np 2) (member width '(8 16 32 64)) (snipdb-points np width))))
      (if pts
          (let ((k (min npoints 32)))
            (loop for i below k
                  collect (loop for j below np collect (ldb (byte width 0) (svref (svref pts j) i)))))
          (let* ((hi (ash 1 (1- width)))
                 (base (list 0 1 2 3 5 7 15 16 31 63 127 255
                             (logand #x5555555555555555 mask)
                             (logand #xAAAAAAAAAAAAAAAA mask)
                             hi (1- hi) (logxor mask 1) mask))
                 (nb (length base))
                 (st #x9E3779B97F4A7C15)
                 (out nil))
            (dotimes (i npoints (nreverse out))
              (push (loop for j below np
                          collect (if (< i nb)
                                      (ldb (byte width 0) (nth (mod (+ i (* j 5)) nb) base))
                                      (progn
                                        (setq st (ldb (byte 64 0)
                                                      (* (logxor st (ash st -12)) #x2545F4914F6CDD1D)))
                                        (ldb (byte width 0) st))))
                    out))))))

  (defun stoke-make-eval-fn (expr leaves width)
    "Compile a lambda evaluating core expression EXPR over LEAVES mod 2^WIDTH."
    (let* ((vars (loop for i below (length leaves)
                       collect (intern (format nil "STOKE-V-~D" i) :isel)))
           (body (sublis (mapcar #'cons leaves vars) expr :test #'equal))
           (fn (eval `(function (lambda ,vars (declare (ignorable ,@vars)) ,body)))))
      (lambda (ins)
        (let ((v (apply fn ins)))
          (unless (integerp v)
            (error "stoke: target expression returned non-integer ~S" v))
          (ldb (byte width 0) v)))))

  (defun stoke-expr-op-count (sexpr)
    (cond
      ((atom sexpr) 0)
      ((member (car sexpr) '(:var :tmp)) 0)
      (t (let ((s 1))
           (dolist (a (cdr sexpr) s)
             (incf s (stoke-expr-op-count a)))))))

  ;; ---- Main CEGIS STOKE search ----

  (defun stoke-search (target leaves width
                       &key (len 6) (steps *stoke-steps*) (nchains *stoke-nchains*)
                            (beta 1) (seed #x570CE123) (bmi1 t) (cmp-ops nil)
                            (op-costs nil) (backend *stoke-backend*)
                            (max-cegis 4) (init-inputs nil) (start-expr nil)
                            (reg-width nil) (fields nil) (slots nil) (isa nil))
    "Synthesize or optimize core expression TARGET over LEAVES at WIDTH bits
     using STOKE MCMC + SAT-based CEGIS verification (PROVE-SAME).
     Returns (values proved-expr cost-ticks stats-plist).
     PROVED-EXPR is NIL if no SAT-proved expression was found."
    (let* ((np (length leaves))
           (rw (or reg-width width))
           (ovec (coerce leaves 'vector))
           (eval-fn (stoke-make-eval-fn target leaves width))
           (in-pts (or init-inputs (stoke-initial-tests np width 24)))
           (tests (mapcar (lambda (ins) (cons ins (funcall eval-fn ins))) in-pts))
           (seen-pts (make-hash-table :test 'equal))
           (spec-wrap (list 'wrap width target))
           (enc-start (and start-expr
                           (multiple-value-bind (se sv) (stoke-encode start-expr width leaves)
                             (if (= (length sv) np) se nil))))
           (tot-prop 0) (tot-acc 0) (tot-zero 0)
           (rounds-run 0) (cex-added 0)
           (last-backend :cpu) (last-note "cpu"))
      (dolist (p in-pts)
        (setf (gethash p seen-pts) t))
      #+ctil
      (dotimes (round max-cegis
                (values nil nil
                        (list :proved nil :live-n 0
                              :proposals tot-prop :accepted tot-acc :zeros tot-zero
                              :rounds rounds-run :cex cex-added
                              :backend last-backend :backend-note last-note)))
        (incf rounds-run)
        (let* ((rseed (ldb (byte 64 0) (+ seed (* round #x9E3779B9))))
               (raw (%stoke-search width np tests enc-start len steps nchains
                                   beta rseed bmi1 cmp-ops op-costs backend))
               (hits (first raw))
               (props (second raw))
               (acc (third raw))
               (zeros (fourth raw))
               (bkw (fifth raw))
               (bnote (sixth raw))
               (round-cex 0))
          (incf tot-prop props)
          (incf tot-acc acc)
          (incf tot-zero zeros)
          (setq last-backend bkw last-note bnote)
          (dolist (h hits)
            (let* ((cand-body (stoke-decode (first h) ovec width))
                   (cand (list 'wrap width cand-body))
                   (pr (prove-same spec-wrap cand
                                   :fields fields :reg-width rw :slots slots :isa isa)))
              (cond
                ((eq (first pr) :proved)
                 (return-from stoke-search
                   (values cand (second h)
                           (list :proved t :live-n (third h)
                                 :proposals tot-prop :accepted tot-acc :zeros tot-zero
                                 :rounds rounds-run :cex cex-added
                                 :backend last-backend :backend-note last-note))))
                ((eq (first pr) :refuted)
                 (let* ((cex (second pr))
                        (pt (mapcar (lambda (lf)
                                      (let ((hit-val (assoc lf cex :test #'equal)))
                                        (ldb (byte width 0) (if hit-val (cdr hit-val) 0))))
                                    leaves)))
                   (unless (gethash pt seen-pts)
                     (setf (gethash pt seen-pts) t)
                     (setq tests (append tests (list (cons pt (funcall eval-fn pt)))))
                     (incf cex-added)
                     (incf round-cex)))))))
          ;; If we had no counterexample to refine against, only continue if no hits yet
          ;; and we have rounds left (new seed), otherwise stop when nothing changed.
          (when (and (null hits) (= round-cex 0) (>= round 1))
            (return (values nil nil
                            (list :proved nil :live-n 0
                                  :proposals tot-prop :accepted tot-acc :zeros tot-zero
                                  :rounds rounds-run :cex cex-added
                                  :backend last-backend :backend-note last-note))))))
      #-ctil
      (progn
        (declare (ignore enc-start tot-prop tot-acc tot-zero rounds-run cex-added
                         last-backend last-note spec-wrap ovec tests seen-pts))
        (values nil nil
                (list :proved nil :live-n 0 :proposals 0 :accepted 0 :zeros 0
                      :rounds 0 :cex 0 :backend :none :backend-note "ctil runtime not active")))))

  (defun stoke-optimize-expr (expr &key (width nil) (len nil) (steps *stoke-steps*)
                                        (nchains *stoke-nchains*) (beta 1)
                                        (seed #x570CE123) (bmi1 t) (cmp-ops nil)
                                        (op-costs nil) (backend *stoke-backend*)
                                        (max-cegis 4) (reg-width nil) (fields nil)
                                        (slots nil) (isa nil))
    "Optimize modular core expression EXPR (typically (wrap W body)) by seeding
     STOKE MCMC from EXPR and verifying the result with PROVE-SAME.
     Returns (values proved-expr cost-ticks stats-plist)."
    (let* ((w (or width
                  (and (consp expr) (eq (car expr) 'wrap) (= (length expr) 3)
                       (integerp (second expr)) (second expr))
                  64))
           (body (if (and (consp expr) (eq (car expr) 'wrap) (= (length expr) 3)
                          (eql (second expr) w))
                     (third expr)
                     expr)))
      (multiple-value-bind (se ovec) (stoke-encode body w)
        (let* ((leaves (coerce ovec 'list))
               (np (length leaves))
               (orig-ops (stoke-expr-op-count se))
               (use-len (or len (max 4 (min 12 (+ orig-ops 2))))))
          (if (or (= np 0) (> np 4))
              (values nil nil (list :proved nil :reason "unsupported leaf count"))
              (stoke-search (list 'wrap w body) leaves w
                            :len use-len :steps steps :nchains nchains :beta beta
                            :seed seed :bmi1 bmi1 :cmp-ops cmp-ops :op-costs op-costs
                            :backend backend :max-cegis max-cegis
                            :start-expr (list 'wrap w body)
                            :reg-width (or reg-width w) :fields fields
                            :slots slots :isa isa))))))

  (defun stoke-cover (expr &key (width nil) (kind :i64) (steps *stoke-steps*)
                                (nchains *stoke-nchains*) (seed #x570CE123)
                                (bmi1 t) (backend *stoke-backend*)
                                (reg-width 64) (fields nil) (slots nil) (isa nil))
    "Run STOKE optimization on EXPR, cover both original and STOKE candidate with
     the active host tiles (COVER / *PLAN-COST*), verify via PROVE-SAME, and return
     (values best-cost best-plan best-expr stats) picking the strictly cheaper plan.
     Each is covered in SIMP's normal form with its static choices lifted, as
     the plan search covers a write (COVER-STRATEGY): the tiles' bodies are in
     that form, so (wrap 64 (:reg ra)) is the leaf and (wrap 64 (logand ...))
     of 64-bit operands the LOGAND a tile has."
    (multiple-value-bind (orig-c orig-plan)
        (cover (static-split (simp expr)) kind nil (make-hash-table :test 'equal))
      (let ((orig-cost (and orig-c (if *plan-cost* (funcall *plan-cost* orig-plan kind) orig-c))))
        (multiple-value-bind (cand st-cost stats)
            (stoke-optimize-expr expr :width width :steps steps :nchains nchains
                                      :seed seed :bmi1 bmi1 :backend backend
                                      :reg-width reg-width :fields fields
                                      :slots slots :isa isa)
          (declare (ignore st-cost))
          (if (null cand)
              (values orig-cost orig-plan expr stats)
              (multiple-value-bind (new-c new-plan)
                  (cover (static-split (simp cand)) kind nil (make-hash-table :test 'equal))
                (let ((new-cost (and new-c (if *plan-cost* (funcall *plan-cost* new-plan kind) new-c))))
                  (if (and new-cost (or (null orig-cost) (< new-cost orig-cost)))
                      (values new-cost new-plan cand stats)
                      (values orig-cost orig-plan expr stats))))))))))
