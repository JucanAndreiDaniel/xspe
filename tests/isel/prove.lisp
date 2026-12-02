;; The prover (src/isel/prove.lisp): the bit-blaster against CL's own
;; arithmetic, identities proved and refuted, then every covering of the
;; SPU -> SPIR-V and PowerPC -> x86-64 pairs proved (no samples).
(in-package :isel)

;; 1. Each operation, blasted with symbolic inputs pinned to random values by
;;    the assumption, must equal CL's result: (op x y) = value is proved, and
;;    (op x y) = value + 1 refuted.
(defparameter *prim-forms*
  '((+ x y) (- x y) (- x) (* x y) (logand x y) (logior x y) (logxor x y) (lognot x)
    (ash x 3) (ash x -5) (ash x (ldb (byte 4 0) y)) (ash x (- (ldb (byte 4 0) y)))
    (ash x (- (ldb (byte 5 0) y) 16))
    (ldb (byte 7 3) x) (ldb (byte 9 (ldb (byte 3 0) y)) x) (dpb y (byte 5 6) x)
    (wrap 16 (* x y)) (sext 8 x) (sext 13 (- x y)) (bswap 16 x) (rotl 16 x y) (rotr 16 x y)
    (clz 16 x) (ctz 16 x) (popcnt 16 x) (integer-length (- x y)) (logcount (- x y))
    (b2i (< x y)) (b2i (= x y)) (b2i (>= (sext 16 x) (sext 16 y))) (b2i (logbitp 5 x))
    (b2i (logtest x y)) (carry-out 16 x y) (add-overflow 16 x y)
    (if (zerop (logand x 1)) x y) (min (sext 16 x) y) (max x (sext 16 y)) (abs (sext 16 x))
    (mod x 64) (floor (sext 16 x) 8) (let ((z (+ x 1))) (* z z))))

