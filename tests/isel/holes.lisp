;; CEGIS with SAT holes, GF(2) affine solver, constant-hole templates,
;; and O(1) snippet DB (tools/ctil/src/holes.c, src/isel/holes.lisp, synth.lisp):
;; 1. GF(2) affine C-vs-CL differential check (bit-reverse, AES affine, nonlinear reject).
;; 2. Constant-hole template solver (xor, and, or, affine, pext, pdep).
;; 3. Snippet DB O(1) lookup + hole synthesis.
;; 4. SAT-hole CEGIS (SYNTH-SAT-HOLES): affine holes, bit-blend masks, magic
;;    division-by-3 multiplier (verified via Piece 3 BV-DIVREM), and CEGIS
;;    refutation of a sketch that agrees on initial points but fails globally.
;; 5. End-to-end SYNTH-COVER with *SYNTH-HOLES-ENABLED* T vs NIL on hidden-constant
;;    specs, every synthesized x86 plan SAT-proved via PROVE-SAME.
(in-package :isel)
(setq *print-pretty* nil)

;; 1. GF(2) affine C vs CL reference
(let ((diffs 0) (checked 0))
  (labels ((make-lut (fn)
             (let ((v (make-array 256 :initial-element 0)))
               (dotimes (x 256 v) (setf (svref v x) (logand (funcall fn x) 255)))))
           (rol8 (x k) (logand (logior (ash x k) (ash x (- k 8))) 255))
           (bitrev8 (x)
             (let ((r 0))
               (dotimes (i 8 r)
                 (when (logbitp i x) (setq r (logior r (ash 1 (- 7 i)))))))))
    (dolist (fn (list #'identity
                      #'bitrev8
                      (lambda (x) (logxor x (rol8 x 1) (rol8 x 2) (rol8 x 3) (rol8 x 4) #x63))
                      (lambda (x) (logxor (rol8 x 3) #xa5))
                      (lambda (x) (logior (ash (logand x #x0f) 4) (ash x -4)))
                      (lambda (x) (logand (* x x) 255))))
      (incf checked)
      (let* ((lut (make-lut fn))
             (cr (holes-gf2-affine lut))
             (lr (holes-lisp-gf2-affine lut)))
        (unless (equal cr lr) (incf diffs))))
    (let* ((aes-lut (make-lut (lambda (x) (logxor x (rol8 x 1) (rol8 x 2) (rol8 x 3) (rol8 x 4) #x63))))
           (aes-fit (holes-gf2-affine aes-lut))
           (sq-fit (holes-gf2-affine (make-lut (lambda (x) (logand (* x x) 255))))))
      (format t "gf2 affine diff (C vs Lisp): ~D cases, ~D diffs~%" checked diffs)
      (format t "gf2 AES affine imm=#x63: ~A, nonlinear x*x rejected: ~A~%"
              (and aes-fit (= (cdr aes-fit) #x63)) (null sq-fit)))))

;; 2. Constant-hole template solver on 32-bit points
(let* ((pts (svref (snipdb-points 1 32) 0))
       (m32 (1- (ash 1 32)))
       (col-xor (let ((v (make-array 32))) (dotimes (i 32 v) (setf (svref v i) (logxor (svref pts i) #x12345678)))))
       (col-and (let ((v (make-array 32))) (dotimes (i 32 v) (setf (svref v i) (logand (svref pts i) #x00ff00ff)))))
       (col-aff (let ((v (make-array 32))) (dotimes (i 32 v) (setf (svref v i) (logand (+ (* 37 (svref pts i)) 19) m32)))))
       (col-pdep (let ((v (make-array 32)))
                   (dotimes (i 32 v)
                     (let ((x (svref pts i)) (r 0) (j 0))
                       (dotimes (p 32)
                         (when (logbitp p #x55555555)
                           (when (logbitp j x) (setq r (logior r (ash 1 p))))
                           (incf j)))
                       (setf (svref v i) r)))))
       (fx (assoc :xor (holes-solve-const pts col-xor 32)))
       (fa (assoc :and (holes-solve-const pts col-and 32)))
       (fl (assoc :affine (holes-solve-const pts col-aff 32)))
       (fd (assoc :pdep (holes-solve-const pts col-pdep 32))))
  (format t "const holes xor/and/affine/pdep: ~A ~A ~A ~A~%"
          (and fx (= (second fx) #x12345678))
          (and fa (= (second fa) #x00ff00ff))
          (and fl (= (second fl) 37) (= (third fl) 19))
          (and fd (= (second fd) #x55555555))))

;; 3. Snippet DB O(1) lookup + hole synthesis
(let* ((db1 (snipdb-build 1 16 :max-cost 2 :bmi1 t))
       (pts1 (svref (snipdb-points 1 16) 0))
       (blsr-col (let ((v (make-array 32)))
                   (dotimes (i 32 v)
                     (let ((x (svref pts1 i)))
                       (setf (svref v i) (logand x (ldb (byte 16 0) (1- x))))))))
       (aff-col (let ((v (make-array 32)))
                  (dotimes (i 32 v)
                    (setf (svref v i) (ldb (byte 16 0) (+ (* 37 (svref pts1 i)) 19))))))
       (hit-blsr (snipdb-lookup db1 blsr-col))
       (hits-aff (snipdb-lookup-holes db1 aff-col :max-hits 4)))
  (format t "snipdb O(1) blsr cost=1: ~A, hole affine hit: ~A~%"
          (and hit-blsr (= (cdr hit-blsr) 1))
          (not (null (find :affine hits-aff :key #'third)))))

;; 4. SAT-hole CEGIS (SYNTH-SAT-HOLES)
(flet ((hole-val (h key)
         (if (consp h) (cdr (assoc key h)) h)))
  (multiple-value-bind (f1 h1 i1)
      (synth-sat-holes '(+ (ash x 3) x 17)
                       '(+ (* x (:hole a 16)) (:hole b 16))
                       '((x . 16)) 16)
    (declare (ignore i1))
    (format t "sat-holes affine 9x+17: ~A (a=~A b=~A)~%"
            (not (null f1)) (hole-val h1 'a) (hole-val h1 'b)))

  (multiple-value-bind (f2 h2 i2)
      (synth-sat-holes '(logior (logand x 15) (logand y 240))
                       '(logior (logand x (:hole m0 8)) (logand y (:hole m1 8)))
                       '((x . 8) (y . 8)) 8)
    (declare (ignore i2))
    (format t "sat-holes bit-blend: ~A (m0=~A m1=~A)~%"
            (not (null f2)) (hole-val h2 'm0) (hole-val h2 'm1)))

  ;; SAT finds m=43691 on iteration 1, but proving 16-bit restoring division
  ;; (truncate x 3) equal to (ash (* x 43691) -17) over all 2^16 inputs needs
  ;; more than the default 50000 CDCL conflicts (proves at 100000).
  (multiple-value-bind (f3 h3 i3)
      (synth-sat-holes '(truncate x 3)
                       '(ash (* x (:hole m 17)) -17)
                       '((x . 16)) 16
                       :verify-budget 100000)
    (declare (ignore i3))
    (format t "sat-holes magic udiv16/3: ~A (m=~A)~%"
            (not (null f3)) (hole-val h3 'm))))

;; Sketch that passes all 4 initial points (0, 1, 255, 128) with k=0 but fails at x=7:
;; must be refuted by PROVE-SAME and rejected as :UNSAT!
(multiple-value-bind (f4 st4 i4)
    (synth-sat-holes '(if (= x 7) 1 0)
                     '(:hole k 8)
                     '((x . 8)) 8)
  (format t "sat-holes cegis refute point-7: rejected=~A status=~(~A~) iters>1=~A~%"
          (null f4) st4 (> i4 1)))

;; 5. End-to-end SYNTH-COVER with *SYNTH-HOLES-ENABLED* T vs NIL on hidden-constant specs
(x86-tiles)
(with-ppu-x86
  (let* ((host (isel-host :x86))
         (prove-fn (lambda (spec)
                     (lambda (plan)
                       (let ((h (catch 'unprovable (host-plan-expr plan host))))
                         (if (and (consp h) (eq (car h) :unsupported))
                             h
                             (prove-same spec `(wrap 64 ,h)))))))
         (spec-xor '(wrap 64 (logxor (logxor (:reg isa.ppc::ra) 12345) 54321)))
         (spec-aff '(wrap 64 (+ (ash (:reg isa.ppc::ra) 5) (ash (:reg isa.ppc::ra) 2) (:reg isa.ppc::ra) 19))))
    (multiple-value-bind (c-off-x p-off-x)
        (let ((*synth-holes-enabled* nil))
          (synth-cover spec-xor 64 :fields nil :widths nil :pins nil
                       :test (lambda (fs) (declare (ignore fs)) t)
                       :prove (funcall prove-fn spec-xor)))
      (declare (ignore p-off-x))
      (multiple-value-bind (c-on-x p-on-x)
          (let ((*synth-holes-enabled* t))
            (synth-cover spec-xor 64 :fields nil :widths nil :pins nil
                         :test (lambda (fs) (declare (ignore fs)) t)
                         :prove (funcall prove-fn spec-xor)))
        (format t "synth hidden-xor: holes cheaper (~A), proved (~A)~%"
                (and c-on-x (or (null c-off-x) (< c-on-x c-off-x)))
                (and p-on-x (eq (car (funcall (funcall prove-fn spec-xor) p-on-x)) :proved)))))
    (multiple-value-bind (c-off-a p-off-a)
        (let ((*synth-holes-enabled* nil))
          (synth-cover spec-aff 64 :fields nil :widths nil :pins nil
                       :test (lambda (fs) (declare (ignore fs)) t)
                       :prove (funcall prove-fn spec-aff)))
      (declare (ignore p-off-a))
      (multiple-value-bind (c-on-a p-on-a)
          (let ((*synth-holes-enabled* t))
            (synth-cover spec-aff 64 :fields nil :widths nil :pins nil
                         :test (lambda (fs) (declare (ignore fs)) t)
                         :prove (funcall prove-fn spec-aff)))
        (format t "synth hidden-affine 37*ra+19: holes cheaper (~A), proved (~A)~%"
                (and c-on-a (or (null c-off-a) (< c-on-a c-off-a)))
                (and p-on-a (eq (car (funcall (funcall prove-fn spec-aff) p-on-a)) :proved)))))))
