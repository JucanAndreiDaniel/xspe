;; STOKE-style MCMC superoptimizer with CEGIS SAT verification
;; (tools/ctil/src/stoke.c, stoke_vk.c, src/isel/stoke.lisp):
;; 1. Non-silent Vulkan GPU backend probe contract.
;; 2. Synthesis + SAT proof of BMI1 BLSR (x & (x - 1)) and ANDN (~a & b).
;; 3. Optimization compression of bloated multi-op expressions + SAT proof.
;; 4. CEGIS counterexample refinement loop starting from 1 degenerate point.
;; 5. End-to-end STOKE-COVER on x86-64 tiles with MCA cost reduction + SAT proof.
(in-package :isel)
(setq *print-pretty* nil)

;; 1. Backend query contract (non-silent string, independent of host GPU)
(let ((info (stoke-gpu-info)))
  (format t "stoke gpu-info contract: ~A~%"
          (and (consp info) (stringp (cdr info)) (> (length (cdr info)) 0))))

;; 2. Synthesis + SAT proof of BMI1 BLSR: x & (x - 1)
(let ((spec '(wrap 32 (logand (:reg isa.ppc::ra) (- (:reg isa.ppc::ra) 1)))))
  (multiple-value-bind (cand cost stats)
      (stoke-search spec '((:reg isa.ppc::ra)) 32
                    :len 4 :steps 6000 :nchains 8 :seed 12345 :bmi1 t
                    :backend :cpu :reg-width 64)
    (let ((pr (and cand (prove-same spec cand :reg-width 64))))
      (format t "stoke synth blsr32: proved=~A live<=1=~A cost<=64=~A backend=~(~A~)~%"
              (and (getf stats :proved) (eq (car pr) :proved))
              (<= (getf stats :live-n) 1)
              (and cost (<= cost 64))
              (getf stats :backend)))))

;; 3. Synthesis + SAT proof of BMI1 ANDN: ~a & b
(let ((spec '(wrap 64 (logand (wrap 64 (lognot (:reg isa.ppc::ra))) (:reg isa.ppc::rb)))))
  (multiple-value-bind (cand cost stats)
      (stoke-search spec '((:reg isa.ppc::ra) (:reg isa.ppc::rb)) 64
                    :len 4 :steps 6000 :nchains 8 :seed 54321 :bmi1 t
                    :backend :cpu :reg-width 64)
    (let ((pr (and cand (prove-same spec cand :reg-width 64))))
      (format t "stoke synth andn64: proved=~A live<=1=~A cost<=64=~A~%"
              (and (getf stats :proved) (eq (car pr) :proved))
              (<= (getf stats :live-n) 1)
              (and cost (<= cost 64))))))

;; 4. Optimization compression: bloated 4-op 4*x -> 1-op shift/add, SAT-proved
(let ((bloated '(wrap 64 (+ (+ (+ (:reg isa.ppc::ra) (:reg isa.ppc::ra))
                               (:reg isa.ppc::ra))
                            (:reg isa.ppc::ra)))))
  (multiple-value-bind (cand cost stats)
      (stoke-optimize-expr bloated :width 64 :len 6 :steps 6000 :nchains 8
                                   :seed 424242 :bmi1 t :backend :cpu :reg-width 64)
    (let ((pr (and cand (prove-same bloated cand :reg-width 64))))
      (format t "stoke compress 4*ra: proved=~A live=1=~A cost<=64=~A~%"
              (and (getf stats :proved) (eq (car pr) :proved))
              (= (getf stats :live-n) 1)
              (and cost (<= cost 64))))))

;; 5. CEGIS counterexample refinement from single point ((0)):
;; Target 2*ra+1 requires >= 2 ops (perf >= 128), while on x=0 -> 1 every chain
;; finds 1-op spurious programs (perf = 64: ra+1, ra^1, 1, ...). PROVE-SAME must
;; refute them (cex >= 1) and force round >= 2 to converge to SAT-proved 2*ra+1.
(let ((spec '(wrap 32 (+ (ash (:reg isa.ppc::ra) 1) 1))))
  (multiple-value-bind (cand cost stats)
      (stoke-search spec '((:reg isa.ppc::ra)) 32
                    :len 4 :steps 8000 :nchains 16 :seed 77777 :bmi1 t
                    :backend :cpu :max-cegis 6 :init-inputs '((0)) :reg-width 64)
    (declare (ignore cost))
    (let ((pr (and cand (prove-same spec cand :reg-width 64))))
      (format t "stoke cegis refine (2*ra+1 from x=0): proved=~A cex>=1=~A rounds>=2=~A~%"
              (and (getf stats :proved) (eq (car pr) :proved))
              (>= (getf stats :cex) 1)
              (>= (getf stats :rounds) 2)))))

;; 6. End-to-end STOKE-COVER on x86-64 tiles with MCA cost reduction + SAT proof
(x86-tiles)
(with-ppu-x86
  (let* ((host (isel-host :x86))
         (bloated '(wrap 64 (+ (+ (+ (:reg isa.ppc::ra) (:reg isa.ppc::ra))
                                  (:reg isa.ppc::ra))
                               (:reg isa.ppc::ra)))))
    (multiple-value-bind (orig-c orig-plan)
        (cover bloated :i64 nil (make-hash-table :test 'equal))
      (let ((orig-cost (and orig-c (if *plan-cost* (funcall *plan-cost* orig-plan :i64) orig-c))))
        (multiple-value-bind (new-cost new-plan new-expr stats)
            (stoke-cover bloated :width 64 :steps 6000 :nchains 8 :seed 424242
                                 :bmi1 t :backend :cpu :reg-width 64)
          (declare (ignore stats))
          (let* ((h (and new-plan (host-plan-expr new-plan host)))
                 (pr (and h (prove-same bloated `(wrap 64 ,h) :reg-width 64))))
            (format t "stoke-cover x86 4*ra: cheaper=~A proved=~A expr-ok=~A~%"
                    (and orig-cost new-cost (< new-cost orig-cost))
                    (eq (car pr) :proved)
                    (not (null new-expr)))))))))

;; 7. STOKE-COVER keeps what the search finds: three specs the cover takes only in SIMP's
;; normal form (a register under a redundant wrap; BMI1's ANDN and BLSR), each covered,
;; at the one tile's cost or none, and its plan proved. Before, the search found each
;; program (1 op) and STOKE-COVER returned no plan.
(with-ppu-x86
  (let ((host (isel-host :x86)) (ra '(:reg isa.ppc::ra)) (rb '(:reg isa.ppc::rb)))
    (dolist (c (list (list "xor-cancel" `(wrap 64 (logxor (logxor ,ra ,rb) ,rb)) 4000 8 111111)
                     (list "blsr" `(wrap 64 (logand ,ra (- ,ra 1))) 6000 16 12345)
                     (list "andn" `(wrap 64 (logand (wrap 64 (lognot ,ra)) ,rb)) 6000 16 54321)))
      (destructuring-bind (name expr steps nchains seed) c
        (multiple-value-bind (new-cost new-plan new-expr stats)
            (stoke-cover expr :width 64 :steps steps :nchains nchains :seed seed
                              :bmi1 t :backend :cpu :reg-width 64)
          (declare (ignore new-expr))
          (let* ((h (and new-plan (host-plan-expr new-plan host)))
                 (pr (and h (prove-same expr `(wrap 64 ,h) :reg-width 64))))
            (format t "stoke-cover x86 ~A: search ops=~A cost=~A tile=~(~A~) proved=~A~%"
                    name (getf stats :live-n) new-cost
                    (cond ((null new-plan) "no plan") ((eq (car new-plan) :leaf) "the register") (t (second new-plan)))
                    (and pr (eq (car pr) :proved)))))))))
