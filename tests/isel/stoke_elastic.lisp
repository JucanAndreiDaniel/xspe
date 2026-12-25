;;;; stoke_elastic.lisp - Phase 1.5 ruling 2(b) & Step 4: live runtime %LOOP-PRICES and elastic STOKE chains
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Runs WITHOUT --set isel-stoke-chains=... and WITHOUT build-time XSPE_CTIL_GPU_CAL, using runtime
;;;; --gpu-cal gpucal_fixture.txt to verify:
;;;;   1. Machine-independent stage-4 engines expose live %LOOP-PRICES for STKC-SEARCH, HLK-HOLES, and MTCG-RUN.
;;;;   2. Runtime --gpu-cal dynamically injects GPU slot 0 and step cost without rebuilding ctil.
;;;;   3. Unpinned ISEL-STOKE-CHAINS scales monotonically with (effort-spent) across effort budgets.
(in-package :isel)
(setq *print-pretty* nil)

(when (%setting "isel-stoke-chains")
  (error "stoke_elastic must run unpinned (got --set isel-stoke-chains=~S)" (%setting "isel-stoke-chains")))

;; 1. All three primary isel compute engines expose machine-independent loop tables merged with runtime devices
(dolist (fn '("STKC-SEARCH" "HLK-HOLES" "MTCG-RUN"))
  (let ((p (%loop-prices fn)))
    (unless p
      (error "stoke_elastic: (%loop-prices ~S) returned NIL on standard multi-target ctil" fn))
    (let* ((doms (getf p :domains))
           (kinds (mapcar (lambda (d) (getf d :kind)) doms)))
      (unless (and (member 0 kinds) (member 1 kinds) (member 2 kinds))
        (error "stoke_elastic: ~A missing expected runtime domains (0/1/2), got ~S" fn kinds))
      (unless (> (getf p :step) 0)
        (error "stoke_elastic: ~A has zero :step in ~S" fn p))
      (format t "loop ~A: domains=~D kinds=~S step=~D ok~%" fn (length doms) kinds (getf p :step)))))

;; 2. Unpinned ISEL-STOKE-CHAINS scales monotonically with effort-spent (not stuck at default 8!)
;; Derive the upper effort step count from STKC-SEARCH's live loop price table so the test reaches
;; +stk-chains+ on every host CPU model and core count (not only fast/high-core CPUs where 500k steps
;; already exceed 256 worker chains).
(let* ((prices (%loop-prices "STKC-SEARCH"))
       (step (max 1 (getf prices :step)))
       (hi-steps
         (multiple-value-bind (n-max d-max max-price)
             (passplan-prices-within prices (ash 1 60) 1 +stk-chains+)
           (declare (ignore d-max))
           (unless (and (= n-max +stk-chains+) max-price)
             (error "stoke_elastic: STKC-SEARCH cannot price +stk-chains+ (~D): n=~D price=~S"
                    +stk-chains+ n-max max-price))
           (+ (floor max-price step) 2)))
       (ladder (list 1
                     (max 1 (floor hi-steps 1000))
                     (max 1 (floor hi-steps 100))
                     (max 1 (floor hi-steps 10))
                     (max 1 (floor hi-steps 4))
                     (max 1 (floor hi-steps 2))
                     hi-steps))
       (effort-cap (+ hi-steps 1000000))
       (prev 0)
       (counts nil))
  (dolist (steps ladder)
    (with-effort (effort-cap)
      (dotimes (i steps) (effort-check))
      (multiple-value-bind (n why) (isel-stoke-chains)
        (when (< n prev)
          (error "stoke_elastic: non-monotonic chain count at ~D steps: ~D < ~D (~A)" steps n prev why))
        (setq prev n)
        (push (cons steps n) counts))))
  (setq counts (nreverse counts))
  (let ((lo (cdr (first counts)))
        (hi (cdr (car (last counts)))))
    (unless (< lo hi)
      (error "stoke_elastic: chain count did not scale with effort: ~S" counts))
    (unless (= hi +stk-chains+)
      (error "stoke_elastic: expected high-effort budget (~D steps) to reach +stk-chains+ (~D), got ~D (~S)"
             hi-steps +stk-chains+ hi counts))
    (format t "elastic scaling verified: lo=~D hi=~D hi-steps=~D counts=~S~%" lo hi hi-steps counts)))

;; 3. Outside WITH-EFFORT, unpinned falls back cleanly to *isel-stoke-nchains* (8)
(multiple-value-bind (n why) (isel-stoke-chains)
  (unless (= n *isel-stoke-nchains*)
    (error "stoke_elastic: outside pass expected default ~D, got ~D (~A)" *isel-stoke-nchains* n why))
  (format t "outside-pass default verified: ~D~%" n))