(let ((ok 0) (bad nil))
  (dolist (f *prim-forms*)
    (dotimes (k 4)
      (let* ((x (rnd 16)) (y (rnd 16))
             (v (eval `(let ((x ,x) (y ,y)) ,f)))
             (fields '((x . 16) (y . 16)))
             (pin `(and (= x ,x) (= y ,y)))
             (r1 (prove-same f v :fields fields :assume pin))
             (r2 (prove-same f (1+ v) :fields fields :assume pin)))
        (if (and (eq (car r1) :proved) (eq (car r2) :refuted))
            (incf ok)
            (push (list f x y r1 r2) bad)))))
  (format t "operations: ~D of ~D checks agree with CL~%" ok (* 4 (length *prim-forms*)))
  (dolist (b (reverse bad)) (format t "  disagrees: ~S~%" b)))

;; 2. identities: true ones proved for every input, false ones refuted
(defun show (what r)
  (let ((*print-pretty* nil))
    (format t "~A: ~(~A~)~@[ ~S~]~%" what (car r) (second r))))

(show "a + b = b + a (64)" (prove-same '(wrap 64 (+ (:reg a) (:reg b))) '(wrap 64 (+ (:reg b) (:reg a)))))
(show "~a + b + 1 = b - a" (prove-same '(wrap 64 (+ (lognot (:reg a)) (:reg b) 1)) '(wrap 64 (- (:reg b) (:reg a)))))
(show "~a + b = b - a (false)" (prove-same '(wrap 64 (+ (lognot (:reg a)) (:reg b))) '(wrap 64 (- (:reg b) (:reg a)))))
(show "carry-out = wrapped sum below an operand"
      (prove-same '(carry-out 64 (:reg a) (:reg b)) '(b2i (< (wrap 64 (+ (:reg a) (:reg b))) (wrap 64 (:reg a))))))
(show "x * 9 = (x << 3) + x" (prove-same '(wrap 64 (* (:reg a) 9)) '(wrap 64 (+ (ash (:reg a) 3) (:reg a)))))
(show "mulhw (signed) = mulhwu (false)"
      (prove-same '(wrap 32 (ash (* (sext 32 (:reg a)) (sext 32 (:reg b))) -32))
                  '(wrap 32 (ash (* (wrap 32 (:reg a)) (wrap 32 (:reg b))) -32))))
(show "rotl 32 by k = rotr 32 by 32 - k"
      (prove-same '(rotl 32 (:reg a) k) '(rotr 32 (:reg a) (- 32 k)) :fields '((k . 5))))
(show "bswap twice"
      (prove-same '(bswap 32 (bswap 32 (:reg a))) '(wrap 32 (:reg a))))
(show "a load is a function of its address"
      (prove-same '(mem-read 32 (+ (:reg a) 4)) '(mem-read 32 (+ 4 (:reg a)))))
(show "big-endian = byte-swapped little-endian"
      (prove-same '(mem-read 32 (:reg a)) '(bswap 32 (x86-mem 32 (wrap 32 (:reg a))))))
(show "two loads at different addresses (false)"
      (prove-same '(mem-read 8 (:reg a)) '(mem-read 8 (+ (:reg a) 1))))
(show "a store, either byte order"
      (prove-store-same '(mem-write 32 (:reg a) (:reg b)) '(x86-store 32 (wrap 32 (:reg a)) (bswap 32 (:reg b)))))
(show "under an assumption: x << k = x * 2^k for k < 8"
      (prove-same '(wrap 64 (ash (:reg a) k)) '(wrap 64 (* (:reg a) (ash 1 k))) :fields '((k . 3))))
;; sums and products in any grouping and order are one circuit: proved
;; without a search (a budget of one conflict)
(let ((*prove-budget* 1))
  (show "(a + b) + c = a + (b + c), 72-bit signed, no search"
        (prove-same '(+ (+ (sext 72 a) (sext 72 b)) (sext 72 c)) '(+ (sext 72 a) (+ (sext 72 b) (sext 72 c)))
                    :fields '((a . 72) (b . 72) (c . 72))))
  (show "a * b = b * a (32-bit operands, 64-bit product), no search"
        (prove-same '(wrap 64 (* (wrap 32 (:reg a)) (wrap 32 (:reg b))))
                    '(wrap 64 (* (wrap 64 (wrap 32 (:reg b))) (wrap 32 (:reg a))))))
  (show "mulhw's high word from a 64-bit product read as signed, no search"
        (prove-same '(wrap 64 (ash (* (sext 32 (:reg a)) (sext 32 (:reg b))) -32))
                    '(wrap 64 (ash (sext 64 (wrap 64 (* (wrap 64 (sext 32 (:reg b))) (wrap 64 (sext 32 (:reg a)))))) -32)))))
(show "two FPR fields name one register when they are equal"
      (prove-same '(:fpr fa) '(:fpr fb) :fields '((fa . 5) (fb . 5)) :assume '(= fa fb) :isa 'isa.ppc::ppu))
(show "a GPR and an FPR of one number (false)"
      (list (car (prove-same '(:reg fa) '(:fpr fa) :fields '((fa . 5)) :isa 'isa.ppc::ppu))))

;; 3. every covering of the pairs: SPU -> SPIR-V, then PowerPC -> x86-64, each
;;    variant of each PPU instruction under its guards, every write it makes
;;    (ppcx86p.lisp)
(print-spu-spv-proofs)
(print-ppu-x86-proofs)

;; 4. a wrong plan is refuted: add's plans for subf, rlwinm's for rlwimi
(flet ((swap (good bad)
         (let ((v (second (assoc good (ppu-x86-tilings)))))
           (show (format nil "~(~A~)'s plan for ~(~A~) (false)" good bad)
                 (list (car (prove-ppu-variant bad v)))))))
  (swap 'isa.ppc::add 'isa.ppc::subf)
  (swap 'isa.ppc::rlwinm 'isa.ppc::rlwimi))
