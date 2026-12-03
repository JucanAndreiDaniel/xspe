;; The evaluator's C versions of the prover's gates and bit vectors (ctil's src/blast.c) against their Lisp
;; definitions, on random vectors of literals: inputs, gates over them, their negations and the constants, of 1 to
;; 70 bits, at random widths wanted. Each call is made twice in a fresh graph, by the C version and by the Lisp
;; definition: the same result and the same graph, node by node (each node's operands, in the order they were
;; made: what the clauses are written from). Then once in one graph, the C version first: the Lisp
;; definition after it finds every gate it asks for already made (BV-INPUT aside, whose inputs are new on every
;; call). Last, questions of the prover answered with
;; every native on and with every native off: the same answers, counterexamples included, and the same graphs.
(in-package :isel)
#-ctil (defun %natives (on) (declare (ignore on)) t)
#-ctil (defun %apply-lisp (name &rest args) (apply name args))
#-ctil (defun %aig-node (n) (and *aig-f0* (< n (length *aig-f0*)) (list (aref *aig-f0* n) (aref *aig-f1* n))))

(defvar *bl-seed* 9001)
(defun bl-rnd (n)
  (setq *bl-seed* (mod (+ (* *bl-seed* 1103515245) 12345) 2147483648))
  (mod (ash *bl-seed* -8) n))

(defun bl-lit (pool)
  "a literal: a constant, an input or a gate of POOL's, possibly negated"
  (let ((l (case (bl-rnd 8)
             (0 (bl-rnd 2))
             ((1 2 3) (nth (bl-rnd (length pool)) pool))
             (4 (aig-and (nth (bl-rnd (length pool)) pool) (nth (bl-rnd (length pool)) pool)))
             (5 (aig-xor (nth (bl-rnd (length pool)) pool) (nth (bl-rnd (length pool)) pool)))
             (t (nth (bl-rnd (length pool)) pool)))))
    (if (= (bl-rnd 3) 0) (logxor 1 l) l)))

(defun bl-vec (pool &optional (most 70))
  "a vector of literals, sometimes with a sign bit repeated"
  (let* ((n (1+ (bl-rnd most))) (v (make-array n)))
    (dotimes (i n) (setf (svref v i) (bl-lit pool)))
    (when (and (> n 2) (= (bl-rnd 3) 0))
      (loop for i from (- n 1 (bl-rnd n)) below n do (setf (svref v i) (svref v (1- n)))))
    v))

(defun bl-unsigned (pool bits)
  (let ((v (make-array (1+ bits) :initial-element 0)))
    (dotimes (i bits v) (setf (svref v i) (bl-lit pool)))))

(defun bl-need () (if (= (bl-rnd 3) 0) nil (1+ (bl-rnd 80))))

(defun bl-args (f seed)
  "F's arguments for SEED, made in the graph as it is"
  (setq *bl-seed* seed)
  (let* ((pool (loop repeat 12 collect (aig-input)))
         (v (lambda (&optional (most 70)) (bl-vec pool most))))
    (case f
      ((aig-and aig-or aig-xor) (list (bl-lit pool) (bl-lit pool)))
      (aig-mux (list (bl-lit pool) (bl-lit pool) (bl-lit pool)))
      (bv-bit (list (funcall v) (bl-rnd 80)))
      (bv-const (list (* (if (= (bl-rnd 2) 0) 1 -1) (+ (bl-rnd 1000) (ash (bl-rnd 1000) (bl-rnd 120))))))
      ((bv-trim bv-not bv-zerop bv-integer-length bv-logcount bv-unsigned) (list (funcall v)))
      ((bv-before lits-equal bv-eq bv-lt)
       (let ((a (funcall v))) (list a (if (= (bl-rnd 3) 0) (copy-seq a) (funcall v)))))
      (bv-input (list (bl-rnd 40)))
      (bv-low (list (funcall v) (bl-rnd 80)))
      (bv-sext (list (funcall v) (1+ (bl-rnd 80))))
      (bv-logic (list (nth (bl-rnd 3) (list #'aig-and #'aig-or #'aig-xor)) (funcall v) (funcall v) (bl-need)))
      (bv-add (list (funcall v) (funcall v) (bl-lit pool) (bl-need)))
      (bv-neg (list (funcall v) (bl-need)))
      (bv-sub (list (funcall v) (funcall v) (bl-need)))
      (bv-mul (list (funcall v 24) (funcall v 24) (bl-need)))
      (bv-mux (list (bl-lit pool) (funcall v) (funcall v) (bl-need)))
      (bv-shl-const (list (funcall v) (bl-rnd 80) (bl-need)))
      (bv-shr-const (list (funcall v) (bl-rnd 80)))
      ;; a count of up to 10 bits: past 8 in an exact context, the Lisp's refusal
      (bv-shl-var (list (funcall v) (bl-unsigned pool (1+ (bl-rnd 10))) (bl-need)))
      (bv-shr-var (list (funcall v) (bl-unsigned pool (1+ (bl-rnd 9))))))))

(defun bl-nodes () (first (aig-stats)))

(defun bl-call (f seed lisp)
  "-> F's result on SEED's arguments in a fresh graph, by its Lisp definition when LISP, and the nodes it made,
   each as its operands"
  (aig-reset)
  (let* ((args (bl-args f seed)) (before (bl-nodes))
         (r (catch 'unprovable (if lisp (apply #'%apply-lisp f args) (apply f args)))))
    (list r (loop for n from before below (bl-nodes) collect (%aig-node n)))))

(defparameter *bl-functions*
  '(aig-and aig-or aig-xor aig-mux bv-bit bv-const bv-trim bv-before bv-unsigned bv-input bv-low bv-sext bv-not
    bv-logic bv-add bv-neg bv-sub bv-mul bv-mux bv-eq bv-lt bv-zerop bv-shl-const bv-shr-const bv-shl-var
    bv-shr-var bv-integer-length bv-logcount lits-equal))

(let ((calls 0) (nodes 0) (same 0) (one-graph 0) (none-new 0) (refused 0) (differ nil))
  (dolist (f *bl-functions*)
    (dotimes (k 100)
      (let* ((seed (+ 7 (* 1000 k) (length (symbol-name f))))
             (c (bl-call f seed nil)) (l (bl-call f seed t)))
        (incf calls)
        (incf nodes (length (second c)))
        (when (and (consp (first c)) (eq (first (first c)) :unsupported)) (incf refused))
        (if (equalp c l) (incf same) (push (list f seed c l) differ))
        ;; one graph: the Lisp after the C version makes no node
        (unless (eq f 'bv-input)
          (incf one-graph)
          (aig-reset)
          (let* ((args (bl-args f seed)) (r (catch 'unprovable (apply f args))) (made (bl-nodes))
                 (r2 (catch 'unprovable (apply #'%apply-lisp f args))))
            (if (and (equalp r r2) (= made (bl-nodes)))
                (incf none-new)
                (push (list f seed :one-graph) differ)))))))
  (format t "~D calls of ~D functions, ~D nodes made, ~D refused by the Lisp (a shift count of over 8 bits):~%"
          calls (length *bl-functions*) nodes refused)
  (format t "  in fresh graphs, the same result and the same nodes both ways: ~D~%" same)
  (format t "  in one graph, the Lisp after the C version made no node: ~D of ~D~%" none-new one-graph)
  (dolist (d (reverse differ)) (format t "  DIFFERENT: ~S~%" d)))

;; questions of the prover, every native on and every native off
(defparameter *bl-questions*
  '(((ldb (byte 32 32) (* a b)) (ash (* a b) -32) ((a . 32) (b . 32)))
    ((wrap 64 (* a b)) (wrap 64 (* b a)) ((a . 64) (b . 64)))
    ((+ a b) (logior a b) ((a . 8) (b . 8)))
    ((ash a c) (* a (ash 1 c)) ((a . 16) (c . 4)))
    ((ash a (- c)) (ash (logand a #xffff) (- c)) ((a . 16) (c . 4)))
    ((min a b) (if (< a b) a b) ((a . 24) (b . 24)))
    ((logcount a) (logcount (logand a #xffff)) ((a . 16)))
    ((integer-length a) (integer-length (logior a 1)) ((a . 12)))
    ((dpb a (byte 8 4) b) (logior (logand b (lognot #xff0)) (ash (logand a #xff) 4)) ((a . 16) (b . 16)))
    ((- a b) (+ a (lognot b) 1) ((a . 33) (b . 33)))))

(dolist (q *bl-questions*)
  (destructuring-bind (x y fields) q
    (let* ((was (%natives t))
           (on (prove-same x y :fields fields)) (on-nodes (bl-nodes))
           (on-graph (loop for n below on-nodes collect (%aig-node n)))
           (off (progn (%natives nil) (prove-same x y :fields fields))) (off-nodes (bl-nodes))
           (off-graph (loop for n below off-nodes collect (%aig-node n))))
      (%natives was)
      ;; the answer's kind only: a counterexample is the solver's pick (ECL's reference solver may pick another)
      (format t "~S = ~S: ~S, ~:[NOT THE SAME~;the same~] with every native off (~D nodes ~:[and ~D~;both ways~])~%"
              x y (first on) (and (equal on off) (equal on-graph off-graph)) on-nodes (= on-nodes off-nodes) off-nodes))))
