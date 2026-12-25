;;;; corerules.lisp - core's identities (src/core/rules.lisp) proved, and SIMP's normal forms of a NOT of tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each identity of core's table is proved with PROVE-SAME: its pattern against its replacement, a variable
;;;; that is a test (an operand of NOT, AND, OR, B2I or of a choice) as (/= v 0) of a 64-bit field (both truth
;;;; values), any other a 64-bit field. A range identity is proved for every 64-bit bound, its WHEN aside.
;;;; Then SIMP of a guard written as "not (and kernel-mode in-range aligned)" (isel's address maps): no NOT
;;;; of a choice is left, and its range is one unsigned compare.

(in-package :isel)

(defun corerules-test-vars (pattern vars)
  "the VARS of PATTERN that are tests: an operand of NOT, AND, OR, B2I or of an IF"
  (let ((out nil))
    (labels ((walk (x)
               (when (consp x)
                 (when (member (car x) '(not and or b2i if))
                   (dolist (y (cdr x)) (when (member y vars) (pushnew y out))))
                 (mapc #'walk (cdr x)))))
      (walk pattern))
    out))

(defun corerules-width-vars (pattern vars)
  "the VARS of PATTERN used as a width parameter in (wrap w ...), (sext k ...), (add-overflow w ...), or (sub-overflow w ...)"
  (let ((out nil))
    (labels ((walk (x)
               (when (consp x)
                 (when (and (member (car x) '(wrap sext add-overflow sub-overflow)) (member (second x) vars))
                   (pushnew (second x) out))
                 (mapc #'walk (cdr x)))))
      (walk pattern))
    (nreverse out)))

(defun corerules-width-insts (wvars)
  "all assignments of WVARS to widths (8 16 32 64)"
  (let ((out (list nil)))
    (dolist (v wvars out)
      (setq out (loop for a in out
                      nconc (loop for w in '(8 16 32 64)
                                  collect (append a (list (cons v w)))))))))

(dolist (r *identities*)
  (destructuring-bind (name vars pattern replacement when simp cover &optional widths) r
    (declare (ignore simp cover))
    (let* ((tests (corerules-test-vars pattern vars))
           (wvars (corerules-width-vars pattern vars))
           (wrap-test (lambda (e) (if (and (consp e) (member (car e) '(not and or if < <= > >= = /=))) `(b2i ,e) e))))
      (if (null wvars)
          (let* ((al (mapcar (lambda (v)
                               (let ((g (assoc v widths)))
                                 (cons v (cond ((member v tests) `(/= ,v 0))
                                               ((and g (integerp (second g))) `(wrap ,(second g) ,v))
                                               (t v)))))
                             vars))
                 (res (prove-same (funcall wrap-test (sublis al pattern))
                                  (funcall wrap-test (sublis al replacement))
                                  :fields (mapcar (lambda (v) (cons v 64)) vars))))
            (format t "~(~A~): ~(~S~)~%" name (car res))
            (unless (eq (car res) :proved) (error "core identity ~A: ~S" name res)))
          (let ((ops (remove-if (lambda (v) (member v wvars)) vars))
                (mask-var (and (consp when) (eq (car when) 'core::identity-mask-within-p) (third when)))
                (mask-wvar (and (consp when) (eq (car when) 'core::identity-mask-within-p) (second when)))
                (ash-p (and (consp pattern) (eq (car pattern) 'ash))))
            (dolist (inst (corerules-width-insts wvars))
              (let* ((al (append inst
                                 (mapcar (lambda (v)
                                           (let* ((g (assoc v widths))
                                                  (gw (and g (if (integerp (second g))
                                                                 (second g)
                                                                 (cdr (assoc (second g) inst))))))
                                             (cons v (cond ((member v tests) `(/= ,v 0))
                                                           ((eq v mask-var)
                                                            (let ((mw (cdr (assoc mask-wvar inst))))
                                                              `(wrap ,(if ash-p (min mw 6) mw) ,v)))
                                                           (gw `(wrap ,gw ,v))
                                                           (ash-p `(wrap 64 ,v))
                                                           (t `(sext 72 ,v))))))
                                         ops)))
                     (lhs (funcall wrap-test (sublis al pattern)))
                     (rhs (funcall wrap-test (sublis al replacement)))
                     (res (prove-same (if ash-p `(wrap 64 ,lhs) lhs)
                                      (if ash-p `(wrap 64 ,rhs) rhs)
                                      :fields (mapcar (lambda (v) (cons v (if ash-p 64 72))) ops))))
                (unless (eq (car res) :proved)
                  (error "core identity ~A (~S): ~S" name inst res))))
            (format t "~(~A~): :proved~%" name))))))

(let* ((va '(wrap 64 (+ (:reg rs) (sext 16 imm))))
       (guard `(b2i (not (if (if (/= (logand (:reg st) 6) 0) (/= (logand (:reg st) 6) 0)
                                 (= (logand (:reg st) 24) 0))
                             (if (if (<= #xFFFFFFFF80000000 ,va) (<= ,va #xFFFFFFFFBFFFFFFF) nil)
                                 (= (logand ,va 3) 0)
                                 nil)
                             nil))))
       (s (simp guard)))
  (format t "simp of the guard: ~S~%" s)
  (when (mentions-p s '(not)) (error "a NOT is left: ~S" s))
  (unless (mentions-p s '(>=)) (error "the range is not one unsigned compare: ~S" s))
  (let ((res (prove-same guard s :fields '((imm . 16)))))
    (format t "the guard and its normal form: ~(~S~)~%" (car res))
    (unless (eq (car res) :proved) (error "the guard's normal form: ~S" res))))
