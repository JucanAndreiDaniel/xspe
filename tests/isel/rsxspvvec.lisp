;; The translator's vector functions (DEFVECs: src/isa/rsx/vp.lisp's and fp.lisp's operand values,
;; src/core/shade.lisp's masked and conditional write; src/isel/rsxspv.lisp's RSXSPV-VEC-* emitters):
;; the vector operations the cover uses against SPIR-V's own semantics, on every selector and mask;
;; each function's cover and its value against the function, on every choice and on special and
;; random vectors

(in-package :isel)

(setq *print-pretty* nil)

(defvar *seed* 20261203)
(defun rnd32 ()
  (setq *seed* (ldb (byte 64 0) (+ (* *seed* 6364136223846793005) 1442695040888963407)))
  (ldb (byte 32 16) *seed*))

(defparameter *lane-specials*
  '(#x00000000 #x80000000 #x3F800000 #xBF800000 #x7F800000 #xFF800000 #x7FC00000 #x00000001 #x80000001
    #x477FE000 #x47800000 #x3F000000 #xC0000000)
  "zeros, ones, infinities, a NaN, denormals, the f16 bounds, 1/2, -2")

(defun rnd-vec ()
  (flet ((one () (if (= (mod (rnd32) 3) 0) (nth (mod (rnd32) (length *lane-specials*)) *lane-specials*) (rnd32))))
    (vec4-bits (one) (one) (one) (one))))

(defun same-vec (a b)
  "the same vector: each lane equal bits, or both NaNs"
  (dotimes (k 4 t)
    (let ((x (lane 32 a k)) (y (lane 32 b k)))
      (unless (or (= x y) (and (fnan-p :f32 x) (fnan-p :f32 y))) (return nil)))))

(defun spv-run (op ops lits &rest args)
  (eval `(,(isa.spirv:spv-sem-lambda op 'isa.spirv::v4f32 :ops ops :lits lits) ,@args)))

;;; 1. the vector operations: OpVectorShuffle is VEC4-SWIZZLE (one vector twice, a selector's
;;; components) and VEC4-MERGE (two vectors, a mask's lanes from the second); OpSelect on the
;;; lanes of a condition is the merge of its lanes
(let ((bad 0))
  (dotimes (sel 256)
    (let ((v (rnd-vec)))
      (unless (= (spv-run "OpVectorShuffle" '(isa.spirv::v4f32 isa.spirv::v4f32)
                          (list (ldb (byte 2 0) sel) (ldb (byte 2 2) sel) (ldb (byte 2 4) sel) (ldb (byte 2 6) sel)) v v)
                 (vec4-swizzle v sel))
        (incf bad))))
  (format t "OpVectorShuffle as vec4-swizzle: 256 selectors, ~D differ~%" bad))
(let ((bad 0))
  (dotimes (mask 16)
    (let ((old (rnd-vec)) (new (rnd-vec)))
      (unless (= (spv-run "OpVectorShuffle" '(isa.spirv::v4f32 isa.spirv::v4f32)
                          (loop for k below 4 collect (if (logbitp k mask) (+ 4 k) k)) old new)
                 (vec4-merge old new mask))
        (incf bad))))
  (format t "OpVectorShuffle as vec4-merge: 16 masks, ~D differ~%" bad))
(let ((bad 0))
  (dotimes (mask 16)
    ;; lanes count from the high bits (LANE), a v4bool's too: lane k is its bit 3 - k, where the
    ;; mask's bit k is lane k
    (let ((old (rnd-vec)) (new (rnd-vec))
          (bools (logior (ash (ldb (byte 1 0) mask) 3) (ash (ldb (byte 1 1) mask) 2) (ash (ldb (byte 1 2) mask) 1)
                         (ldb (byte 1 3) mask))))
      (unless (= (spv-run "OpSelect" '(isa.spirv::v4bool isa.spirv::v4f32 isa.spirv::v4f32) nil bools new old)
                 (vec4-merge old new mask))
        (incf bad))))
  (format t "OpSelect as vec4-merge: 16 masks, ~D differ~%" bad))

;;; 2. each vector function's cover computes it, on every choice
(defun choices (ranges)
  (if (null ranges)
      (list nil)
      (loop for v in (cdr (first ranges)) append (mapcar (lambda (c) (cons v c)) (choices (rest ranges))))))

(defparameter *sels* '(#b11100100 #b00000000 #b11111111 #b00011011 #b10010011 #b01001110))

(defparameter *vec-choices*
  `((isa.rsx::vp-operand-value (isa.rsx::sel ,@*sels*) (isa.rsx::abs 0 1) (isa.rsx::neg 0 1))
    (isa.rsx::fp-operand-value (isa.rsx::sel ,@*sels*) (isa.rsx::prec 0 1 2 3 4 5) (isa.rsx::abs 0 1)
                               (isa.rsx::neg 0 1))
    (core::shade-write-merge (core::mask 0 1 5 10 15) (core::csel #b11100100 #b00011011)
                             (core::code 0 1 2 3 4 5 6 7) (core::condp 0 1))))

(dolist (entry *vec-choices*)
  (destructuring-bind (name &rest ranges) entry
    (multiple-value-bind (cost plan params) (rsxspv-vec-plan name)
      (let ((vecs (mapcar #'first (remove-if-not (lambda (p) (eq (second p) 'vec4)) params))) (cases 0) (bad nil))
        (dolist (c (choices ranges))
          (dotimes (r 6)
            (let* ((vv (mapcar (lambda (v) (list v (rnd-vec))) vecs))
                   (bindings (append vv (mapcar #'list (mapcar #'first ranges) c)))
                   (args (mapcar (lambda (p) (second (assoc (first p) bindings))) params))
                   (want (apply (symbol-function name) args))
                   (got (rsxspv-vec-value plan bindings)))
              (incf cases)
              (unless (or bad (same-vec want got)) (setq bad (list c want got))))))
        (format t "~(~A~): cost ~D, ~D choices x vectors, the cover computes it on all~:[~;~:*, but not at ~S~]~%"
                name cost cases bad)))))
