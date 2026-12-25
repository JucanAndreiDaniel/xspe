;;;; passplan.lisp - Lowered C99 test for the zero-allocation Data-Oriented heterogeneous DAG evaluator
;;;; (pp-rt-table, pp-rt-dag, pp-rt-pick-domain, pp-rt-set-domain-avail, pp-rt-solve-dag in src/core/passplan.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

;; Declarative 3-domain asymmetric topology (PPU / SPU 256 KiB Local Store / RSX)
(define-pass-host :rt-cell
  :architecture :heterogeneous
  :engines ((:ppu :memory :xdr :pass-capable nil
                  :ops (:dispatch :copy :fill :clear :write-back :flip)
                  :base-cost 10 :launch-cost 0 :per-item-cost 40
                  :switch-cost 0 :async-with (:spu :rsx))
            (:spu :memory :local-store :local-capacity 262144 :pass-capable nil
                  :ops (:dispatch :copy :fill)
                  :base-cost 4 :launch-cost 4000 :per-item-cost 3
                  :switch-cost 0 :async-with (:ppu :rsx))
            (:rsx :memory :gddr3 :pass-capable t
                  :ops (:draw :clear :resolve :flip)
                  :base-cost 4 :launch-cost 18000 :per-item-cost 1
                  :switch-cost 10 :async-with (:ppu :spu)))
  :transfers ((:xdr         :local-store :launch 800  :per-kib 12 :domains (:host :copy))
              (:local-store :xdr         :launch 800  :per-kib 12 :domains (:host :copy))
              (:local-store :gddr3       :launch 2000 :per-kib 30 :domains (:copy :vertex))
              (:xdr         :gddr3       :launch 3000 :per-kib 40 :domains (:host :copy)))
  :barriers ((:rt-mfc-sync  :cost 8  :domains (:copy :shader :vertex))
             (:rt-rsx-sync  :cost 16 :domains (:color :depth :texture))
             (:rt-host-sync :cost 20 :domains (:host))
             (:rt-all-sync  :cost 90 :domains (:all))))

;; Declarative specialised accelerator topology (CPU + NPU + userspace Crypto engine)
(define-pass-host :rt-edge
  :architecture :heterogeneous
  :engines ((:cpu    :memory :host :pass-capable nil
                     :ops (:dispatch :copy :fill :tensor :matmul :crypto-aes :crypto-sha)
                     :base-cost 10 :launch-cost 0 :per-item-cost 20
                     :op-item-cost ((:crypto-aes . 12) (:matmul . 30))
                     :switch-cost 0 :async-with (:npu :crypto))
            (:npu    :memory :npu-sram :local-capacity 4194304 :min-bytes 4096 :pass-capable nil
                     :ops (:tensor :matmul)
                     :base-cost 5 :launch-cost 20000 :per-item-cost 1
                     :switch-cost 0 :async-with (:cpu :crypto))
            (:crypto :memory :host :min-bytes 1024 :pass-capable nil
                     :ops (:crypto-aes :crypto-sha)
                     :base-cost 4 :launch-cost 8000 :per-item-cost 1
                     :switch-cost 0 :async-with (:cpu :npu)))
  :transfers ((:host     :npu-sram :launch 2000 :per-kib 10 :domains (:host :copy))
              (:npu-sram :host     :launch 2000 :per-kib 10 :domains (:host :copy)))
  :barriers ((:edge-dma  :cost 10 :domains (:copy :shader))
             (:edge-host :cost 14 :domains (:host))
             (:edge-all  :cost 80 :domains (:all))))

;; An independent loop's domains (as ctil's plancore declares them): one thread, a pool of threads, and a device of
;; many lanes whose item alone costs a lane's whole chain (:item-latency), its memory behind a copy
(define-pass-host :rt-loops
  :architecture :heterogeneous
  :engines ((:one   :memory :host :pass-capable nil :ops (:dispatch)
                    :base-cost 0 :launch-cost 0 :per-item-cost 500)
            (:pool  :memory :host :pass-capable nil :ops (:dispatch)
                    :base-cost 0 :launch-cost 50000 :per-item-cost 90)
            (:lanes :memory :device :pass-capable nil :ops (:dispatch)
                    :base-cost 0 :launch-cost 400000 :per-item-cost 10 :item-latency 600000))
  :transfers ((:host   :device :launch 0 :per-kib 1024 :domains (:host :copy))
              (:device :host   :launch 0 :per-kib 1024 :domains (:host :copy)))
  :barriers ((:loops-sync :cost 0 :domains (:all))))

