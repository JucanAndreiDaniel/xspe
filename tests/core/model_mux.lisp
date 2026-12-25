;;;; model_mux.lisp - verification of machine revision models & opt-in runtime multiplexing (src/core/model.lisp):
;;;;   1. Single subscribed revision: zero-cost constant folding (no CASE, MODEL-SELECT-ID, or *MODEL-SELECT*)
;;;;   2. Multi-revision smart partial evaluation: shared properties/features/clauses still constant-fold
;;;;   3. Multi-revision runtime dispatch: differing properties/features dispatch via static-subset u8 selector
;;;;   4. Existing ISA WITH-ISA / WITH-MODEL compatibility and nested scope precedence
;;;;   5. Three-revision outcome grouping (shared indices merged into one CASE arm)
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

;; ---- Test families and models --------------------------------------------------

;; 1. Single-revision machine family (zero-cost default)
(define-model-family nx-solo :role :machine)
(defmodel erista-solo :family nx-solo :role :machine
  :soc :t210
  :features (:tegra-x1 :t210 :rcm-bug :lpddr4 :shared-bus)
  :dram-mib 4096
  :cpu-max-mhz 1785
  :gpu-docked-mhz 768
  :gpu-handheld-mhz 384)

;; 2. Dual-revision machine family (opt-in runtime multiplexing: erista + mariko)
(define-model-family nx-mux :role :machine)
(defmodel erista :family nx-mux :role :machine
  :soc :t210
  :features (:tegra-x1 :t210 :rcm-bug :lpddr4 :shared-bus)
  :dram-mib 4096
  :cpu-max-mhz 1785
  :gpu-docked-mhz 768
  :gpu-handheld-mhz 384)
(defmodel mariko :family nx-mux :role :machine
  :soc :t210b01
  :features (:tegra-x1-plus :t210b01 :lpddr4x :low-power-soc :shared-bus)
  :dram-mib 4096
  :cpu-max-mhz 1785
  :gpu-docked-mhz 768
  :gpu-handheld-mhz 460)

;; 3. Toy CPU ISA model (verifying zero regression on ISA scope & nesting)
(defisa mux-isa :width 16 :endian :little :state u32)
(defmodel mux-cpu :family mux-isa :isa mux-isa :role :cpu
  :features (:cpu-feat)
  :xlen 64)

;; 4. Three-revision machine family (grouping models that share an outcome)
(define-model-family tri-board :role :machine)
(defmodel tri-a :family tri-board :role :machine :features (:old-io) :tier 1)
(defmodel tri-b :family tri-board :role :machine :features (:new-io) :tier 2)
(defmodel tri-c :family tri-board :role :machine :features (:old-io :extra) :tier 1)

;; ---- Macroexpansion inspection helper ------------------------------------------

