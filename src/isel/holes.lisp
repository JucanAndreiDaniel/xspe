;;;; holes.lisp - constant-hole template solvers, GF(2) affine solver,
;;;; pext/pdep, snippet DB lookup, and SAT-hole CEGIS synthesis
;;;; (port of ucas src/find.c & src/cf_synth.c).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ISA-neutral interface to ctil's C hole/snippet engine (tools/ctil/src/holes.c),
;;;; plus SYNTH-SAT-HOLES which solves arbitrary (:hole name width) sketches by
;;;; counterexample-guided inductive synthesis (CEGIS) using PROVE.LISP's AIG/CDCL
;;;; solver and verifies every synthesized candidate for ALL inputs via PROVE-SAME.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(holes-solve-const holes-gf2-affine holes-gf2-eval
            snipdb-build snipdb-points snipdb-lookup snipdb-lookup-holes
            synth-sat-holes synth-snip-candidates synth-holes-candidates
            *synth-holes-enabled*)))

  (defvar *synth-holes-enabled* t
    "When non-nil, SYNTH-COVER tries constant-hole templates and snippet DB
     lookup before level-2 tile enumeration (every candidate still SAT-proved).")

  ;; ---- Common Lisp fallbacks (#-ctil) ----

  (defun holes-lisp-gf2-eval (x mat imm)
    (let ((out 0))
      (dotimes (i 8 (logxor out (logand imm 255)))
        (let* ((row (logand (ash mat (- (* 8 (- 7 i)))) 255))
               (p (logand row x)))
          (when (oddp (logcount p))
            (setq out (logior out (ash 1 i))))))))

  (defun holes-lisp-gf2-affine (lut256)
    (let* ((v (if (vectorp lut256) lut256 (coerce lut256 'vector)))
           (c0 (logand (svref v 0) 255))
           (cols (make-array 8 :initial-element 0))
           (mat 0))
      (dotimes (j 8)
        (setf (svref cols j) (logand (logxor (svref v (ash 1 j)) c0) 255)))
      (dotimes (i 8)
        (let ((row 0))
          (dotimes (j 8)
            (when (logbitp i (svref cols j))
              (setq row (logior row (ash 1 j)))))
          (setq mat (logior mat (ash row (* 8 (- 7 i)))))))
      (dotimes (x 256 (cons mat c0))
        (unless (= (holes-lisp-gf2-eval x mat c0) (logand (svref v x) 255))
          (return nil)))))

  ;; ---- wrappers over C primitives ----

  (defun holes-solve-const (col target width)
    "Solve constant-hole templates (xor, and, or, affine, pext, pdep) relating
     sample vector COL to TARGET at WIDTH bits."
    #+ctil (%holes-solve-const col target width)
    #-ctil (declare (ignore col target width))
    #-ctil nil)

  (defun holes-gf2-affine (lut256)
    "Given 256-entry byte table LUT256, return (mat . imm) for exact GF2P8AFFINEQB
     mapping or NIL if the byte function is not GF(2)-affine."
    #+ctil (%holes-gf2-affine lut256)
    #-ctil (holes-lisp-gf2-affine lut256))

  (defun holes-gf2-eval (x mat imm)
    "Evaluate GF2P8AFFINEQB on byte X with 8x8 matrix MAT and xor byte IMM."
    #+ctil (%holes-gf2-eval x mat imm)
    #-ctil (holes-lisp-gf2-eval x mat imm))

  (defun snipdb-build (nin width &key (max-cost 2) (bmi1 t))
    "Build or retrieve cached C snippet DB for NIN inputs, WIDTH bits, MAX-COST."
    #+ctil (%snipdb-build nin width max-cost bmi1)
    #-ctil (declare (ignore nin width max-cost bmi1))
    #-ctil nil)

  (defun snipdb-points (nin width)
    "Return deterministic 32-point test grid for NIN inputs of WIDTH bits."
    #+ctil (%snipdb-points nin width)
    #-ctil (declare (ignore nin width))
    #-ctil nil)

  (defun snipdb-lookup (handle target-col)
    "O(1) exact column lookup in snippet DB HANDLE -> (feg-expr . cost) or NIL."
    #+ctil (%snipdb-lookup handle target-col)
    #-ctil (declare (ignore handle target-col))
    #-ctil nil)

  (defun snipdb-lookup-holes (handle target-col &key (max-hits 8))
    "Lookup exact + constant-hole fits in snippet DB HANDLE -> list of (feg-expr cost kind)."
    #+ctil (%snipdb-lookup-holes handle target-col max-hits)
    #-ctil (declare (ignore handle target-col max-hits))
    #-ctil nil)

  ;; ---- SAT-hole sketch CEGIS solver (port of ucas/src/cf_synth.c) ----

  (defun holes-collect-sketch (sketch)
    "Extract (:hole name width) markers from SKETCH -> (values plain-sketch hole-fields)."
    (let ((holes nil))
      (labels ((walk (x)
                 (cond
                   ((atom x) x)
                   ((and (eq (car x) :hole) (= (length x) 3) (symbolp (second x)) (integerp (third x)))
                    (unless (assoc (second x) holes)
                      (push (cons (second x) (third x)) holes))
                    (second x))
                   ((member (car x) '(quote byte)) x)
                   (t (cons (car x) (mapcar #'walk (cdr x)))))))
        (let ((plain (walk sketch)))
          (values plain (nreverse holes))))))

  (defun holes-subst-syms (expr alist)
    "Substitute symbols in EXPR according to ALIST ((sym . val) ...)."
    (cond
      ((symbolp expr)
       (let ((hit (assoc expr alist)))
         (if hit (cdr hit) expr)))
      ((atom expr) expr)
      ((member (car expr) '(quote byte)) expr)
      (t (cons (car expr) (mapcar (lambda (y) (holes-subst-syms y alist)) (cdr expr))))))

  (defun holes-initial-cexes (inputs assume)
    "Build 4 deterministic starting counterexamples over INPUTS ((sym . w) ...)."
    (let* ((names (mapcar #'car inputs))
           (pred (when assume
                   (eval `(function (lambda ,names (declare (ignorable ,@names)) ,assume)))))
           (st 11400714819323198485)
           (m64 (1- (ash 1 64)))
           (out nil))
      (labels ((next-u64 ()
                 (setq st (logand (logxor st (ash st 13)) m64))
                 (setq st (logand (logxor st (ash st -7)) m64))
                 (setq st (logand (logxor st (ash st 17)) m64))
                 st)
               (edge-val (k w)
                 (let ((m (1- (ash 1 w))))
                   (case k
                     (0 0)
                     (1 1)
                     (2 m)
                     (3 (ash 1 (1- w)))
                     (t (logand (next-u64) m))))))
        (dotimes (k 32)
          (when (>= (length out) 4) (return))
          (let ((row (loop for (nm . w) in inputs
                           for idx from 0
                           collect (cons nm (edge-val (+ k idx) w)))))
            (when (or (null pred) (apply pred (mapcar #'cdr row)))
              (unless (member row out :test #'equal)
                (push row out))))))
      (nreverse out)))

  (defun synth-sat-holes (spec sketch inputs width &key (max-iters 16)
                                                        (sat-budget 20000)
                                                        (verify-budget 50000)
                                                        assume)
    "Synthesize concrete constant values for every (:hole name hw) in SKETCH so
     that (wrap WIDTH filled-sketch) == (wrap WIDTH SPEC) for ALL values of INPUTS
     ((sym . iw) ...) satisfying ASSUME.
     Uses CDCL SAT to solve holes on a growing counterexample set and PROVE-SAME
     to verify on the entire input domain.
     Returns (values filled-expr hole-alist iters) on proof, or (values nil status iters)."
    (multiple-value-bind (plain-sketch hole-fields) (holes-collect-sketch sketch)
      (let* ((in-names (mapcar #'car inputs))
             (spec-fn (eval `(function (lambda ,in-names (declare (ignorable ,@in-names)) ,spec))))
             (cexes (holes-initial-cexes inputs assume)))
        (when (null cexes)
          (return-from synth-sat-holes (values nil :no-samples 0)))
        (dotimes (iter max-iters (values nil :max-iters max-iters))
          (let ((hole-alist nil)
                (sat-status nil))
            (if (null hole-fields)
                (setq sat-status :sat hole-alist nil)
                ;; Solve holes on all current counterexamples via AIG + CDCL SAT
                (let ((*prove-budget* sat-budget))
                  (let ((res
                         (with-prover (hole-fields 64 nil nil)
                           (let ((conj 1))
                             (dolist (cx cexes)
                               (let* ((want (ldb (byte width 0) (apply spec-fn (mapcar #'cdr cx))))
                                      (inst (holes-subst-syms plain-sketch cx))
                                      (v-got (blast (list 'wrap width inst) nil width))
                                      (v-want (bv-const want)))
                                 (setq conj (aig-and conj (bv-eq v-got v-want)))))
                             (let ((st (aig-sat conj sat-budget)))
                               (if (eq st :sat)
                                   (cons :sat
                                         (loop for (hn . hw) in hole-fields
                                               for cell = (assoc hn *prove-inputs* :test #'equal)
                                               collect (cons hn (if cell
                                                                    (ldb (byte hw 0) (bv-value (cdr cell)))
                                                                    0))))
                                   (list st)))))))
                    (setq sat-status (car res))
                    (when (eq sat-status :sat)
                      (setq hole-alist (cdr res))))))
            (unless (eq sat-status :sat)
              (return-from synth-sat-holes (values nil sat-status (1+ iter))))
            ;; Verify filled sketch for ALL inputs via PROVE-SAME
            (let* ((filled (holes-subst-syms plain-sketch hole-alist))
                   (*prove-budget* verify-budget)
                   (ver (prove-same (list 'wrap width spec) (list 'wrap width filled)
                                    :fields inputs :assume assume)))
              (cond
                ((eq (car ver) :proved)
                 (return-from synth-sat-holes (values filled hole-alist (1+ iter))))
                ((eq (car ver) :refuted)
                 (when (null hole-fields)
                   (return-from synth-sat-holes (values nil :refuted (1+ iter))))
                 (let* ((cex-raw (second ver))
                        (new-cx (loop for (nm . w) in inputs
                                      for hit = (assoc nm cex-raw :test #'equal)
                                      collect (cons nm (if hit (ldb (byte w 0) (cdr hit)) 0)))))
                   (if (member new-cx cexes :test #'equal)
                       (return-from synth-sat-holes (values nil :stalled (1+ iter)))
                       (setq cexes (append cexes (list new-cx))))))
                (t
                 (return-from synth-sat-holes (values nil (car ver) (1+ iter)))))))))))

  ;; ---- snippet DB candidate lookup for core expressions ----

  (defun synth-snip-candidates (spec leaves width &key (max-cost 2) (max-hits 8))
    "Evaluate core expression SPEC over LEAVES (1 or 2 dynamic leaves) on the
     32 deterministic snippet DB points and return decoded candidate
     (core-expr cost kind) entries from the cached C snippet DB."
    (let ((nin (length leaves)))
      (when (and (<= 1 nin 2) (member width '(8 16 32 64)))
        (let* ((db (snipdb-build nin width :max-cost max-cost :bmi1 t))
               (pts (and db (snipdb-points nin width))))
          (when (and db pts)
            (let* ((vars (loop for i below nin collect (intern (format nil "SNIP-V-~D" i) :isel)))
                   (body (sublis (mapcar #'cons leaves vars) spec :test #'equal))
                   (fn (eval `(function (lambda ,vars (declare (ignorable ,@vars)) ,body))))
                   (tcol (make-array 32 :initial-element 0))
                   (ovec (coerce leaves 'vector)))
              (dotimes (i 32)
                (let* ((args (loop for j below nin collect (svref (svref pts j) i)))
                       (val (apply fn args)))
                  (unless (integerp val) (return-from synth-snip-candidates nil))
                  (setf (svref tcol i) (ldb (byte width 0) val))))
              (loop for hit in (snipdb-lookup-holes db tcol :max-hits max-hits)
                    collect (list (list 'wrap width (feg-decode (first hit) ovec width))
                                  (second hit)
                                  (third hit)))))))))

  (defun holes-signed-imm (k width)
    "If unsigned WIDTH-bit constant K has top bit set and fits signed 32-bit,
     return its negative signed value so x86 IMM32 forms match directly."
    (let* ((half (ash 1 (1- width)))
           (full (ash 1 width))
           (s (if (>= k half) (- k full) k)))
      (if (and (>= s (- (ash 1 31))) (< s (ash 1 31))) s k)))

  (defun holes-splice-val (plan val-plan)
    (cond ((null plan) nil)
          ((eq (car plan) :leaf)
           (if (equal (second plan) '(:hole-val)) val-plan plan))
          ((eq (car plan) :static)
           (list :static (second plan)
                 (holes-splice-val (third plan) val-plan)
                 (holes-splice-val (fourth plan) val-plan)))
          (t (list* (first plan) (second plan) (third plan) (fourth plan)
                    (mapcar (lambda (c) (holes-splice-val c val-plan)) (cddddr plan))))))

  (defun holes-cover-with-val (expr vplan vcost)
    "Cover EXPR where (:HOLE-VAL) stands for a value with plan VPLAN and cost VCOST
     -> (values cost spliced-plan) or nil."
    (let* ((leaf-p *leaf-p*) (leaf-cost *leaf-cost*) (plan-cost *plan-cost*)
           (*leaf-p* (lambda (e kind leaves)
                       (if (equal e '(:hole-val)) (eq kind :i64) (funcall leaf-p e kind leaves))))
           (*leaf-cost* (lambda (e kind)
                          (if (equal e '(:hole-val)) vcost (funcall leaf-cost e kind))))
           (*plan-cost* (and plan-cost
                             (lambda (plan &optional (kind :i64))
                               (funcall plan-cost (holes-splice-val plan vplan) kind)))))
      (multiple-value-bind (c plan) (cover expr :i64 nil (make-hash-table :test 'equal))
        (when c
          (let ((sp (holes-splice-val plan vplan)))
            (values (if plan-cost (funcall plan-cost sp :i64) c) sp))))))

  (defun synth-holes-candidates (spec leaves fields val-tuples target width bound)
    "Propose candidate (cost . plan) pairs via constant-hole templates on starting
     VAL-TUPLES ((plan cost sig) ...) and cached C snippet DB lookup.
     Caller verifies every candidate by SAT."
    (let ((out nil) (seen-plans (make-hash-table :test 'equal)))
      (flet ((record (c plan)
               (when (and c (< c bound) (not (gethash plan seen-plans)))
                 (setf (gethash plan seen-plans) t)
                 (push (cons c plan) out))))
        ;; 1. Constant-hole templates around each starting pool value
        (dolist (vt val-tuples)
          (destructuring-bind (vplan vcost vsig) vt
            (let ((fits (holes-solve-const vsig target width)))
              (dolist (fit fits)
                (let ((exprs
                       (case (first fit)
                         (:xor (let ((k (holes-signed-imm (second fit) width)))
                                 (list (list 'wrap width (list 'logxor '(:hole-val) k)))))
                         (:and (let ((k (holes-signed-imm (second fit) width)))
                                 (list (list 'wrap width (list 'logand '(:hole-val) k)))))
                         (:or  (let ((k (holes-signed-imm (second fit) width)))
                                 (list (list 'wrap width (list 'logior '(:hole-val) k)))))
                         (:affine
                          (let* ((a (second fit)) (b (third fit))
                                 (m (1- (ash 1 width)))
                                 (sa (holes-signed-imm a width))
                                 (sb (holes-signed-imm b width))
                                 (mul-part (cond ((= a 1) '(:hole-val))
                                                 ((= a m) '(- (:hole-val)))
                                                 (t (list '* '(:hole-val) sa)))))
                            (list (list 'wrap width
                                        (cond ((= b 0) mul-part)
                                              ((= a m) (list '- sb '(:hole-val)))
                                              (t (list '+ mul-part sb))))))))))
                  (dolist (ex exprs)
                    (multiple-value-bind (c plan) (holes-cover-with-val ex vplan vcost)
                      (record c plan))))))))
        ;; 2. O(1) snippet DB + hole lookup for 1- or 2-leaf pure integer specs
        (when (and (null fields) (<= 1 (length leaves) 2) (member width '(8 16 32 64)))
          (dolist (cand (synth-snip-candidates spec leaves width :max-cost 2 :max-hits 6))
            (let* ((ex (first cand))
                   (dex (fuse-simplify-demanded ex)))
              (dolist (e (if (equal dex ex) (list ex) (list dex ex)))
                (multiple-value-bind (c plan) (cover e :i64 nil (make-hash-table :test 'equal))
                  (record c plan)))))))
      (stable-sort out #'< :key #'car)))