(define-passplan-rt-table init-rt-rdna :rdna)
(define-passplan-rt-table init-rt-apu  :rdna-apu)
(define-passplan-rt-table init-rt-cell :rt-cell)
(define-passplan-rt-table init-rt-edge :rt-edge)
(define-passplan-rt-table init-rt-loops :rt-loops)

(defconstant +rdna-host+  (passplan-mem-index :rdna :host))
(defconstant +rdna-dev+   (passplan-mem-index :rdna :device))
(defconstant +apu-host+   (passplan-mem-index :rdna-apu :host))
(defconstant +cell-xdr+   (passplan-mem-index :rt-cell :xdr))
(defconstant +cell-gddr+  (passplan-mem-index :rt-cell :gddr3))
(defconstant +edge-host+  (passplan-mem-index :rt-edge :host))
(defconstant +edge-crypto+ (passplan-domain-index :rt-edge :crypto))
(defconstant +edge-npu+    (passplan-domain-index :rt-edge :npu))
(defconstant +op-aes+     (passplan-op-code :rt-edge :crypto-aes))
(defconstant +op-matmul+  (passplan-op-code :rt-edge :matmul))

(defvar *rt-rdna* (make-pp-rt-table))
(defvar *rt-apu*  (make-pp-rt-table))
(defvar *rt-cell* (make-pp-rt-table))
(defvar *rt-edge* (make-pp-rt-table))
(defvar *rt-loops* (make-pp-rt-table))
(defvar *rt-dag*  (make-pp-rt-dag))
(defvar *rt-env*  (make-pp-rt-env))
(defconstant +loops-host+ (passplan-mem-index :rt-loops :host))
(declaim (type pp-rt-table *rt-rdna* *rt-apu* *rt-cell* *rt-edge* *rt-loops*)
         (type pp-rt-dag *rt-dag*) (type pp-rt-env *rt-env*))