(defmacro %expand-1 (form &environment env)
  `',(macroexpand-1 form env))

;; ---- Static-subset runtime functions -------------------------------------------

(defun solo-handheld-mhz ()
  (with-machine-model (nx-solo)
    (model-value :gpu-handheld-mhz)))

(defun solo-rev-code ()
  (with-machine-model (nx-solo)
    (model-case
      (:erista-solo 101)
      (t 999))))

(defun mux-dram-mib ()
  (with-machine-model (nx-mux)
    (model-value :dram-mib)))

(defun mux-handheld-mhz ()
  (with-machine-model (nx-mux)
    (model-value :gpu-handheld-mhz)))

(defun mux-has-t210 ()
  (with-machine-model (nx-mux)
    (model-has :t210)))

(defun mux-has-t210b01 ()
  (with-machine-model (nx-mux)
    (model-has :t210b01)))

(defun mux-has-rcm ()
  (machine-model-has nx-mux :rcm-bug))

(defun mux-soc-code ()
  (with-machine-model (nx-mux)
    (feature-case
      (:t210 1)
      (:t210b01 2)
      (t 0))))

(defun mux-rev-code ()
  (with-machine-model (nx-mux)
    (model-case
      (:erista 10)
      (:mariko 20)
      (t 0))))

(defun mux-rev-via-family-kw ()
  (model-case :family nx-mux
    (:erista 11)
    (:mariko 22)
    (t 0)))

(defun mux-nested-inner-machine ()
  (with-isa (mux-isa)
    (with-machine-model (nx-mux)
      (model-value :gpu-handheld-mhz))))

(defun mux-nested-inner-isa ()
  (with-machine-model (nx-mux)
    (with-model (mux-isa)
      (model-value :xlen))))

(defun mux-nested-with-isa-xlen ()
  (with-machine-model (nx-mux)
    (with-isa (mux-isa)
      (model-value :xlen))))

(defun mux-nested-with-isa-feat ()
  (with-machine-model (nx-mux)
    (with-isa (mux-isa)
      (model-has :cpu-feat))))

(defun isa-direct-feat ()
  (with-isa (mux-isa)
    (model-has :cpu-feat)))

(defun tri-tier ()
  (with-machine-model (tri-board)
    (model-value :tier)))

;; ---- Verification suite --------------------------------------------------------

(let ((failures 0))
  (labels
    ((check (label ok &optional detail)
       (unless ok
         (incf failures)
         (format t "FAIL ~A~@[ (~S)~]~%" label detail)))
     (tree-has-any-p (tree syms)
       (cond ((symbolp tree) (and (member tree syms) t))
             ((consp tree) (or (tree-has-any-p (car tree) syms)
                               (tree-has-any-p (cdr tree) syms)))
             (t nil)))
     (runtime-free-p (form)
       (not (tree-has-any-p form '(case model-select-id set-model-select-id
                                   *model-select* model-active-index active-model-id)))))

    ;; 1. Single subscribed model: pure zero-cost constant folding
    (let ((e-mcase (with-machine-model (nx-solo)
                     (%expand-1 (model-case (:erista-solo 101) (:mariko 202) (t 999)))))
          (e-fcase (with-machine-model (nx-solo)
                     (%expand-1 (feature-case (:t210 201) (:t210b01 202) (t 0)))))
          (e-mval  (with-machine-model (nx-solo)
                     (%expand-1 (model-value :gpu-handheld-mhz))))
          (e-mhas1 (with-machine-model (nx-solo)
                     (%expand-1 (model-has :t210))))
          (e-mhas0 (with-machine-model (nx-solo)
                     (%expand-1 (model-has :t210b01))))
          (e-idx   (macroexpand-1 '(active-model-id nx-solo)))
          (e-set   (macroexpand-1 '(set-active-model nx-solo erista-solo)))
          (e-set0  (macroexpand-1 '(set-active-model-index nx-solo 0)))
          (e-mmval (macroexpand-1 '(machine-model-value nx-solo :dram-mib))))
      (check "solo-not-mux" (null (model-multiplexed-p nx-solo)))
      (check "solo-mcase-fold" (and (equal e-mcase '(progn 101)) (runtime-free-p e-mcase)) e-mcase)
      (check "solo-fcase-fold" (and (equal e-fcase '(progn 201)) (runtime-free-p e-fcase)) e-fcase)
      (check "solo-mval-fold"  (and (eql e-mval 384) (runtime-free-p e-mval)) e-mval)
      (check "solo-mhas-t"     (and (eq e-mhas1 t) (runtime-free-p e-mhas1)) e-mhas1)
      (check "solo-mhas-nil"   (and (eq e-mhas0 nil) (runtime-free-p e-mhas0)) e-mhas0)
      (check "solo-idx-const"  (eql e-idx 0) e-idx)
      (check "solo-set-const"  (eql e-set 0) e-set)
      (check "solo-set0-const" (eql e-set0 0) e-set0)
      (check "solo-mmval-fold" (eql e-mmval 4096) e-mmval)
      (check "solo-rt-val"     (= (solo-handheld-mhz) 384))
      (check "solo-rt-case"    (= (solo-rev-code) 101))
      (check "solo-clamp-oob"  (= (set-active-model-index nx-solo 7) 0)))
    (format t "single-model-zero-cost: ok~%")

    ;; 2. Multi-revision smart partial evaluation: shared properties/features/clauses still fold
    (let ((e-dram   (with-machine-model (nx-mux) (%expand-1 (model-value :dram-mib))))
          (e-cpu    (with-machine-model (nx-mux) (%expand-1 (model-value :cpu-max-mhz))))
          (e-dock   (with-machine-model (nx-mux) (%expand-1 (model-value :gpu-docked-mhz))))
          (e-sh-t   (with-machine-model (nx-mux) (%expand-1 (model-has :shared-bus))))
          (e-sh-nil (with-machine-model (nx-mux) (%expand-1 (model-has :absent-feat))))
          (e-mc-sh  (with-machine-model (nx-mux) (%expand-1 (model-case ((:erista :mariko) 77) (t 0)))))
          (e-fc-sh  (with-machine-model (nx-mux) (%expand-1 (feature-case (:absent-feat 1) (t 99)))))
          (e-mc-eq  (with-machine-model (nx-mux) (%expand-1 (model-case (:erista 55) (:mariko 55))))))
      (check "mux-is-mux"      (eq (model-multiplexed-p nx-mux) t))
      (check "mux-id-erista"   (= (model-id nx-mux erista) 0))
      (check "mux-id-mariko"   (= (model-id nx-mux mariko) 1))
      (check "mux-dram-fold"   (and (eql e-dram 4096) (runtime-free-p e-dram)) e-dram)
      (check "mux-cpu-fold"    (and (eql e-cpu 1785) (runtime-free-p e-cpu)) e-cpu)
      (check "mux-dock-fold"   (and (eql e-dock 768) (runtime-free-p e-dock)) e-dock)
      (check "mux-feat-t-fold" (and (eq e-sh-t t) (runtime-free-p e-sh-t)) e-sh-t)
      (check "mux-feat-f-fold" (and (eq e-sh-nil nil) (runtime-free-p e-sh-nil)) e-sh-nil)
      (check "mux-mcase-fold"  (and (equal e-mc-sh '(progn 77)) (runtime-free-p e-mc-sh)) e-mc-sh)
      (check "mux-fcase-fold"  (and (equal e-fc-sh '(progn 99)) (runtime-free-p e-fc-sh)) e-fc-sh)
      (check "mux-mcase-eq"    (and (equal e-mc-eq '(progn 55)) (runtime-free-p e-mc-eq)) e-mc-eq))
    (format t "multi-model-partial-eval: ok~%")

    ;; 3. Multi-revision runtime dispatch: differing properties & features dispatch cleanly
    (let ((e-hh   (with-machine-model (nx-mux) (%expand-1 (model-value :gpu-handheld-mhz))))
          (e-t210 (with-machine-model (nx-mux) (%expand-1 (model-has :t210))))
          (e-fc   (with-machine-model (nx-mux) (%expand-1 (feature-case (:t210 1) (:t210b01 2) (t 0)))))
          (e-mc   (with-machine-model (nx-mux) (%expand-1 (model-case (:erista 10) (:mariko 20))))))
      (check "mux-hh-emits-case"   (and (consp e-hh) (eq (car e-hh) 'case)
                                        (tree-has-any-p e-hh '(model-select-id))) e-hh)
      (check "mux-t210-emits-case" (and (consp e-t210) (eq (car e-t210) 'case)) e-t210)
      (check "mux-fc-emits-case"   (and (consp e-fc) (eq (car e-fc) 'case)) e-fc)
      (check "mux-mc-emits-case"   (and (consp e-mc) (eq (car e-mc) 'case)) e-mc))
    ;; Default active revision is index 0 (erista)
    (check "rt-default-id"      (= (active-model-id nx-mux) 0))
    (check "rt-erista-dram"     (= (mux-dram-mib) 4096))
    (check "rt-erista-hh"       (= (mux-handheld-mhz) 384))
    (check "rt-erista-t210"     (eq (mux-has-t210) t))
    (check "rt-erista-t210b01"  (eq (mux-has-t210b01) nil))
    (check "rt-erista-rcm"      (eq (mux-has-rcm) t))
    (check "rt-erista-soc"      (= (mux-soc-code) 1))
    (check "rt-erista-rev"      (= (mux-rev-code) 10))
    (check "rt-erista-kw"       (= (mux-rev-via-family-kw) 11))
    ;; Switch to mariko (index 1)
    (check "rt-set-mariko"      (= (set-active-model nx-mux mariko) 1))
    (check "rt-mariko-id"       (= (active-model-id nx-mux) 1))
    (check "rt-mariko-dram"     (= (mux-dram-mib) 4096))
    (check "rt-mariko-hh"       (= (mux-handheld-mhz) 460))
    (check "rt-mariko-t210"     (eq (mux-has-t210) nil))
    (check "rt-mariko-t210b01"  (eq (mux-has-t210b01) t))
    (check "rt-mariko-rcm"      (eq (mux-has-rcm) nil))
    (check "rt-mariko-soc"      (= (mux-soc-code) 2))
    (check "rt-mariko-rev"      (= (mux-rev-code) 20))
    (check "rt-mariko-kw"       (= (mux-rev-via-family-kw) 22))
    ;; Switch back to erista (index 0) and test runtime index clamping
    (check "rt-set-erista"      (= (set-active-model nx-mux erista) 0))
    (check "rt-back-hh"         (= (mux-handheld-mhz) 384))
    (check "rt-set-idx-1"       (= (set-active-model-index nx-mux 1) 1))
    (check "rt-idx-1-hh"        (= (mux-handheld-mhz) 460))
    (check "rt-set-idx-clamp"   (= (set-active-model-index nx-mux 99) 0))
    (check "rt-clamp-hh"        (= (mux-handheld-mhz) 384))
    (format t "multi-model-runtime-dispatch: ok~%")

    ;; 4. Existing ISA WITH-ISA / WITH-MODEL compatibility and nested scopes
    (let ((e-isa         (with-isa (mux-isa) (%expand-1 (model-value :xlen))))
          (e-isa-feat    (with-isa (mux-isa) (%expand-1 (model-has :cpu-feat))))
          (e-in-isa      (with-machine-model (nx-mux) (with-model (mux-isa) (%expand-1 (model-value :xlen)))))
          (e-in-wisa     (with-machine-model (nx-mux) (with-isa (mux-isa) (%expand-1 (model-value :xlen)))))
          (e-in-wisa-f   (with-machine-model (nx-mux) (with-isa (mux-isa) (%expand-1 (model-has :cpu-feat))))))
      (check "isa-xlen-fold"         (and (eql e-isa 64) (runtime-free-p e-isa)) e-isa)
      (check "isa-feat-fold"         (and (eq e-isa-feat t) (runtime-free-p e-isa-feat)) e-isa-feat)
      (check "isa-direct-feat-rt"    (eq (isa-direct-feat) t))
      (check "nested-isa-fold"       (and (eql e-in-isa 64) (runtime-free-p e-in-isa)) e-in-isa)
      (check "nested-with-isa-fold"  (and (eql e-in-wisa 64) (runtime-free-p e-in-wisa)) e-in-wisa)
      (check "nested-with-isa-feat"  (and (eq e-in-wisa-f t) (runtime-free-p e-in-wisa-f)) e-in-wisa-f)
      (check "nested-isa-val"        (= (mux-nested-inner-isa) 64))
      (check "nested-with-isa-xlen"  (= (mux-nested-with-isa-xlen) 64))
      (check "nested-with-isa-rt"    (eq (mux-nested-with-isa-feat) t))
      (set-active-model nx-mux mariko)
      (check "nested-machine-val"    (= (mux-nested-inner-machine) 460))
      (set-active-model nx-mux erista)
      (check "nested-machine-back"   (= (mux-nested-inner-machine) 384)))
    (format t "isa-and-nested-scope: ok~%")

    ;; 5. Three-revision outcome grouping (indices 0 and 2 merged into one arm)
    (let ((e-tri (macroexpand-1 '(machine-model-value tri-board :tier))))
      (check "tri-is-case"      (and (consp e-tri) (eq (car e-tri) 'case)) e-tri)
      (check "tri-two-arms"     (= (length (cddr e-tri)) 2) e-tri)
      (check "tri-grouped-0-2"  (equal (car (third e-tri)) '(0 2)) e-tri)
      (check "tri-a-val"        (= (tri-tier) 1))
      (set-active-model tri-board tri-b)
      (check "tri-b-val"        (= (tri-tier) 2))
      (set-active-model tri-board tri-c)
      (check "tri-c-val"        (= (tri-tier) 1)))
    (format t "three-way-grouping: ok~%")

    (format t "core_model_mux failures: ~D~%" failures)))
