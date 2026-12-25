;;;; units.lisp - PS1 :STREAM units (PS1-GPU & PS1-SPU) via CORE:CONCPLAN: bit-exact parity across inline, threaded, apart=0, and 1-core modes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Runs the exact same PS1 GPU (DMA2 OT linked list + GP0 MMIO + GPUSTAT + StoreImage + frame hash)
;;;; and SPU (ADPCM voices + reverb + register/DMA sync barriers) workload across:
;;;;   - Mode 0: --deterministic (both units inline)
;;;;   - Mode 1: 4-core host threads (both PS1-GPU and PS1-SPU on OS worker threads in lower_ps1_units)
;;;;   - Mode 2: *PS1-GPU-APART* = 0 (hardware presenter active: PS1-GPU inline, PS1-SPU threaded)
;;;;   - Mode 3: 1-core host (CORE:CONCPLAN keeps both units inline)
;;;; Asserts 100% bit-exact GPU VRAM/GPUSTAT/busy-until/draws/pixels and SPU RAM/voice state across all modes.

(in-package :sys.ps1)

(declaim (type (simple-array u64 (10)) *u-ref* *u-got*))
(defparameter *u-ref* (make-array 10 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *u-got* (make-array 10 :element-type '(unsigned-byte 64) :initial-element 0))

(defun u-fail (code)
  (declare (type u32 code))
  (host-write-string "FAIL ")
  (host-write-udec code)
  (host-newline)
  nil)

(defun u-check (ok code)
  (declare (type u32 code))
  (unless ok (u-fail code))
  nil)

(defun u-hash-spu-ram ()
  "64-bit FNV-1a hash of SPU capture (0..0FFFh) and reverb work (70000h..71FFFh) areas"
  (let ((h #xCBF29CE484222325)
        (ram *spu-ram*))
    (declare (type u64 h))
    (dotimes (i #x1000)
      (setq h (wrap 64 (* (logxor h (aref ram i)) #x100000001B3))))
    (dotimes (i #x2000)
      (setq h (wrap 64 (* (logxor h (aref ram (+ #x70000 i))) #x100000001B3))))
    h))

(defun u-build-ot ()
  "Write a 16-node DMA2 GP0 linked list at RAM 0x10000: draw-area setup, fill, triangles, rects, MoveImage"
  (let ((a #x10000))
    (declare (type u32 a))
    ;; Node 0 (5 words): draw mode, draw area top-left/bottom-right, offset, clear rect 160x120
    (ram-write32 a (logior (ash 5 24) (+ a 24)))
    (ram-write32 (+ a 4)  #xE1000400)            ; GP0(E1h) draw mode
    (ram-write32 (+ a 8)  #xE3000000)            ; GP0(E3h) top-left (0,0)
    (ram-write32 (+ a 12) #xE403BE7F)            ; GP0(E4h) bottom-right (639,239)
    (ram-write32 (+ a 16) #xE5000000)            ; GP0(E5h) offset (0,0)
    (ram-write32 (+ a 20) #xE6000000)            ; GP0(E6h) mask off
    (setq a (+ a 24))
    ;; Node 1 (3 words): FillRect 160x120 with color #x102030
    (ram-write32 a (logior (ash 3 24) (+ a 16)))
    (ram-write32 (+ a 4)  #x02102030)
    (ram-write32 (+ a 8)  #x00000000)
    (ram-write32 (+ a 12) #x007800A0)
    (setq a (+ a 16))
    ;; Nodes 2..13: 12 Gouraud shaded triangles (6 words each)
    (let ((i 0))
      (declare (type u32 i))
      (loop while (< i 12) do
        (let ((next (+ a 28))
              (x0 (+ 4 (* i 6)))
              (y0 (+ 4 (* i 4))))
          (declare (type u32 next x0 y0))
          (ram-write32 a (logior (ash 6 24) next))
          (ram-write32 (+ a 4)  (logior #x30000000 (logand (* (+ i 1) #x132537) #xFFFFFF)))
          (ram-write32 (+ a 8)  (logior x0 (ash y0 16)))
          (ram-write32 (+ a 12) (logand (* (+ i 3) #x214311) #xFFFFFF))
          (ram-write32 (+ a 16) (logior (+ x0 42) (ash (+ y0 6) 16)))
          (ram-write32 (+ a 20) (logand (* (+ i 5) #x093155) #xFFFFFF))
          (ram-write32 (+ a 24) (logior (+ x0 14) (ash (+ y0 38) 16)))
          (setq a next i (+ i 1)))))
    ;; Node 14 (4 words): MoveImage (0,0) -> (160,0) 32x32
    (ram-write32 a (logior (ash 4 24) (+ a 20)))
    (ram-write32 (+ a 4)  #x80000000)
    (ram-write32 (+ a 8)  #x00000000)
    (ram-write32 (+ a 12) #x000000A0)
    (ram-write32 (+ a 16) #x00200020)
    (setq a (+ a 20))
    ;; Node 15 (end marker, 3 words): flat monochrome rect 24x24 at (80,40)
    (ram-write32 a (logior (ash 3 24) #xFFFFFF))
    (ram-write32 (+ a 4)  #x604080C0)
    (ram-write32 (+ a 8)  #x00280050)
    (ram-write32 (+ a 12) #x00180018))
  nil)

(defun u-setup-spu ()
  "Populate SPU RAM with deterministic ADPCM blocks and arm 4 voices + reverb (IRQ9 disabled)"
  (let ((ram *spu-ram*))
    (dotimes (i #x80000) (setf (aref ram i) 0))
    ;; 16-byte ADPCM blocks at 0x1000..0x17FF (looping clean waveforms)
    (dotimes (blk 128)
      (let ((base (+ #x1000 (* blk 16))))
        (declare (type u32 base))
        (setf (aref ram base) (logior (ash (logand blk 3) 4) 2))
        (setf (aref ram (+ base 1)) (if (= blk 127) 3 (if (= blk 0) 4 0)))
        (dotimes (j 14)
          (setf (aref ram (+ base 2 j)) (logand (+ (* blk 17) (* j 29) 5) #xFF))))))
  ;; Enable SPU + reverb + unmute (bit 6 IRQ9 = 0 so PS1-SPU runs asynchronously when threaded)
  (spu-write16 #x180 #x3FFF)                     ; MVOLL
  (spu-write16 #x182 #x3FFF)                     ; MVOLR
  (spu-write16 #x184 #x2000)                     ; EVOLL
  (spu-write16 #x186 #x2000)                     ; EVOLR
  (spu-write16 #x1A2 #xE000)                     ; ESA -> 0x70000
  (spu-write16 #x198 #x000F)                     ; EON voices 0..3
  (spu-write16 #x1AA #xC080)                     ; ATTR: on + unmute + reverb, IRQ9 off
  (dotimes (v 4)
    (let ((b (* v 16)))
      (declare (type u32 b))
      (spu-write16 (+ b 0)  #x3800)              ; VOLL
      (spu-write16 (+ b 2)  #x3400)              ; VOLR
      (spu-write16 (+ b 4)  (+ #x0800 (* v #x200))) ; PITCH
      (spu-write16 (+ b 6)  #x0200)              ; SSA -> 0x1000
      (spu-write16 (+ b 8)  #x00FF)              ; ADSR1
      (spu-write16 (+ b 10) #x5FC0)))            ; ADSR2
  (spu-write16 #x188 #x000F)                     ; KON voices 0..3
  nil)

(defun u-run-workload (out)
  "Run the full GPU + SPU workload and store 10 deterministic checksum/state words into OUT"
  (declare (type (simple-array u64 (10)) out))
  (setq *audio-on* 0)
  (ps1-reset)
  ;; Clear power-on SPU RAM/capture/reverb state not reset by warm SPU-RESET
  (dotimes (i #x80000) (setf (aref *spu-ram* i) 0))
  (setq *spu-capture* 0 *rv-cur* 0 *rv-outl* 0 *rv-outr* 0)
  (let ((draws0 (gpu-draws *gpu*))
        (pixels0 (gpu-pixels *gpu*)))
    (declare (type u64 draws0 pixels0))
    (setq *now* 1000)
    ;; Display enable 320x240 at (0,0)
    (gp1-command #x03000000)
    (gp1-command #x05000000)
    (gp1-command #x08000001)
    ;; Build and kick DMA2 linked-list (GP0)
    (u-build-ot)
    (dma-write #x70 #x00000800)                    ; DPCR: enable CH2 (GPU)
    (setf (aref *dma-madr* 2) #x10000
          (aref *dma-bcr* 2) 0)
    (dma-write #x28 #x01000401)                    ; CH2 CHCR: RAM->GPU, SyncMode 2, start
    ;; Direct MMIO GP0 draw right after DMA2
    (setq *now* (+ *now* 5000))
    (ps1-gp0-write #x60FF8040)
    (ps1-gp0-write #x00100010)
    (ps1-gp0-write #x00100010)
    (gpu-drawing-time)
    ;; Read GPUSTAT (must sync PS1-GPU and observe exact busy-until & status bits)
    (let ((gstat (gpu-stat-read)))
      (declare (type u32 gstat))
      ;; StoreImage readback of 2x1 pixels at (16,16)
      (ps1-gp0-write #xC0000000)
      (ps1-gp0-write #x00100010)
      (ps1-gp0-write #x00010002)
      (let ((rdw (ps1-gpu-read)))
        (declare (type u32 rdw))
        ;; SPU multi-burst synthesis + mid-stream register barrier (5 bursts total -> capture != 0)
        (u-setup-spu)
        (dotimes (burst 3)
          (setq *now* (+ *now* (* 4 spu-cycles spu-batch)))
          (spu-event))
        ;; Mid-stream register mutation (must sync PS1-SPU before writing pitch)
        (spu-write16 4 #x1200)
        (dotimes (burst 2)
          (setq *now* (+ *now* (* 4 spu-cycles spu-batch)))
          (spu-event))
        (let ((envx-sum 0)
              (endx (spu-read16 #x19C)))
          (declare (type u64 envx-sum) (type u32 endx))
          (dotimes (v 4)
            (setq envx-sum (+ envx-sum (spu-read16 (+ (* v 16) #xC)))))
          (units-rest)
          (setf (aref out 0) (ps1-frame-hash)
                (aref out 1) gstat
                (aref out 2) *gpu-busy-until*
                (aref out 3) (- (gpu-draws *gpu*) draws0)
                (aref out 4) (- (gpu-pixels *gpu*) pixels0)
                (aref out 5) rdw
                (aref out 6) (u-hash-spu-ram)
                (aref out 7) envx-sum
                (aref out 8) endx
                (aref out 9) *spu-capture*)))))
  nil)

(defun u-compare (code)
  (declare (type u32 code))
  (dotimes (i 10)
    (unless (= (aref *u-ref* i) (aref *u-got* i))
      (host-write-string "MISMATCH mode=") (host-write-udec code)
      (host-write-string " idx=") (host-write-udec i)
      (host-write-string " ref=") (host-write-hex (aref *u-ref* i) 16)
      (host-write-string " got=") (host-write-hex (aref *u-got* i) 16)
      (host-newline)
      (u-fail (+ code i))))
  nil)

(define-entry main "main" ()
  ;; 1. Verify unit declarations & CORE:CONCPLAN metadata
  (build-case
    (:threads-host
     (u-check (= (sched:os-unit-role 0) +cc-role-compute+) 10)
     (u-check (= (sched:os-unit-role 1) +cc-role-io-wait+) 11)))

  ;; Configure 4-core multi-core table so concplan picks threaded execution even on small CI boxes
  (sched:sched-threads-reset)
  (sched:sched-reset)
  (setf (ccrt-nclusters sched:*sched-conc-table*) 1
        (ccrt-total-cores sched:*sched-conc-table*) 4)
  (sched:sched-conc-set-cluster 0 0 4 4000 15 0)

  ;; 2. Mode 0: --deterministic -> both PS1-GPU and PS1-SPU stay inline
  (sched:sched-conc-set-deterministic 1)
  (sched:sched-host-set 0)
  (setq *ps1-gpu-apart* 1)
  (ps1-units-reset)
  (ps1-units-start)
  (u-check (= *ps1-gpu-thread* 0) 20)
  (u-check (= *ps1-spu-thread* 0) 21)
  (u-run-workload *u-ref*)
  (u-check (> (aref *u-ref* 3) 0) 22)
  (u-check (> (aref *u-ref* 4) 0) 23)
  (u-check (> (aref *u-ref* 9) 0) 24)

  ;; 3. Mode 1: 4-core threaded mode -> real OS worker threads in lower_ps1_units (inline fallback in ctil --eval)
  (sched:sched-conc-set-deterministic 0)
  (sched:sched-host-set 1)
  (setq *ps1-gpu-apart* 1)
  (ps1-units-reset)
  (ps1-units-start)
  (u-run-workload *u-got*)
  (u-compare 100)
  (when (= *ps1-gpu-thread* 1)
    (u-check (> *ps1-gpu-submitted* 0) 32)
    (u-check (= *ps1-gpu-submitted* *ps1-gpu-completed*) 33)
    (u-check (> *ps1-gpu-syncs* 0) 34))
  (when (= *ps1-spu-thread* 1)
    (u-check (> *ps1-spu-submitted* 0) 35)
    (u-check (= *ps1-spu-submitted* *ps1-spu-completed*) 36))

  ;; 4. Mode 2: *PS1-GPU-APART* = 0 (hardware presenter active) -> PS1-GPU inline, PS1-SPU threaded
  (setq *ps1-gpu-apart* 0)
  (ps1-units-reset)
  (ps1-units-start)
  (u-check (= *ps1-gpu-thread* 0) 40)
  (u-run-workload *u-got*)
  (u-compare 200)

  ;; 5. Mode 3: 1-core host -> CORE:CONCPLAN keeps both units inline
  (setq *ps1-gpu-apart* 1)
  (setf (ccrt-nclusters sched:*sched-conc-table*) 1
        (ccrt-total-cores sched:*sched-conc-table*) 1)
  (sched:sched-conc-set-cluster 0 0 1 3200 1 0)
  (ps1-units-reset)
  (ps1-units-start)
  (u-check (= *ps1-gpu-thread* 0) 50)
  (u-check (= *ps1-spu-thread* 0) 51)
  (u-run-workload *u-got*)
  (u-compare 300)

  ;; Cleanly park worker threads before process exit (lower_ps1_units)
  (build-case
    (:threads-host
     (when (or (= (aref sched:*unit-host* 0) 1)
               (= (aref sched:*unit-host* 1) 1))
       (sched:sched-lock-enter sched::+sched-lc-loop+)
       (setq sched:*sched-stop* sched:sched-stop-exit)
       (sched:sched-lock-broadcast)
       (dotimes (u 2)
         (when (= (aref sched:*unit-host* u) 1)
           (loop while (= (aref sched:*unit-parked* u) 0) do
             (sched:sched-lock-wait sched:thread-max 1000 sched::+sched-lc-loop+))))
       (sched:sched-lock-leave))))

  (host-write-string "ps1_units: draws=") (host-write-udec (aref *u-ref* 3))
  (host-write-string " pixels=") (host-write-udec (aref *u-ref* 4))
  (host-write-string " capture=") (host-write-udec (aref *u-ref* 9))
  (host-write-string " PASS")
  (host-newline)
  nil)

(main)
