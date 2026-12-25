;;;; pool.lisp - what a pool of threads costs on a CPU of a cost model: measured props, by model.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The pool of resolute/common/ctilpool.h (ctil's engines' workers, tools/btil/src/pool.c; the
;;;; unix resolute's host_par_for) runs an independent loop's iterations on threads (docs/ctil.md,
;;;; "Independent loops"). What it costs is a fact of the machine, as a cost model's rows are, but
;;;; no ucas table has it, so it is measured and attached to the model: either as the :pool-costs
;;;; property on a cost model / DEFCOSTKINDS :profiles entry, or registered declaratively via
;;;; REGISTER-POOL-COST / DEFPOOLCOST into *POOL-COSTS*. ctil's plan engine
;;;; (tools/ctil/src/plancore.lisp) reads the entry of the build CPU's model via POOL-COSTS; a
;;;; model with no entry gets the fixed plan, and plancore says so.
;;;;
;;;; An entry: (model :threads W :start S :item I :call C :machine "..."), in the model's unit
;;;; (cycles of the core). Multiple entries may share MODEL for different core/thread counts W;
;;;; POOL-COSTS picks an exact (MODEL, THREADS) match when THREADS is given, else the closest
;;;; measured thread count for MODEL (ties prefer fewer threads):
;;;;   :threads  the pool's size with its caller when it was measured: the online CPUs
;;;;   :start    a loop of W empty iterations on the made pool: the wake of the W - 1 threads and the
;;;;             wait for the last (the pool is made once, at the first loop of a process: not here)
;;;;   :item     each iteration more, in a loop of 2^20 empty ones: the shared counter's atomic add
;;;;             under contention, the call of the iteration's function
;;;;   :call     a call of an empty function through a pointer, the caller alone
;;;;
;;;; How: tools/ctil/tests/poolbench.c (its header), the median of 9 runs each, cycles from ns by
;;;; the clock it measures (a chain of 2^28 dependent adds). Repeat it on an idle machine: a loaded
;;;; one gives a start twice as long.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defvar *pool-costs* nil
    "(model :threads W :start S :item I :call C :machine TEXT) for each cost model measured; the
     file's header says what each is and how it was measured. Populated via REGISTER-POOL-COST /
     DEFPOOLCOST and overridable by dynamic binding.")

  (defun pool-cost-model-key (model)
    "Canonical uppercase string key for MODEL (cost-model struct, symbol, or string)."
    (cond ((and (fboundp 'cost-model-p) (funcall 'cost-model-p model))
           (string-upcase (funcall 'costm-name model)))
          ((symbolp model) (string-upcase (symbol-name model)))
          ((stringp model) (string-upcase model))
          (t (error "pool-costs: expected cost model, symbol, or string, got ~S" model))))

  (defun pool-cost-normalize-entries (raw)
    "Normalize a :pool-costs property value (single plist or list of plists) to a list of plists."
    (cond ((null raw) nil)
          ((and (consp raw) (keywordp (car raw))) (list raw))
          ((and (consp raw) (consp (car raw))) raw)
          (t nil)))

  (defun pool-cost-pick (plists threads)
    "Pick the best pool-cost plist from PLISTS for THREADS.
     When THREADS is nil or <= 0, returns the first entry; otherwise picks the closest
     :threads match (ties prefer fewer threads)."
    (when plists
      (when (or (null threads) (<= threads 0))
        (return-from pool-cost-pick (car plists)))
      (let ((best nil) (best-diff 0) (best-w 0))
        (dolist (p plists best)
          (let* ((w (or (getf p :threads) 0))
                 (d (abs (- w threads))))
            (when (or (null best)
                      (< d best-diff)
                      (and (= d best-diff) (< w best-w)))
              (setq best p best-diff d best-w w)))))))

  (defun register-pool-cost (model &rest props)
    "Declaratively register measured thread-pool costs for MODEL (:threads W :start S :item I :call C ...).
     Replaces an existing entry with the same (MODEL, :threads) in place; otherwise appends so
     the first registered SKU stays the default for 1-arg POOL-COSTS."
    (let* ((key (pool-cost-model-key model))
           (w (getf props :threads))
           (entry (cons key (copy-list props)))
           (replaced nil))
      (setq *pool-costs*
            (mapcar (lambda (e)
                      (if (and (string= (pool-cost-model-key (car e)) key)
                               (eql (getf (cdr e) :threads) w))
                          (progn (setq replaced t) entry)
                          e))
                    *pool-costs*))
      (unless replaced
        (setq *pool-costs* (append *pool-costs* (list entry))))
      entry))

  (defmacro defpoolcost (model &rest props)
    "Declare measured thread-pool costs for cost model MODEL at compile and load time."
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (register-pool-cost ',model ,@props)))

  (defun pool-cost-model-entries (model want)
    "Read :pool-costs entries declared on MODEL's cost model or on any DEFCOSTKINDS :profiles entry."
    (let ((raw nil))
      (when (fboundp 'cost-model-prop)
        (setq raw (funcall 'cost-model-prop model :pool-costs nil)))
      (when (and (null raw) (boundp '*cost-kinds*))
        (dolist (entry *cost-kinds*)
          (let ((profs (getf (cdr entry) :profiles)))
            (dolist (prof profs)
              (when (and (consp prof) (string= (pool-cost-model-key (car prof)) want))
                (let ((pc (getf (cdr prof) :pool-costs)))
                  (when pc
                    (setq raw pc)
                    (return))))))
          (when raw (return))))
      (pool-cost-normalize-entries raw)))

  (defun pool-costs (model &optional threads)
    "the plist of the pool's costs on cost model MODEL (cost-model, symbol, or string, any case),
     or nil when none was measured. Checks *POOL-COSTS* first (honoring REGISTER-POOL-COST and
     dynamic overrides), then falls back to MODEL's :pool-costs property (via COST-MODEL-PROP or
     DEFCOSTKINDS :profiles). When THREADS is a positive integer and multiple entries share MODEL,
     prefers an exact :threads match and otherwise picks the closest measured thread count (ties
     prefer fewer threads)."
    (let* ((want (pool-cost-model-key model))
           (registered
             (loop for e in *pool-costs*
                   when (and (consp e) (string= (pool-cost-model-key (car e)) want))
                     collect (cdr e)))
           (entries (or registered (pool-cost-model-entries model want))))
      (pool-cost-pick entries threads)))

  ;; Committed host measurements registered via REGISTER-POOL-COST so standalone core tests
  ;; (tests/core/pool_costs.lisp) and ctil's plan engine work without loading every ISA's cost files.
  ;; New models may either call DEFPOOLCOST/REGISTER-POOL-COST or attach :pool-costs directly on
  ;; DEFCOSTMODEL / DEFARCHCOST / DEFCOSTKINDS :profiles.
  (dolist (row
           '(;; Intel Core i5-9400 (Coffee Lake, 6 cores, no SMT), FreeBSD 15.0, clang 19, on fbsd-srv, 2026-12-10:
             ;; idle, clock 3.85 cycles/ns
             ("SKL" :threads 6 :start 22400 :item 72 :call 6
              :machine "i5-9400, FreeBSD 15.0, tools/ctil/tests/poolbench.c 2026-12-10")
             ;; Intel Core i7-14700K (Raptor Lake, 8P+12E = 20 cores / 28 threads), Linux 7.2.15-tkg-eevdf-gentoo-llvm22-raptorlake, 2026-12-21:
             ;; clock 5.587 cycles/ns (start 102214, item 65.0, call 4.0)
             ("RPL" :threads 28 :start 102214 :item 65 :call 4
              :machine "Intel Core i7-14700K (16+12), Linux 7.2.15-tkg-eevdf-gentoo-llvm22-raptorlake, tools/ctil/tests/poolbench.c 2026-12-21")
             ;; AMD Ryzen 5 3550H with Radeon Vega Mobile Gfx (8 threads), Linux 7.3.9-1-cachyos, clang 23.1.7, 2026-12-20:
             ;; clock 3.64 cycles/ns (start 69296, item 55.2, call 5.8)
             ("ZNVER1" :threads 8 :start 69296 :item 55 :call 6
              :machine "AMD Ryzen 5 3550H with Radeon Vega Mobile Gfx, Linux 7.3.9-1-cachyos, clang 23.1.7, tools/ctil/tests/poolbench.c 2026-12-20")
             ;; AMD Ryzen 7 3700X (Zen 2, 8 cores / 16 threads), Gentoo Linux, clang 22, 2026-12-20:
             ;; idle, clock 4.026 cycles/ns (start 78808, item 28.8, call 5.0)
             ("ZNVER2" :threads 16 :start 78808 :item 29 :call 5
              :machine "Ryzen 7 3700X, Gentoo Linux, clang 22, tools/ctil/tests/poolbench.c 2026-12-20")
             ;; AMD Ryzen 5 3600 6-Core Processor (12 threads), Linux 7.3.9-1-cachyos, clang 23.1.7, 2026-12-20:
             ;; clock 4.02 cycles/ns (start 107860, item 29.9, call 5.0)
             ("ZNVER2" :threads 12 :start 107860 :item 30 :call 5
              :machine "AMD Ryzen 5 3600 6-Core Processor, Linux 7.3.9-1-cachyos, clang 23.1.7, tools/ctil/tests/poolbench.c 2026-12-20")
             ;; AMD Custom APU 0932 (Steam Deck, Zen 2, 4 cores / 8 threads), Linux 7.3.9-valve1-1-neptune-73, 2026-12-20:
             ;; clock 2.529 cycles/ns (start 37531, item 35.7, call 4.3)
             ("ZNVER2" :threads 8 :start 37531 :item 36 :call 4
              :machine "AMD Custom APU 0932 (Steam Deck), Linux 7.3.9-valve1-1-neptune-73, tools/ctil/tests/poolbench.c 2026-12-20")
             ;; AMD Ryzen 5 7500F (Zen 4, 6 cores / 12 threads), Linux 6.18.60, clang 23.1.6, 2026-12-14:
             ;; idle, clock 5.20 cycles/ns (median of 3x9 runs: start 51746, item 44.3, call 6.0)
             ("ZNVER4" :threads 12 :start 51746 :item 44 :call 6
              :machine "Ryzen 5 7500F, Linux 6.18.60, clang 23.1.6, tools/ctil/tests/poolbench.c 2026-12-14")
             ;; AMD Ryzen 9 9950X3D (Zen 5, 16 cores / 32 threads), Linux 7.3.10-1-cachyos, clang 23.1.7, 2026-12-21:
             ;; idle, clock 5.461 cycles/ns (median of 5x9 runs: start 189511, item 52.6, call 6.0)
             ("ZNVER5" :threads 32 :start 189511 :item 53 :call 6
              :machine "AMD Ryzen 9 9950X3D 16-Core Processor, Linux 7.3.10-1-cachyos, clang 23.1.7, tools/ctil/tests/poolbench.c 2026-12-21")
             ;; Generic CPU cost model (src/core/cost/generic.lisp): independent medians across the
             ;; 7 SKL..ZNVER4 measured entries above (:threads 12, :start 69296, :item 44, :call 5).
             ("GENERIC-CPU" :threads 12 :start 69296 :item 44 :call 5
              :machine "median of measured entries in *pool-costs* (generic.lisp methodology)")))
    (apply #'register-pool-cost (car row) (cdr row))))
