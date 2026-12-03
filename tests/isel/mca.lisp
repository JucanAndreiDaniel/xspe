;; Block/DAG MCA cost model (tools/ctil/src/mca.c, src/isel/mca.lisp, src/isel/x86.lisp):
;; 1. C %MCA-RUN and %MCA-DAG-COST against the Common Lisp reference on random blocks and loops.
;; 2. x86 plan lowering, MCA ranking invariants (parallel vs serial, port balance, flag pairs).
;; 3. Non-silent fallback to scalar cost when a model or form lacks MCA data.
;; 4. PPU plan comparison: MCA-guided plans vs scalar-sum plans (cost, cycles, fallback count).
(in-package :isel)
(setq *print-pretty* nil)

(defvar *mca-seed* 7331)
(defun mca-rnd (n)
  (setq *mca-seed* (mod (+ (* *mca-seed* 1103515245) 12345) 2147483648))
  (mod (ash *mca-seed* -8) n))

(defun mca-close-p (a b)
  (<= (abs (- (float a 1.0d0) (float b 1.0d0))) 1.0d-9))

(defun mca-run-equal-p (a b)
  (and (mca-close-p (nth 0 a) (nth 0 b))
       (mca-close-p (nth 1 a) (nth 1 b))
       (mca-close-p (nth 2 a) (nth 2 b))
       (mca-close-p (nth 3 a) (nth 3 b))
       (mca-close-p (nth 4 a) (nth 4 b))
       (eql (nth 5 a) (nth 5 b))
       (eq (nth 6 a) (nth 6 b))
       (= (length (nth 7 a)) (length (nth 7 b)))
       (loop for i below (length (nth 7 a))
             always (mca-close-p (svref (nth 7 a) i) (svref (nth 7 b) i)))))

(defun mca-dag-equal-p (a b)
  (and (mca-close-p (nth 0 a) (nth 0 b))
       (mca-close-p (nth 1 a) (nth 1 b))
       (mca-close-p (nth 2 a) (nth 2 b))
       (mca-close-p (nth 3 a) (nth 3 b))
       (mca-close-p (nth 4 a) (nth 4 b))
       (eql (nth 5 a) (nth 5 b))))

;; 1. Differential check: C %MCA-RUN / %MCA-DAG-COST vs Common Lisp reference
(let ((uarchs '((6 320 96 12) (4 224 97 8) (6 512 160 12)))
      (ops '((1 0.25 1 15)    ; ALU (4 ports)
             (1 0.5 1 6)      ; SHIFT (2 ports)
             (1 0.5 1 9)      ; CMOV/SETCC (2 ports)
             (3 1.0 1 2)      ; IMUL (1 port)
             (4 1.0 2 6)      ; MULX (2 uops, 2 ports)
             (14 9.0 2 2)     ; DIV64 (unit-bound)
             (2 1.5 3 6)      ; SHIFTCL (3 uops)
             (8 8.0 9 15)     ; LOCK (9 uops, unit-bound)
             (4 0.33 1 112))) ; LOAD (3 ports)
      (nblocks 0) (nloops 0) (diff-run 0) (diff-dag 0))
  (dolist (u uarchs)
    (destructuring-bind (w rob sched np) u
      (let ((pmask (1- (ash 1 np))))
        ;; 20 random blocks per uarch
        (dotimes (case-i 20)
          (declare (ignore case-i))
          (let* ((len (1+ (mca-rnd 18)))
                 (insns (loop for i below len
                              collect (let* ((op (nth (mca-rnd (length ops)) ops))
                                             (nop (if (= (mca-rnd 12) 0) 1 0))
                                             (ports (let ((m (logand (fourth op) pmask))) (if (> m 0) m 1)))
                                             (d0 (if (and (> i 0) (/= (mca-rnd 3) 0)) (mca-rnd i) -1))
                                             (d1 (if (and (> i 0) (= (mca-rnd 3) 0)) (mca-rnd i) -1))
                                             (d2 (if (and (> i 0) (= (mca-rnd 5) 0)) (mca-rnd i) -1)))
                                        (list (first op) (second op) (third op) ports d0 d1 d2 0 0 0 nop)))))
            (incf nblocks)
            (unless (mca-run-equal-p (mca-run w rob sched np insns nil)
                                     (mca-lisp-run w rob sched np insns nil))
              (incf diff-run))
            (unless (mca-dag-equal-p (mca-dag-cost w rob sched np insns)
                                     (mca-lisp-dag-cost w rob sched np insns))
              (incf diff-dag))))
        ;; 10 random loops with carried deps per uarch
        (dotimes (case-i 10)
          (declare (ignore case-i))
          (let* ((len (1+ (mca-rnd 10)))
                 (insns (loop for i below len
                              collect (let* ((op (nth (mca-rnd (length ops)) ops))
                                             (ports (let ((m (logand (fourth op) pmask))) (if (> m 0) m 1)))
                                             (c0 (if (= (mca-rnd 3) 0) 1 0))
                                             (d0 (if (= c0 1) (mca-rnd len)
                                                     (if (and (> i 0) (/= (mca-rnd 3) 0)) (mca-rnd i) -1)))
                                             (c1 (if (= (mca-rnd 4) 0) 1 0))
                                             (d1 (if (= c1 1) (mca-rnd len)
                                                     (if (and (> i 0) (= (mca-rnd 3) 0)) (mca-rnd i) -1))))
                                        (list (first op) (second op) (third op) ports d0 d1 -1 c0 c1 0 0)))))
            (incf nloops)
            (unless (mca-run-equal-p (mca-run w rob sched np insns t)
                                     (mca-lisp-run w rob sched np insns t))
              (incf diff-run)))))))
  (format t "mca diff (C vs Lisp): ~D blocks, ~D loops; ~D run diffs, ~D dag diffs~%"
          nblocks nloops diff-run diff-dag))

