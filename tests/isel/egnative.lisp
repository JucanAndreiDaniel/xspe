;; The evaluator's C versions of the e-graph's functions (ctil's src/egraph.c) against their Lisp
;; definitions: the same random e-graphs built, saturated and read both ways, every answer compared,
;; the values each accessor returns and the order of each list included.
(in-package :isel)
#-ctil (defun %natives (on) (declare (ignore on)) t)

(defvar *eg-seed* 4242)
(defun eg-rnd (n) (setq *eg-seed* (mod (+ (* *eg-seed* 1103515245) 12345) 2147483648)) (mod (ash *eg-seed* -8) n))

(defun eg-random-expr (depth)
  (if (or (= depth 0) (= (eg-rnd 4) 0))
      (case (eg-rnd 3)
        (0 (list :reg (nth (eg-rnd 3) '(isa.ppc::ra isa.ppc::rb isa.ppc::rs))))
        (1 (nth (eg-rnd 6) '(0 1 2 7 32 255)))
        (t (list :reg 'isa.ppc::rt)))
      (let ((a (eg-random-expr (1- depth))) (b (eg-random-expr (1- depth))))
        (case (eg-rnd 9)
          (0 `(+ ,a ,b)) (1 `(- ,a ,b)) (2 `(logand ,a ,b)) (3 `(logior ,a ,b)) (4 `(logxor ,a ,b))
          (5 `(lognot ,a)) (6 `(wrap ,(nth (eg-rnd 3) '(8 32 64)) ,a)) (7 `(ash ,a ,(eg-rnd 4)))
          (t `(+ ,a ,b ,(eg-random-expr 0)))))))

(defparameter *eg-patterns*
  '(((+ a b) (a b)) ((logand (lognot a) b) (a b)) ((wrap w x) (w x)) ((ash x 1) (x)) (7 ()) (:reg ())))

(defun eg-hook (pat term vars b)
  "a unify hook that binds the pattern's first variable not yet bound to the term, for a static class"
  (declare (ignore pat))
  (let ((v (find-if-not (lambda (x) (assoc x b)) vars)))
    (if v (list (cons v term)) :none)))

(defun eg-workload (n)
  "N random e-graphs saturated, and all they answer"
  (setq *eg-seed* 4242)
  (loop repeat n
        collect (let* ((g (eg-new :fields '((imm . 16))))
                       (roots (loop repeat (1+ (eg-rnd 3)) collect (eg-add g (eg-random-expr 3)))))
                  (when (cdr roots) (eg-union g (first roots) (second roots)))
                  (eg-add g '(+ imm (:reg isa.ppc::ra)))
                  (let ((rounds (eg-saturate g :rounds 3 :limit 400)))
                    (list rounds (eg-stats g) (eg-classes g)
                          (mapcar (lambda (c)
                                    (list c (eg-term g c) (multiple-value-list (eg-const g c))
                                          (multiple-value-list (eg-uwidth g c)) (multiple-value-list (eg-static-p g c))
                                          (eg-class-nodes g c) (eg-find g c)
                                          (mapcar (lambda (p) (ematch g (first p) c (second p) nil)) *eg-patterns*)
                                          (let ((*unify-hook* #'eg-hook))
                                            (mapcar (lambda (p) (tmatch g (first p) c (second p) nil)) *eg-patterns*))
                                          (eg-op-classes g '+)))
                                  (eg-classes g)))))))

(let* ((native (progn (%natives t) (eg-workload 60)))
       (lisp (progn (%natives nil) (prog1 (eg-workload 60) (%natives t))))
       (differ (count nil (mapcar #'equal native lisp))))
  (format t "~D e-graphs, ~D classes, ~D matches: ~D differ between the C versions and the Lisp~%"
          (length native) (reduce #'+ (mapcar (lambda (x) (length (third x))) native))
          (reduce #'+ (mapcar (lambda (x) (reduce #'+ (mapcar (lambda (c) (reduce #'+ (mapcar #'length (eighth c)))) (fourth x))))
                              native))
          differ))
