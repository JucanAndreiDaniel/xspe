;;;; derive.lisp - unit tests for generic declarative derivation in src/core/ (core_derive).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defun drv-check (label got want)
  (unless (equal got want)
    (error "core_derive FAILED ~A: got ~S, want ~S" label got want)))

(defun drv-check-true (label ok)
  (unless ok
    (error "core_derive FAILED ~A" label)))

;;; 1. derive-solver-context on fixed-width DEFISA + DEFREGS (verifies find-regs + rf-width before rf-storage)
(defisa synth-fixed :width 32 :endian :little :state synth-fixed-state)
(defregs synth-fixed-state
  (gpr :count 16 :width 32 :role :gpr)
  (sr  :width 32 :role :flags :codes t))
(definsn synth-fixed s-addc "00000001 d:4 s:4 ----------------" (:props :delay-slot t)
  (set-reg gpr d (carry-out (gpr d) (gpr s))))

(let ((ctx (derive-solver-context :isa 'synth-fixed)))
  (drv-check "fixed-gpr-width" (solver-context-fact ctx :gpr-width) 32)
  (drv-check "fixed-word-bits" (solver-context-fact ctx :word-bits) 32)
  (drv-check "fixed-word-mask" (solver-context-fact ctx :word-mask) #xFFFFFFFF)
  (drv-check "fixed-endian" (solver-context-fact ctx :endian) :little)
  (drv-check "fixed-delay-slot" (solver-context-fact ctx :has-delay-slot) t)
  (drv-check "fixed-carry-flags" (solver-context-fact ctx :has-carry-flags) t)
  (drv-check "fixed-number-rep" (solver-context-fact ctx :number-rep) :twos-complement))

;;; 2. derive-solver-context on model-parametric DEFISA + DEFREGS ((model-value :xlen))
(defisa synth-param :width 32 :endian :big :state synth-param-state)
(defregs synth-param-state
  (gpr :count 32 :width (model-value :xlen) :role :gpr))
(defmodel synth-param64 :family synth-param-state :role :cpu :isa synth-param64 :xlen 64)
(defisa synth-param64 :width 32 :endian :big :state synth-param-state)

(let ((ctx-unres (derive-solver-context :isa 'synth-param))
      (ctx-m64   (derive-solver-context :isa 'synth-param64)))
  ;; Unresolved model-value must not crash (1- (ash 1 wb)); :gpr-width is nil, falls back to :isa-word-bits (32)
  (drv-check "param-unres-gpr-width" (solver-context-fact ctx-unres :gpr-width) nil)
  (drv-check "param-unres-word-bits" (solver-context-fact ctx-unres :word-bits) 32)
  (drv-check "param-unres-word-mask" (solver-context-fact ctx-unres :word-mask) #xFFFFFFFF)
  ;; Resolved model-value :xlen 64 yields :gpr-width 64 and :word-bits 64 (overriding 32-bit insn width)
  (drv-check "param-m64-gpr-width" (solver-context-fact ctx-m64 :gpr-width) 64)
  (drv-check "param-m64-word-bits" (solver-context-fact ctx-m64 :word-bits) 64)
  (drv-check "param-m64-word-mask" (solver-context-fact ctx-m64 :word-mask) #xFFFFFFFFFFFFFFFF))

;;; 2b. :storage > :width must resolve architectural rf-width first (both model-parametric and fixed)
(defisa synth-stor-param32 :width 32 :endian :little :state synth-stor-param-state)
(defregs synth-stor-param-state
  (gpr :count 32 :width (model-value :xlen) :storage 64 :role :gpr))
(defmodel synth-stor-param32 :family synth-stor-param-state :role :cpu :isa synth-stor-param32 :xlen 32)
(defisa synth-stor-w60 :width 32 :endian :big :state synth-stor-w60-state)
(defregs synth-stor-w60-state
  (gpr :count 8 :width 60 :storage 64 :role :gpr))

(let ((ctx-p32 (derive-solver-context :isa 'synth-stor-param32))
      (ctx-w60 (derive-solver-context :isa 'synth-stor-w60)))
  (drv-check "stor-param32-gpr-width" (solver-context-fact ctx-p32 :gpr-width) 32)
  (drv-check "stor-param32-word-bits" (solver-context-fact ctx-p32 :word-bits) 32)
  (drv-check "stor-param32-word-mask" (solver-context-fact ctx-p32 :word-mask) #xFFFFFFFF)
  (drv-check "stor-w60-gpr-width" (solver-context-fact ctx-w60 :gpr-width) 60)
  (drv-check "stor-w60-word-bits" (solver-context-fact ctx-w60 :word-bits) 60)
  (drv-check "stor-w60-word-mask" (solver-context-fact ctx-w60 :word-mask) #xFFFFFFFFFFFFFFF))

;;; 3. defarchcost / arch-cost-model + solver-infer-cost-facts (must not overwrite *cost-cpu*)
(defvar *derive-saved-cost-cpu* *cost-cpu*)
(defarchcost synth-fixed-cost :isa :synth-fixed :unit :cycle
  :doc "synthetic arch cost model"
  :rows ((:alu   (:x 1 0.5 1 "" :synth))
         (:mul   (:x 4 1.0 1 "" :synth))
         (:div32 (:x 12 6.0 1 "" :synth))
         (:load  (:x 3 0.5 1 "" :synth))))
(drv-check "defarchcost-preserves-cost-cpu" *cost-cpu* *derive-saved-cost-cpu*)
(drv-check "arch-cost-model-lookup" (arch-cost-model :synth-fixed) 'synth-fixed-cost)
(let ((ctx (derive-solver-context :isa 'synth-fixed)))
  (drv-check "arch-cost-alu-lat" (solver-context-fact ctx :alu-lat) 1)
  (drv-check "arch-cost-mul-lat" (solver-context-fact ctx :mul-lat) 4)
  (drv-check "arch-cost-div-lat" (solver-context-fact ctx :div-lat) 12))

;;; 4. derive-gpu-state-profile / derive-gpu-meta-profile from declarative pass-host
(define-pass-host :synth-tbdr
  :architecture :tbdr
  :engines ((:graphics :ops (:draw :clear :resolve :flip) :base-cost 4 :switch-cost 8))
  :pass-cost (:begin 12 :end 12 :load-ram 40 :store-ram 40 :load-clear 4
              :tile-read 1 :pixel-interlock nil)
  :barriers ((:b-color :cost 10 :domains (:color))))

(let ((sp (derive-gpu-state-profile :synth-tbdr))
      (mp (derive-gpu-meta-profile :synth-tbdr)))
  (drv-check "gpustate-tbdr-arch" (getf sp :architecture) :tbdr)
  (drv-check-true "gpustate-tbdr-groups" (and (integerp (getf sp :ngroups)) (> (getf sp :ngroups) 0)))
  (drv-check-true "gpumeta-tbdr-color" (not (null (getf mp :color-meta))))
  (drv-check-true "gpumeta-tbdr-depth" (not (null (getf mp :depth-meta)))))

;;; 4b. derive-gpu-state-profile on :imr pass-host exercises gpustate-barrier-cost on compiled :barriers plists
(define-pass-host :synth-imr
  :architecture :imr
  :engines ((:graphics :ops (:draw :clear :resolve :flip) :base-cost 4 :switch-cost 18))
  :pass-cost (:begin 20 :end 10 :load-ram 40 :store-ram 40 :load-clear 4)
  :barriers ((:b-color :cost 14 :domains (:color))
             (:b-depth :cost 11 :domains (:depth))
             (:b-all   :cost 30 :domains (:all))))

(let* ((sp (derive-gpu-state-profile :synth-imr))
       (grps (getf sp :groups))
       (rt-g (assoc :render-target grps))
       (ds-g (assoc :depth-stencil grps))
       (bl-g (assoc :blend grps))
       (ra-g (assoc :raster grps)))
  (drv-check "gpustate-imr-arch" (getf sp :architecture) :imr)
  (drv-check "gpustate-imr-rt-stall" (getf (cdr rt-g) :stall-cost) 20)
  (drv-check "gpustate-imr-ds-stall" (getf (cdr ds-g) :stall-cost) 11)
  (drv-check "gpustate-imr-bl-stall" (getf (cdr bl-g) :stall-cost) 14)
  (drv-check "gpustate-imr-ra-stall" (getf (cdr ra-g) :stall-cost) 18))

(define-pass-host :synth-imr-all
  :architecture :imr
  :engines ((:graphics :ops (:draw :clear) :base-cost 4 :switch-cost 24))
  :pass-cost (:begin 25 :end 10 :load-ram 40 :store-ram 40 :load-clear 4)
  :barriers ((:b-global :cost 19 :domains (:all))))

(let* ((sp (derive-gpu-state-profile :synth-imr-all))
       (grps (getf sp :groups)))
  (drv-check "gpustate-imr-all-ds-stall" (getf (cdr (assoc :depth-stencil grps)) :stall-cost) 19)
  (drv-check "gpustate-imr-all-bl-stall" (getf (cdr (assoc :blend grps)) :stall-cost) 19))

;;; 5. defpoolcost / register-pool-cost / pool-costs
(defpoolcost synth-pool-cpu :threads 4 :start 12000 :item 40 :call 5 :machine "synth-4t")
(defpoolcost synth-pool-cpu :threads 16 :start 48000 :item 32 :call 4 :machine "synth-16t")
(let ((p4  (pool-costs 'synth-pool-cpu 4))
      (p12 (pool-costs 'synth-pool-cpu 12)))
  (drv-check "pool-exact-start" (getf p4 :start) 12000)
  (drv-check "pool-nearest-threads" (getf p12 :threads) 16)
  (drv-check "pool-nearest-start" (getf p12 :start) 48000))

;;; 6. register-gpu-slot-host / gpu-slot-affinity (including :vk-rocm) / gpu-slot-cpu-p
(drv-check "vk-rocm-affinity" (gpu-slot-affinity '(:host :vk-rocm)) :cu-mask)
(drv-check "rocm-affinity" (gpu-slot-affinity '(:host :rocm)) :cu-mask)
(drv-check "sw-affinity" (gpu-slot-affinity '(:host :sw)) :threads)
(register-gpu-slot-host :synth-cpu-host :role :cpu :affinity :threads :shared t :cover-dispatch nil)
(drv-check-true "custom-cpu-host-p" (gpu-slot-cpu-p '(:host :synth-cpu-host)))
(drv-check-true "custom-cpu-shared-p" (gpu-slot-shared-p '(:host :synth-cpu-host)))
(drv-check "custom-cpu-affinity" (gpu-slot-affinity '(:host :synth-cpu-host)) :threads)

;;; 7. register-step-probe-encoder / step-encode-probe (plist descriptor and function encoder)
(register-step-probe-encoder :synth-plist '(:code 9 :args 2))
(drv-check "step-probe-plist" (step-encode-probe '(:synth-plist 11 22)) '(9 0 0 11 22))
(register-step-probe-encoder :synth-fn (lambda (at) (list 10 (first at) 0 0 1)))
(drv-check "step-probe-fn" (step-encode-probe '(:synth-fn 77)) '(10 77 0 0 1))

;;; 8. 32-bit :stack-unit :slots DEFABI alignment (2 slots, not 8) & :aapcs32 variadic :f64 return
(defabi-isa-numbered synth-fixed "R" 16)
(defabi synth-slots32 :isa synth-fixed :ref "synthetic"
  :frame (:linkage 0 :param-save 0)
  :u64-arg-align t
  :hook-layout (:int-tag :r :pair-tag :rr :float-tag :f :stack-unit :slots)
  :word-bits 32
  :sp "R15" :grows :down :align 8 :red-zone 0
  :fp nil :link "R14"
  :args (:int ("R0" "R1") :float ("F0"))
  :results (:int ("R0" "R1") :float ("F0"))
  :callee-saved ("R4" "R5"))

;; R0, R1 fill integer regs; 3rd arg (:u32) -> (:stack 0); 4th arg (:u64) aligns to 2 slots -> (:stack 2);
;; 5th arg (:u32) -> (:stack 4).
(drv-check "slots32-u64-align"
           (hook-layout :synth-slots32 '((a :u32) (b :u32) (c :u32) (d :u64) (e :u32)))
           '((:r 0) (:r 1) (:stack 0) (:stack 2) (:stack 4)))
(drv-check "aapcs32-f64-normal-ret" (hook-ret-place :aapcs32 :f64 nil) '(:d 0))
(drv-check "aapcs32-f64-variadic-ret" (hook-ret-place :aapcs32 :f64 t) '(:rr 0))

(format t "core_derive: all checks passed~%")
