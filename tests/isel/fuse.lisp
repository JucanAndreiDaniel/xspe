;; DAG fusion cover, range analysis, and demanded-bit analysis
;; (tools/ctil/src/fuse.c, src/isel/fuse.lisp):
;; 1. Differential check: C %FUSE-DEMANDED and %FUSE-RANGES against the
;;    Common Lisp reference on 50 random DAGs.
;; 2. C %FUSE-COVER: tree fusion, shared-node no-duplication, 3-input LUT cut,
;;    source modifier.
;; 3. FUSE-SIMPLIFY-DEMANDED: dead inner wrap elimination, (lognot k) folding,
;;    redundant mask elimination, and exact preservation of unwrapped comparisons.
(in-package :isel)
(setq *print-pretty* nil)

(defvar *fuse-seed* 5151)
(defun fuse-rnd (n)
  (setq *fuse-seed* (mod (+ (* *fuse-seed* 1103515245) 12345) 2147483648))
  (mod (ash *fuse-seed* -8) n))

;; 1. Differential test: C %FUSE-DEMANDED & %FUSE-RANGES vs Common Lisp reference
(let ((ndags 50) (dem-diffs 0) (rng-diffs 0)
      (ops #(:add :sub :mul :and :or :xor :neg :not :shl :shr :wrap)))
  (dotimes (case-i ndags)
    (declare (ignore case-i))
    (let* ((w (if (= (fuse-rnd 2) 0) 32 64))
           (n (+ 4 (fuse-rnd 10)))
           (nodes (make-array n))
           (widths (make-array n :initial-element w))
           (tlo (make-array n :initial-element 0))
           (thi (make-array n :initial-element 65535)))
      ;; 0,1: vars; 2: const (small shift/mask); 3..n-2: ops; n-1: pinned wrap
      (setf (svref nodes 0) (list :var -1 -1 -1 0 0.0 -1 0 0))
      (setf (svref nodes 1) (list :var -1 -1 -1 0 0.0 -1 0 0))
      (setf (svref nodes 2) (list :const -1 -1 -1 (1+ (fuse-rnd 7)) 0.0 -1 0 0))
      (setf (svref thi 0) 255 (svref thi 1) 255)
      (loop for i from 3 below (1- n) do
        (let* ((op (svref ops (fuse-rnd (length ops))))
               (a (fuse-rnd i))
               (b (cond ((member op '(:neg :not :wrap)) -1)
                        ((member op '(:shl :shr)) 2)
                        (t (fuse-rnd i))))
               (ww (if (eq op :wrap) (1+ (fuse-rnd 16)) 0)))
          (setf (svref nodes i) (list op a b -1 0 1.0 -1 0 ww))))
      (setf (svref nodes (1- n))
            (list :wrap (- n 2) -1 -1 0 0.0 -1 1 (1+ (fuse-rnd 16))))
      (let ((c-dem (fuse-demanded nodes widths))
            (l-dem (fuse-lisp-demanded nodes widths))
            (c-rng (fuse-ranges nodes tlo thi))
            (l-rng (fuse-lisp-ranges nodes tlo thi)))
        (unless (equalp c-dem l-dem) (incf dem-diffs))
        (unless (and (equalp (first c-rng) (first l-rng))
                     (equalp (second c-rng) (second l-rng))
                     (equalp (third c-rng) (third l-rng)))
          (incf rng-diffs)))))
  (format t "fuse diff (C vs Lisp): ~D dags; ~D dem diffs, ~D range diffs~%"
          ndags dem-diffs rng-diffs))

;; 2. C %FUSE-COVER invariants
(let* ((imad-f (list '(:add (:mul (:pvar 0) (:pvar 1)) (:pvar 2)) 0 1.0 3 '(0 0 0) '(0 0 0) '(0 0 0) 0 0))
       (lut3-f (list nil 3 1.0 0 nil nil nil 0 0))
       ;; Single-use a*b+c -> cost 1.0
       (g-tree (list '(:var -1 -1 -1 0 0.0 -1 0 0)
                     '(:var -1 -1 -1 0 0.0 -1 0 0)
                     '(:var -1 -1 -1 0 0.0 -1 0 0)
                     '(:mul 0 1 -1 0 1.0 -1 0 0)
                     '(:add 3 2 -1 0 1.0 -1 1 0)))
       ;; Shared a*b used by both + and ^ -> cost 3.0 (no duplication)
       (g-shared (append g-tree (list '(:xor 3 2 -1 0 1.0 -1 1 0))))
       ;; 3-input 5-op logic cone -> collapses to 1 LUT3 (cost 1.0)
       (g-lut (list '(:var -1 -1 -1 0 0.0 -1 0 0)
                    '(:var -1 -1 -1 0 0.0 -1 0 0)
                    '(:var -1 -1 -1 0 0.0 -1 0 0)
                    '(:and 0 1 -1 0 1.0 -1 0 0)
                    '(:not 2 -1 -1 0 1.0 -1 0 0)
                    '(:xor 3 4 -1 0 1.0 -1 0 0)
                    '(:and 0 2 -1 0 1.0 -1 0 0)
                    '(:or  5 6 -1 0 1.0 -1 1 0))))
  (let ((r-tree (fuse-cover g-tree (list imad-f)))
        (r-shared (fuse-cover g-shared (list imad-f)))
        (r-lut (fuse-cover g-lut (list lut3-f))))
    (format t "fuse cover imad tree: ~D (absorbed ~A)~%"
            (round (first r-tree)) (= (svref (fourth r-tree) 3) 4))
    (format t "fuse cover imad shared: ~D (unabsorbed ~A)~%"
            (round (first r-shared)) (= (svref (fourth r-shared) 3) -1))
    (format t "fuse cover lut3 cone: ~D (absorbed ~A)~%"
            (round (first r-lut)) (= (svref (fourth r-lut) 3) 7))))

;; 3. FUSE-SIMPLIFY-DEMANDED: dead inner wraps, (lognot k), redundant mask, pinned exactness
(let ((s1 (fuse-simplify-demanded '(wrap 64 (+ (wrap 64 (sext 16 si)) (:reg isa.ppc::ra)))))
      (s2 (fuse-simplify-demanded '(wrap 64 (logand (:slot lr) (wrap 64 (lognot 3))))))
      (s3 (fuse-simplify-demanded '(wrap 64 (logand (wrap 32 (logand (:reg isa.ppc::ra) 16777215)) 65535))))
      (s4 (fuse-simplify-demanded '(if (< (+ (wrap 64 (:reg isa.ppc::ra)) 1) 5) (wrap 64 (+ (wrap 64 (:reg isa.ppc::rb)) 1)) 0)))
      (s5 (fuse-simplify-demanded '(wrap 64 (ash (wrap 64 (:reg isa.ppc::ra)) -1)))))
  (format t "simplify dead-inner-wrap: ~A~%"
          (equal s1 '(wrap 64 (+ (sext 16 si) (:reg isa.ppc::ra)))))
  (format t "simplify lognot-mask: ~A~%"
          (equal s2 '(wrap 64 (logand (:slot lr) -4))))
  (format t "simplify redundant-and-wrap: ~A~%"
          (equal s3 '(wrap 64 (logand (:reg isa.ppc::ra) 65535))))
  (format t "simplify preserves-exact-cmp: ~A~%"
          (equal s4 '(if (< (+ (wrap 64 (:reg isa.ppc::ra)) 1) 5) (wrap 64 (+ (:reg isa.ppc::rb) 1)) 0)))
  (format t "simplify preserves-rshift-wrap: ~A~%"
          (equal s5 '(wrap 64 (ash (wrap 64 (:reg isa.ppc::ra)) -1)))))