(defun loops-env-dom (n)
  "the domain the envelope's segments give count N"
  (declare (type u64 n))
  (let ((d #xFFFFFFFF))
    (declare (type u32 d))
    (dotimes (s (ppe-nseg *rt-env*))
      (when (>= n (aref (ppe-from *rt-env*) s))
        (setq d (aref (ppe-dom *rt-env*) s))))
    d))

(defun show-u32 (label v)
  (declare (type string label) (type u32 v))
  (host-write-string label)
  (host-write-udec v)
  (host-newline))

(define-entry main "main" ()
  (init-rt-rdna *rt-rdna*)
  (init-rt-apu  *rt-apu*)
  (init-rt-cell *rt-cell*)
  (init-rt-edge *rt-edge*)

  ;; 1. Discrete PCIe (:rdna) vs Unified Memory (:rdna-apu)
  ;;    domain 0 = :cpu, domain 1 = :graphics
  (show-u32 "rdna-small-draw: "
            (pp-rt-pick-domain *rt-rdna* +pp-op-draw+ 512 1024 +rdna-host+ +rdna-host+))
  (show-u32 "apu-small-draw: "
            (pp-rt-pick-domain *rt-apu*  +pp-op-draw+ 512 1024 +apu-host+  +apu-host+))
  (show-u32 "rdna-big-draw: "
            (pp-rt-pick-domain *rt-rdna* +pp-op-draw+ 1000000 1048576 +rdna-host+ +rdna-dev+))
  (show-u32 "rdna-small-clear: "
            (pp-rt-pick-domain *rt-rdna* +pp-op-clear+ 1024 4096 #xFFFFFFFF #xFFFFFFFF))
  (show-u32 "rdna-big-clear: "
            (pp-rt-pick-domain *rt-rdna* +pp-op-clear+ 262144 1048576 #xFFFFFFFF #xFFFFFFFF))

  ;; 2. Runtime DAG solver: dead clear DCE + cross-memory min-cut + transfer flags
  (pp-rt-dag-reset *rt-dag*)
  ;; op 0: dead clear on res 1 (overwritten by op 1)
  (pp-rt-dag-add-op *rt-dag* +pp-op-clear+ 262144 1048576 0 1 #xFFFFFFFF #xFFFFFFFF 1 0)
  ;; op 1: live clear on res 1
  (pp-rt-dag-add-op *rt-dag* +pp-op-clear+ 262144 1048576 0 1 #xFFFFFFFF #xFFFFFFFF 1 0)
  ;; op 2: small host fill on res 2 -> :cpu (0)
  (pp-rt-dag-add-op *rt-dag* +pp-op-fill+ 256 4096 0 2 +rdna-host+ #xFFFFFFFF 1 0)
  ;; op 3: heavy draw reading res 2 -> :graphics (1) with xfer-in = 1
  (pp-rt-dag-add-op *rt-dag* +pp-op-draw+ 500000 4096 2 1 #xFFFFFFFF +rdna-dev+ 0 0)
  (let ((cost (pp-rt-solve-dag *rt-dag* *rt-rdna*)))
    (declare (type u64 cost))
    (host-write-string "dag-cost-nonzero: ")
    (host-write-udec (if (> cost 0) 1 0))
    (host-newline)
    (show-u32 "dag-op0-dead: " (aref (ppd-op-dead *rt-dag*) 0))
    (show-u32 "dag-op1-dead: " (aref (ppd-op-dead *rt-dag*) 1))
    (show-u32 "dag-op2-dom: "  (aref (ppd-op-domain *rt-dag*) 2))
    (show-u32 "dag-op3-dom: "  (aref (ppd-op-domain *rt-dag*) 3))
    (show-u32 "dag-op3-xfer: " (aref (ppd-op-xfer-in *rt-dag*) 3)))

  ;; 3. 3-domain asymmetric topology (0=:ppu, 1=:spu 256 KiB cap, 2=:rsx)
  (show-u32 "cell-64k-dispatch: "
            (pp-rt-pick-domain *rt-cell* +pp-op-dispatch+ 20000 65536 +cell-xdr+ +cell-xdr+))
  (show-u32 "cell-512k-dispatch: "
            (pp-rt-pick-domain *rt-cell* +pp-op-dispatch+ 20000 524288 +cell-xdr+ +cell-xdr+))
  (show-u32 "cell-draw: "
            (pp-rt-pick-domain *rt-cell* +pp-op-draw+ 200000 65536 +cell-xdr+ +cell-gddr+))

  ;; 4. Specialised accelerators (0=:cpu, 1=:npu, 2=:crypto) + runtime availability toggle
  (show-u32 "edge-small-aes: "
            (pp-rt-pick-domain *rt-edge* +op-aes+ 256 256 +edge-host+ +edge-host+))
  (show-u32 "edge-large-aes: "
            (pp-rt-pick-domain *rt-edge* +op-aes+ 65536 65536 +edge-host+ +edge-host+))
  (show-u32 "edge-matmul: "
            (pp-rt-pick-domain *rt-edge* +op-matmul+ 16384 65536 +edge-host+ +edge-host+))
  ;; Disable :crypto and :npu at runtime (e.g. device node absent / inaccessible) -> CPU fallback (0)!
  (pp-rt-set-domain-avail *rt-edge* +edge-crypto+ 0)
  (pp-rt-set-domain-avail *rt-edge* +edge-npu+ 0)
  (show-u32 "edge-large-aes-fallback: "
            (pp-rt-pick-domain *rt-edge* +op-aes+ 65536 65536 +edge-host+ +edge-host+))
  (show-u32 "edge-matmul-fallback: "
            (pp-rt-pick-domain *rt-edge* +op-matmul+ 16384 65536 +edge-host+ +edge-host+))

  ;; 5. An independent loop's domains (0 = one thread, 1 = the pool, 2 = the lanes): an item alone on the lanes
  ;;    costs their latency, so ten items stay on one thread; 64 bytes once and 4 each way an item to the lanes'
  ;;    memory; the lower envelope over 1 to 100000 items is one thread, the pool from 122, the lanes from 11598,
  ;;    and every count of it is the domain PP-RT-PICK-ITEMS gives that count
  (init-rt-loops *rt-loops*)
  (show-u32 "loops-10-lat: " (pp-rt-pick-domain *rt-loops* +pp-op-dispatch+ 10 0 +loops-host+ +loops-host+))
  (show-u32 "loops-cost-lanes-10: "
            (pp-rt-items-cost *rt-loops* 2 +pp-op-dispatch+ 10 64 4 4 +loops-host+ +loops-host+))
  (show-u32 "loops-segs: " (pp-rt-envelope *rt-loops* +pp-op-dispatch+ 100000 64 4 4 +loops-host+ +loops-host+
                                           *rt-env*))
  (dotimes (s (ppe-nseg *rt-env*))
    (show-u32 "loops-seg-from: " (aref (ppe-from *rt-env*) s))
    (show-u32 "loops-seg-dom: " (aref (ppe-dom *rt-env*) s)))
  (let ((ok 1))
    (declare (type u32 ok))
    (loop for n from 1 to 15000
          do (unless (= (loops-env-dom n)
                        (pp-rt-pick-items *rt-loops* +pp-op-dispatch+ n 64 4 4 +loops-host+ +loops-host+))
               (setq ok 0)))
    (show-u32 "loops-envelope-is-pick: " ok))
  ;; a count the solve picks within a budget (an :items range): the largest whose least price fits
  (show-u32 "loops-within-60000: "
            (pp-rt-items-within *rt-loops* +pp-op-dispatch+ 1 100000 60000 64 4 4 +loops-host+ +loops-host+))
  (show-u32 "loops-within-100: "
            (pp-rt-items-within *rt-loops* +pp-op-dispatch+ 1 100000 100 64 4 4 +loops-host+ +loops-host+))
  ;; the lanes unavailable: one thread, then the pool
  (pp-rt-set-domain-avail *rt-loops* 2 0)
  (show-u32 "loops-segs-no-lanes: " (pp-rt-envelope *rt-loops* +pp-op-dispatch+ 100000 64 4 4 +loops-host+
                                                    +loops-host+ *rt-env*))

  ;; 6. Declarative runtime scratchpad tiler / DMA chunker + boundary cases (silent on pass)
  (pp-rt-set-domain-tiling *rt-cell* 1 229376 16384 6)
  (when (or (/= (pp-rt-tile-count *rt-cell* 1 65536 1) 1)
            (/= (pp-rt-tile-count *rt-cell* 1 2097152 1) 19)
            (/= (pp-rt-tile-count *rt-cell* 1 2097152 0) 10)
            (/= (pp-rt-tile-count *rt-cell* 1 0 1) 1)
            (/= (pp-rt-dma-chunks *rt-cell* 1 0) 0)
            (/= (pp-rt-dma-chunks *rt-cell* 1 65536) 4)
            (/= (pp-rt-dma-chunks *rt-cell* 1 2097152) 128)
            (/= (pp-rt-worker-count *rt-cell* 1 0 1) 1)
            (/= (pp-rt-worker-count *rt-cell* 1 2097152 1) 6)
            (/= (pp-rt-worker-count *rt-cell* 1 16384 1) 1)
            ;; usable-cap = 0, dma-chunk = 0, out-of-range domain
            (/= (pp-rt-scratch-tiles 2097152 0 1) 1)
            (/= (pp-rt-chunk-count 4096 0) 1)
            (/= (pp-rt-chunk-count 0 0) 0)
            (/= (pp-rt-tile-count *rt-cell* +pp-rt-max-domains+ 2097152 1) 1)
            (/= (pp-rt-dma-chunks *rt-cell* +pp-rt-max-domains+ 2097152) 1)
            (/= (pp-rt-dma-chunks *rt-cell* +pp-rt-max-domains+ 0) 0)
            (/= (pp-rt-worker-count *rt-cell* +pp-rt-max-domains+ 2097152 1) 1)
            ;; u64 near-UINT64_MAX overflow immunity & u32 saturation (never wraps to 0!)
            (/= (pp-rt-chunk-count #xFFFFFFFFFFFFFFFF 16384) #xFFFFFFFF)
            (/= (pp-rt-chunk-count #x100000000 1) #xFFFFFFFF)
            (/= (pp-rt-scratch-tiles #xFFFFFFFFFFFFFFFF 229376 1) #xFFFFFFFF)
            (/= (pp-rt-scratch-tiles #x200000000 4 1) #xFFFFFFFF)
            (/= (pp-rt-worker-count *rt-cell* 1 #xFFFFFFFFFFFFFFFF 1) 6))
    (host-write-string "FAIL: pp-rt-tiler mismatch")
    (host-newline)))
