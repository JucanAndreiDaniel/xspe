;;;; host-cmp.lisp - one SAT-proved derivation of compare tiles from flag producers and consumers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Replaces per-host sample-only compare derivations (a64, a64vec, ppc, x86/i386): reads flag
;;;; register width and field bit offsets from DEFREGS, composes producer flag writes with consumer
;;;; predicates, prefilters on deterministic samples (keeping core:*undefined* unchanged), and
;;;; SAT-proves every emitted match via PROVE-SAME.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(cmp-flag-spec cmp-flag-extract-sub cmp-pack-flag-write cmp-int-samples
            cmp-ieee-samples cmp-ieee-candidates cmp-ieee-assume cmp-prove-pred
            cmp-match-consumers cmp-match-candidate)))

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defun cmp-flag-spec (isa reg-name &key field-base)
    "-> (values width base-lsb regfile) for flag register REG-NAME on ISA from DEFREGS."
    (let ((rf (core:regs-file isa reg-name)))
      (if field-base
          (multiple-value-bind (w pos) (core::field-spec rf field-base) (values w pos rf))
          (values (core:rf-width rf) 0 rf))))

  (defun cmp-flag-extract-sub (isa reg-name reg-sym field-names &key field-base)
    "SUBLIS alist mapping (:flag REG-NAME f) reads to bit extracts of REG-SYM from DEFREGS."
    (multiple-value-bind (bw base-lsb rf) (cmp-flag-spec isa reg-name :field-base field-base)
      (declare (ignore bw))
      (append (loop for f in field-names
                    for spec = (core::rf-field rf f)
                    for w = (third spec) for bit = (- (second spec) base-lsb)
                    collect (cons (list :flag reg-name f)
                                  (if (= w 1) `(bit-at ,reg-sym ,bit) `(bit-field ,reg-sym ,bit ,w))))
              (list (cons (list :rf reg-name) reg-sym)))))

  (defun cmp-pack-flag-write (isa reg-name writes field-names &key field-base)
    "Extract whole-register or packed DEFREGS field write for REG-NAME from symexec WRITES, or nil."
    (multiple-value-bind (bw base-lsb rf) (cmp-flag-spec isa reg-name :field-base field-base)
      (declare (ignore bw))
      (cond ((and (= (length writes) 1) (equal (caar writes) (list :place (list :rf reg-name)))
                  (not (eq (cdar writes) :unknown)))
             (cdar writes))
            ((= (length writes) (length field-names))
             (let ((terms nil))
               (dolist (f field-names)
                 (let ((e (cdr (assoc (list :place (list :flag reg-name f)) writes :test #'equal))))
                   (when (or (null e) (eq e :unknown)) (return-from cmp-pack-flag-write nil))
                   (let* ((spec (core::rf-field rf f)) (w (third spec)) (bit (- (second spec) base-lsb)))
                     (push (if (= bit 0) `(wrap ,w ,e) `(ash (wrap ,w ,e) ,bit)) terms))))
               (if (= (length terms) 1) (first terms) `(logior ,@(nreverse terms))))))))

  (defun cmp-int-samples (w &key bmask (nrand 48) (seed 1))
    "Deterministic edge + LCG random (a b) sample lists at width W."
    (let* ((mask (1- (ash 1 w))) (bm (or bmask mask)) (pairs nil) (s seed)
           (edge (list 0 1 2 3 7 15 #xFF #xFFF (1- (ash 1 (1- w))) (ash 1 (1- w))
                       (1+ (ash 1 (1- w))) (logand (- 2) mask) mask))
           (xs (remove-duplicates (mapcar (lambda (v) (logand v mask)) edge)))
           (ys (remove-duplicates (mapcar (lambda (v) (logand v bm)) edge))))
      (dolist (a xs) (dolist (b ys) (push (list a b) pairs)))
      (dotimes (k nrand pairs)
        (setq s (logand (+ (* s 6364136223846793005) 1442695040888963407) #xFFFFFFFFFFFFFFFF))
        (let ((a (logand s mask)))
          (setq s (logand (+ (* s 6364136223846793005) 1442695040888963407) #xFFFFFFFFFFFFFFFF))
          (push (list a (logand s bm)) pairs)))))

  (defun cmp-ieee-samples (fmt)
    "Edge-value (a b) sample pairs for IEEE format FMT (:f32 or :f64)."
    (let ((pool (if (eq fmt :f32)
                    '(#x00000000 #x80000000 #x3F800000 #xBF800000 #x40000000
                      #x7F800000 #xFF800000 #x7FC00001 #x7F800001)
                    '(#x0000000000000000 #x8000000000000000 #x3FF0000000000000
                      #xBFF0000000000000 #x4000000000000000 #x7FF0000000000000
                      #xFFF0000000000000 #x7FF8000000000001 #x7FF0000000000001))))
      (loop for a in pool append (loop for b in pool collect (list a b)))))

  (defun cmp-ieee-candidates (fmt a b)
    "Canonical IEEE 754 scalar comparison predicates for format FMT over A and B."
    (list `(= (feq ,fmt ,a ,b) 1) `(= (flt ,fmt ,a ,b) 1) `(= (fle ,fmt ,a ,b) 1)
          `(= (flt ,fmt ,b ,a) 1) `(= (fle ,fmt ,b ,a) 1) `(= (funord ,fmt ,a ,b) 1)))

  (defun cmp-ieee-assume (fmt a b)
    "IEEE 754 §5.11 trichotomy, mutual exclusion, and <= decomposition for (FMT A B)."
    (let ((un `(funord ,fmt ,a ,b)) (lt `(flt ,fmt ,a ,b)) (gt `(flt ,fmt ,b ,a))
          (eq `(feq ,fmt ,a ,b)) (le `(fle ,fmt ,a ,b)) (ge `(fle ,fmt ,b ,a)))
      `(and (or (= ,un 1) (= ,lt 1) (= ,gt 1) (= ,eq 1))
            (not (and (= ,lt 1) (= ,gt 1))) (not (and (= ,lt 1) (= ,eq 1)))
            (not (and (= ,gt 1) (= ,eq 1)))
            (= ,le (if (or (= ,lt 1) (= ,eq 1)) 1 0))
            (= ,ge (if (or (= ,gt 1) (= ,eq 1)) 1 0)))))

  (defun cmp-prove-pred (composed cand &key fields (reg-width 64) assume isa)
    (eq (car (prove-same `(b2i ,composed) `(b2i ,cand)
                         :fields fields :reg-width reg-width :assume assume :isa isa))
        :proved))

  (defun cmp-match-consumers (flag-expr consumers candidates
                              &key params reg-sym sample-pairs fields (reg-width 64) assume isa (prove t))
    "For each candidate C, find the first consumer (CID . PRED) whose composed predicate
     agrees on SAMPLE-PAIRS and passes SAT proof. Returns ((cand cid composed-pred) ...)."
    (let* ((flag-fn (eval `(function (lambda ,params ,flag-expr))))
           (fvals (mapcar (lambda (ab) (apply flag-fn ab)) sample-pairs))
           (pfns (mapcar (lambda (cp) (cons (car cp) (eval `(function (lambda (,reg-sym) (if ,(cdr cp) 1 0)))))) consumers))
           (out nil))
      (dolist (c candidates (nreverse out))
        (let* ((cfn (eval `(function (lambda ,params (if ,c 1 0)))))
               (cvals (mapcar (lambda (ab) (apply cfn ab)) sample-pairs)))
          (dolist (pf pfns)
            (when (every #'= cvals (mapcar (cdr pf) fvals))
              (let ((composed (subst flag-expr reg-sym (cdr (assoc (car pf) consumers)))))
                (when (or (not prove) (cmp-prove-pred composed c :fields fields :reg-width reg-width :assume assume :isa isa))
                  (push (list c (car pf) composed) out)
                  (return)))))))))

  (defun cmp-match-candidate (flag-alist cond params sample-pairs candidates
                              &key fields (reg-width 64) assume isa (prove t) prove-sub free-p bad-p)
    "Substitute FLAG-ALIST into COND, prefilter CANDIDATES on SAMPLE-PAIRS keeping core:*undefined*
     unchanged, and return the first candidate passing SAT proof (or nil)."
    (let ((composed (sublis flag-alist cond)))
      (when (and (not (and free-p (funcall free-p composed))) (not (and bad-p (funcall bad-p composed))))
        (let* ((core:*undefined* core:*undefined*)
               (fn (eval `(function (lambda ,params (if ,composed 1 0)))))
               (want (mapcar (lambda (ab) (apply fn ab)) sample-pairs))
               (pcomp (if prove-sub (sublis prove-sub composed) composed)))
          (dolist (c candidates nil)
            (let ((g (eval `(function (lambda ,params (if ,c 1 0))))))
              (when (and (loop for ab in sample-pairs for v in want always (= v (apply g ab)))
                         (or (not prove) (cmp-prove-pred pcomp (if prove-sub (sublis prove-sub c) c)
                                                         :fields fields :reg-width reg-width :assume assume :isa isa)))
                (return c)))))))))