;; 2. x86 plan MCA ranking invariants (znver4)
(let* ((ra '(:leaf (:reg isa.ppc::ra)))
       (rb '(:leaf (:reg isa.ppc::rb)))
       (rc '(:leaf (:reg isa.ppc::rc)))
       ;; parallel 3-op ALU tree vs serial 3-op ALU chain
       (par-alu `(:op isa.x86::add.r/m64.r64 :i64 (:i64 :i64)
                      (:op isa.x86::xor.r/m64.r64 :i64 (:i64 :i64) ,ra ,rb)
                      (:op isa.x86::or.r/m64.r64 :i64 (:i64 :i64) ,ra ,rc)))
       (ser-alu `(:op isa.x86::add.r/m64.r64 :i64 (:i64 :i64)
                      (:op isa.x86::xor.r/m64.r64 :i64 (:i64 :i64)
                           (:op isa.x86::or.r/m64.r64 :i64 (:i64 :i64) ,ra ,rb)
                           ,rc)
                      ,ra))
       ;; port balance: SHL (ALU1/2) + ADD (ALU0..3) vs SHL + SHL (both ALU1/2)
       (shl-add `(:op isa.x86::add.r/m64.r64 :i64 (:i64 :i64)
                      (:op isa.x86::shl.r/m64.imm8 :i64 (:i64 (:imm 8 :zext)) ,ra (:leaf 3))
                      ,rb))
       (shl-shl `(:op isa.x86::shl.r/m64.imm8 :i64 (:i64 (:imm 8 :zext))
                      (:op isa.x86::shl.r/m64.imm8 :i64 (:i64 (:imm 8 :zext)) ,ra (:leaf 3))
                      (:leaf 2)))
       ;; ANDN vs NOT+AND
       (andn-p `(:op isa.x86::andn.r64a.r64b.r/m64 :i64 (:i64 :i64) ,ra ,rb))
       (not-and `(:op isa.x86::and.r/m64.r64 :i64 (:i64 :i64)
                      (:op isa.x86::not.r/m64 :i64 (:i64) ,ra) ,rb))
       ;; CMP + SETcc (+ MOVZX): port sharing across ALU0/3 and ALU1/2
       (cc-p `(:op (:cc isa.x86::cmp.r/m64.r64 isa.x86::setl.r/m8) :i64 (:i64 :i64) ,ra ,rb))
       ;; MOVBE store vs BSWAP + MOV store: same AGU store bottleneck and latency, fewer uops
       (movbe-st `(:op (:mem isa.x86::movbe.m32.r32) :effect (:i64 :i64) ,rc
                       (:op isa.x86::add.r/m32.imm32 :i64 (:i64 (:imm 32 :zext)) ,ra (:leaf 4))))
       (bswap-st `(:op (:mem isa.x86::mov.r/m32.r32) :effect (:i64 :i64)
                       (:op isa.x86::bswap.r32 :i64 (:i64) ,rc)
                       (:op isa.x86::add.r/m32.imm32 :i64 (:i64 (:imm 32 :zext)) ,ra (:leaf 4)))))
  (let ((c-par (x86-plan-cost par-alu)) (c-ser (x86-plan-cost ser-alu))
        (c-sa (x86-plan-cost shl-add)) (c-ss (x86-plan-cost shl-shl))
        (c-an (x86-plan-cost andn-p)) (c-na (x86-plan-cost not-and))
        (c-cc (x86-plan-cost cc-p)) (s-cc (x86-plan-scalar-cost cc-p))
        (c-mb (x86-plan-cost movbe-st :effect)) (c-bs (x86-plan-cost bswap-st :effect)))
    (format t "parallel vs serial alu: ~D < ~D (~A)~%" c-par c-ser (< c-par c-ser))
    (format t "shl+add vs shl+shl: ~D < ~D (~A)~%" c-sa c-ss (< c-sa c-ss))
    (format t "andn vs not+and: ~D < ~D (~A)~%" c-an c-na (< c-an c-na))
    (format t "cmp+setl+movzx mca vs scalar: ~D < ~D (~A)~%" c-cc s-cc (< c-cc s-cc))
    (format t "movbe store vs bswap+mov: ~D < ~D (~A)~%" c-mb c-bs (< c-mb c-bs))))

;; 3. Unpriced-form fallback & non-silent reporting
(let ((add-p '(:op isa.x86::add.r/m64.r64 :i64 (:i64 :i64) (:leaf (:reg isa.ppc::ra)) (:leaf (:reg isa.ppc::rb))))
      (cpuid-p '(:op isa.x86::cpuid :i64 () ))
      (mix-p '(:op isa.x86::add.r/m64.r64 :i64 (:i64 :i64)
                   (:op isa.x86::cpuid :i64 ())
                   (:leaf (:reg isa.ppc::ra)))))
  ;; 3a. Model without MCA params (generic-cpu)
  (x86-mca-reset-fallback)
  (let* ((c-mca (x86-plan-cost add-p :i64 'generic-cpu))
         (c-old (let ((*cost-cpu* 'generic-cpu)) (x86-plan-scalar-cost add-p :i64)))
         (fb (x86-mca-fallback-list)))
    (format t "generic-cpu fallback: cost ~D == scalar ~D (~A), recorded ~D forms~%"
            c-mca c-old (= c-mca c-old) (length fb)))
  ;; 3b. Unclassed form (cpuid -> :libm fallback in x86-form-cost)
  (x86-mca-reset-fallback)
  (let* ((c-mca (x86-plan-cost cpuid-p :i64 'znver4))
         (c-old (x86-cost-1 'isa.x86::cpuid))
         (fb (x86-mca-fallback-list)))
    (format t "unclassed cpuid fallback: cost ~D == scalar ~D (~A), recorded ~S~%"
            c-mca c-old (= c-mca c-old) fb))
  ;; 3c. Mixed plan (priced add + unpriced cpuid)
  (x86-mca-reset-fallback)
  (let* ((c-mca (x86-plan-cost mix-p :i64 'znver4))
         (expect (+ (x86-plan-cost add-p :i64 'znver4) (x86-cost-1 'isa.x86::cpuid)))
         (fb (x86-mca-fallback-list)))
    (format t "mixed add+cpuid fallback: cost ~D == ~D (~A), recorded ~S~%"
            c-mca expect (= c-mca expect) fb))
  ;; 3d. Synthetic model with empty port string "" (like znver1 vector rows)
  (core::register-cost-model 'mca-test-empty :x86 :cpu :cycle
                             "test model with empty ports on :alu"
                             '(:dispatch 4 :rob 192 :sched 96 :ports ("ALU0" "ALU1"))
                             '((:alu (:x 1 0.25 1 "" :e))))
  (x86-mca-reset-fallback)
  (let* ((c-mca (x86-plan-cost add-p :i64 'mca-test-empty))
         (c-old (let ((*cost-cpu* 'mca-test-empty)) (x86-plan-scalar-cost add-p :i64)))
         (fb (x86-mca-fallback-list)))
    (format t "empty-ports fallback: cost ~D == scalar ~D (~A), recorded ~S~%"
            c-mca c-old (= c-mca c-old) fb))
  ;; restore *cost-cpu* to znver4
  (setq *cost-cpu* 'znver4))

;; 4. PPU plans: MCA-priced vs scalar-priced on representative instructions
(let ((names '(isa.ppc::add isa.ppc::addic isa.ppc::andc isa.ppc::cmp isa.ppc::rlwinm
               isa.ppc::slw isa.ppc::lha isa.ppc::lwz isa.ppc::bc)))
  (x86-mca-reset-fallback)
  (let* ((mca-ts (ppu-x86-search names))
         (fb-n (length (x86-mca-fallback-list)))
         (old-ts (let ((*x86-mca-enabled* nil)) (ppu-x86-search names)))
         (variants 0) (mca-cyc 0.0d0) (old-cyc 0.0d0) (mca-dag 0.0d0) (old-dag 0.0d0))
    (loop for mx in mca-ts for ox in old-ts do
      (loop for mv in (cdr mx) for ov in (cdr ox) do
        (incf variants)
        (multiple-value-bind (mr md) (x86-writes-mca (third mv))
          (multiple-value-bind (or-res od) (x86-writes-mca (third ov))
            (when mr (incf mca-cyc (first mr)))
            (when md (incf mca-dag (first md)))
            (when or-res (incf old-cyc (first or-res)))
            (when od (incf old-dag (first od)))))))
    (format t "ppu sample: variants > 0 (~A), znver4 fallbacks ~D, mca-dag <= old-dag (~A), mca-cyc <= old-cyc (~A)~%"
            (> variants 0) fb-n (<= mca-dag (+ old-dag 1.0d-9)) (<= mca-cyc (+ old-cyc 1.0d-9)))))
