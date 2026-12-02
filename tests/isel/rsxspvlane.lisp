;; The translator's lane functions (src/isa/rsx/fp.lisp's DEFLANEs, src/isel/rsxspv.lisp's
;; RSXSPV-LANE-* emitters): each one's cover, every static choice covered, the cover's value
;; against the lane function's on special and random lanes, and the lane functions against the
;; precision functions they replace (copied below as they were)

(in-package :isel)

(setq *print-pretty* nil)

(defvar *seed* 20261202)
(defun rnd32 ()
  (setq *seed* (ldb (byte 64 0) (+ (* *seed* 6364136223846793005) 1442695040888963407)))
  (ldb (byte 32 16) *seed*))

(defparameter *lane-specials*
  '(#x00000000 #x80000000 #x3F800000 #xBF800000 #x7F800000 #xFF800000 #x7FC00000 #xFFC00000 #x7F800001
    #x00000001 #x80000001 #x007FFFFF #x00800000 #x80800000 #x38800000 #x387FFFFF #xB8800000 #x477FE000
    #x47800000 #xC7800000 #x40000000 #xC0000000 #x40000001 #xBF7FFFFF #x3F000000 #x33800000 #x33000000)
  "zeros, ones, infinities, NaNs, denormals, the smallest normal, the f16 bounds (2^-14, 65504,
   65536), 2, -2, just above 2, just below -1, 1/2, 2^-24, 2^-25")

(defun same-lane (a b)
  "the same lane: equal bits, or both NaNs"
  (or (= a b) (and (fnan-p :f32 a) (fnan-p :f32 b))))

(defun lane-samples (n)
  (append *lane-specials* (loop repeat n collect (rnd32))))

;;; 1. each lane function's cover: its cost, its steps, every static choice covered
(dolist (name *rsxspv-lanes*)
  (multiple-value-bind (cost plan) (rsxspv-lane-plan name)
    (format t "~(~A~): cost ~A, ~D steps over all its choices, uncovered choices: ~:[none~;~:*~S~]~%"
            name cost (length (plan-ops plan)) (rsxspv-lane-uncovered plan))))

;;; 2. the cover computes the lane function, on every choice and on the samples
(defun choices (ranges)
  "every combination of the choices' values: ((name . values) ...) -> ((value ...) ...)"
  (if (null ranges)
      (list nil)
      (loop for v in (cdr (first ranges)) append (mapcar (lambda (c) (cons v c)) (choices (rest ranges))))))

(defparameter *lane-choices*
  '((isa.rsx::fp-operand-lane (isa.rsx::prec 0 1 2 3 4 5) (isa.rsx::abs 0 1) (isa.rsx::neg 0 1))
    (isa.rsx::fp-scale-lane (isa.rsx::scale 0 1 2 3 4 5 6 7))
    (isa.rsx::fp-half-if (isa.rsx::dh 0 1))
    (isa.rsx::fp-result-precision (isa.rsx::dh 0 1) (isa.rsx::prec 0 1 2 3) (isa.rsx::sat 0 1) (isa.rsx::ex 0 1))))

(let ((samples (lane-samples 12)))
  (dolist (entry *lane-choices*)
    (destructuring-bind (name &rest ranges) entry
      (let ((plan (nth-value 1 (rsxspv-lane-plan name))) (cases 0) (bad nil))
        (dolist (c (choices ranges))
          (dolist (x samples)
            (let ((want (apply (symbol-function name) x c))
                  (got (rsxspv-lane-plan-value plan (cons (list 'isa.rsx::x x) (mapcar #'list (mapcar #'first ranges) c)))))
              (incf cases)
              (unless (or bad (same-lane want got)) (setq bad (list c x want got))))))
        (format t "~(~A~): ~D choices x lanes, the cover computes the lane function on all~:[~;~:*, but not at ~S~]~%"
                name cases bad)))))

;;; 3. the lane functions are the precision functions they replace, on every lane tried
(defun old-fp-half (x)
  (cond ((>= (ldb (byte 31 0) x) #x7F800000) x)
        ((>= (ldb (byte 31 0) x) #x47800000) (logior (logand x #x80000000) #x7F800000))
        ((< (ldb (byte 31 0) x) #x38800000)
         (logior (logand x #x80000000)
                 (fdiv :f32 :rne (fround-int :f32 :rtz (fmul :f32 :rne (fabs :f32 x) (fconst :f32 16777216.0)))
                       (fconst :f32 16777216.0))))
        (t (logand x #xFFFFE000))))
(defun old-fp-f16-32 (x)
  (cond ((>= (ldb (byte 31 0) x) #x7F800000) x)
        ((= (ldb (byte 8 23) x) 0) (logand x #x80000000))
        ((>= (ldb (byte 31 0) x) #x47800000) (logior (logand x #x80000000) #x7F800000))
        (t x)))
(defun old-fp-clamp (x lo hi)
  (if (or (fnan-p :f32 x) (fzero-p :f32 x) (fsubnormal-p :f32 x)) (fclamp 0 lo hi) (fclamp x lo hi)))

(let ((lanes (lane-samples 20000)) (differ 0) (first-bad nil))
  (dolist (x lanes)
    (dolist (pair (list (list (old-fp-half x) (isa.rsx::fp-half x) 'fp-half)
                        (list (old-fp-f16-32 x) (isa.rsx::fp-f16-32 x) 'fp-f16-32)
                        (list (old-fp-clamp x (fconst :f32 -2.0) (fconst :f32 2.0))
                              (isa.rsx::fp-clamp x (fconst :f32 -2.0) (fconst :f32 2.0)) 'fp-clamp-2)
                        (list (old-fp-clamp x (fconst :f32 -1.0) (fconst :f32 1.0))
                              (isa.rsx::fp-clamp x (fconst :f32 -1.0) (fconst :f32 1.0)) 'fp-clamp-1)
                        (list (old-fp-clamp x 0 (fconst :f32 1.0)) (isa.rsx::fp-clamp x 0 (fconst :f32 1.0)) 'fp-clamp-0)))
      (unless (= (first pair) (second pair))
        (incf differ)
        (unless first-bad (setq first-bad (list (third pair) x (first pair) (second pair)))))))
  (format t "~D lanes (the specials and random bits): the lane functions and the old precision functions differ on ~D~:[~;~:*, first ~S~]~%"
          (length lanes) differ first-bad))

;;; 4. why the lane cover keeps no failure met through its own bitcasts (*COVER-RETRY-CYCLES*)
(let ((*cover-retry-cycles* nil))
  (let ((n 0))
    (dolist (name *rsxspv-lanes*)
      (multiple-value-bind (params body) (rsxspv-lane-body name)
        (with-isel-host ((list :tiles #'rsxspv-lane-tiles :leaf-p #'rsxspv-lane-leaf-p :cost #'spv-tile-cost
                               :operand #'spv-operand-value :emitter #'spv-emit-step))
          (let ((*alternatives* nil) (*uwidth-leaf* nil) (lane (list (first params))))
            (let ((*static-p* (lambda (test) (not (mentions-p test lane)))))
              (when (rsxspv-lane-uncovered (nth-value 1 (cover (explicit-conditions (canon body)) :f32 lane
                                                                (make-hash-table :test 'equal))))
                (incf n)))))))
    (format t "keeping those failures, lane functions with an uncovered choice: ~D of ~D~%" n (length *rsxspv-lanes*))))
