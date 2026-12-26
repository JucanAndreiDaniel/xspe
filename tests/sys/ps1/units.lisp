;;;; units.lisp - PS1 :STREAM units (PS1-GPU & PS1-SPU) via CORE:CONCPLAN: bit-exact parity across inline, threaded, apart=0, and 1-core modes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Runs the exact same PS1 GPU (DMA2 OT linked list + immediate source RAM clobber, DMA2 block +4/-4
;;;; LoadImage + source clobber, mid-stream GP1 & vblank, GP0 MMIO, GPUSTAT, StoreImage MMIO + DMA2
;;;; GPU->RAM readback) and SPU (idle *audio-on*=1 32-sample check, ADPCM voices + reverb, mid-stream
;;;; register/DMA4 write/DMA4 read/CD-DA barriers, IRQ9 inline fallback, warm reset barrier) workload
;;;; across:
;;;;   - Default: 4-core non-deterministic host with default *PS1-GPU-APART*/*PS1-SPU-APART* (0, 0) -> both units inline, 0 workers spawned (#5288)
;;;;   - Mode 0: --deterministic with both units opted in (both units inline)
;;;;   - Mode 1: 4-core host threads opted in (both PS1-GPU and PS1-SPU on OS worker threads in lower_ps1_units)
;;;;   - Mode 2: *PS1-GPU-APART* = 0, *PS1-SPU-APART* = 1 (PS1-GPU inline, PS1-SPU threaded)
;;;;   - Mode 3: 1-core host with both units opted in (CORE:CONCPLAN keeps both units inline)
;;;; Asserts 100% bit-exact 14-word GPU/SPU/audio/IRQ9 parity across all modes and prints Mode 1/2
;;;; thread flags in the golden line so lower_ps1_units cannot silently fall back to inline execution.

(in-package :sys.ps1)

(declaim (type (simple-array u64 (14)) *u-ref* *u-got*)
         (type u32 *u-cdda-ea*))
(defparameter *u-ref* (make-array 14 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *u-got* (make-array 14 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *u-cdda-ea* 0)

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

(defun u-hash-ram (base words)
  "64-bit FNV-1a hash of WORDS 32-bit words starting at PS1 RAM address BASE"
  (declare (type u32 base words))
  (let ((h #xCBF29CE484222325))
    (declare (type u64 h))
    (dotimes (i words)
      (setq h (wrap 64 (* (logxor h (ram-read32 (logand (+ base (ash i 2)) #x1FFFFC))) #x100000001B3))))
    h))

(defun u-clobber-ram (base words)
  "Overwrite WORDS 32-bit words at BASE with 0xDEADBEEF to prove DMA2 copied values before returning"
  (declare (type u32 base words))
  (dotimes (i words)
    (ram-write32 (logand (+ base (ash i 2)) #x1FFFFC) #xDEADBEEF))
  nil)

(defun u-build-ot ()
  "Write a 16-node DMA2 GP0 linked list at RAM 0x10000: draw-area setup, fill, triangles, rects, MoveImage"
  (let ((a #x10000))
    (declare (type u32 a))
    ;; Node 0 (5 words): draw mode, draw area top-left/bottom-right, offset, mask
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
  ;; Enable SPU + reverb + unmute + CD audio (bit 0) with IRQ9 off (bit 6 = 0)
  (spu-write16 #x180 #x3FFF)                     ; MVOLL
  (spu-write16 #x182 #x3FFF)                     ; MVOLR
  (spu-write16 #x184 #x2000)                     ; EVOLL
  (spu-write16 #x186 #x2000)                     ; EVOLR
  (spu-write16 #x1B0 #x3000)                     ; AVOLL (CD audio L)
  (spu-write16 #x1B2 #x3000)                     ; AVOLR (CD audio R)
  (spu-write16 #x1A2 #xE000)                     ; ESA -> 0x70000
  (spu-write16 #x198 #x000F)                     ; EON voices 0..3
  (spu-write16 #x1AA #xC081)                     ; ATTR: on + unmute + reverb + CD enable, IRQ9 off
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

(defun u-setup-aout ()
  "Configure host-portable *audio-on*=1 counting mode (counts every emitted frame without host audio I/O)"
  (setq *audio-on* 1
        *spu-out* 0
        lib::*aout-state* 1
        lib::*aout-frames* 4096
        lib::*aout-period* 4096
        lib::*aout-rate* 44100
        lib::*aout-interp* 0
        lib::*aout-format* 0
        lib::*aout-width* 2
        lib::*aout-chans* 2
        lib::*aout-at* 0
        lib::*aout-fill* 0
        lib::*aout-skip* 65536
        lib::*aout-committed* 0
        lib::*aout-played* 0
        lib::*aout-dropped* 0)
  nil)

(defun u-run-workload (out)
  "Run the full GPU + SPU + audio + IRQ9 + barrier workload and store 14 deterministic words into OUT"
  (declare (type (simple-array u64 (14)) out))
  (u-setup-aout)
  (ps1-reset)
  ;; Clear power-on SPU RAM/capture/reverb state not reset by warm SPU-RESET
  (dotimes (i #x80000) (setf (aref *spu-ram* i) 0))
  (setq *spu-capture* 0 *rv-cur* 0 *rv-outl* 0 *rv-outr* 0)
  ;; 1. First idle SPU event with *audio-on*=1 & *spu-out*=0 -> must emit exactly 32 frames (not 33)
  (setq *now* (+ *spu-next* 10))
  (spu-event)
  (ps1-spu-sync)
  (let ((idle-audio lib::*aout-dropped*)
        (draws0 (gpu-draws *gpu*))
        (pixels0 (gpu-pixels *gpu*)))
    (declare (type u64 idle-audio draws0 pixels0))
    (setq *now* 1000)
    ;; Display enable 320x240 at (0,0)
    (gp1-command #x03000000)
    (gp1-command #x05000000)
    (gp1-command #x08000001)
    ;; 2. DMA2 OT linked-list + IMMEDIATE source RAM clobber before any sync (proves value-copy ring)
    (u-build-ot)
    (dma-write #x70 #x00080800)                  ; DPCR: enable CH2 (GPU) + CH4 (SPU)
    (setf (aref *dma-madr* 2) #x10000
          (aref *dma-bcr* 2) 0)
    (dma-write #x28 #x01000401)                  ; CH2 CHCR: RAM->GPU, SyncMode 2 (OT), start
    (u-clobber-ram #x10000 128)
    ;; 3. DMA2 block mode (+4 step) LoadImage to (32, 32) 4x2 + IMMEDIATE source RAM clobber
    (ps1-gp0-write #xA0000000)
    (ps1-gp0-write #x00200020)
    (ps1-gp0-write #x00020004)
    (dotimes (i 4) (ram-write32 (+ #x12000 (* i 4)) (+ #x11223344 (* i #x01020304))))
    (setf (aref *dma-madr* 2) #x12000
          (aref *dma-bcr* 2) #x00010004)         ; 1 block x 4 words
    (dma-write #x28 #x01000201)                  ; CH2 CHCR: RAM->GPU, SyncMode 1, +4, start
    (u-clobber-ram #x12000 4)
    ;; 4. DMA2 block mode (-4 step) LoadImage to (40, 32) 4x2 + IMMEDIATE source RAM clobber
    (ps1-gp0-write #xA0000000)
    (ps1-gp0-write #x00200028)
    (ps1-gp0-write #x00020004)
    (dotimes (i 4) (ram-write32 (+ #x12100 (* i 4)) (+ #x55667788 (* i #x04030201))))
    (setf (aref *dma-madr* 2) #x1210C
          (aref *dma-bcr* 2) #x00010004)         ; 1 block x 4 words backwards from 0x1210C
    (dma-write #x28 #x01000203)                  ; CH2 CHCR: RAM->GPU, SyncMode 1, -4 (bit 1), start
    (u-clobber-ram #x12100 4)
    ;; 5. Direct MMIO GP0 draw + mid-stream GP1 command + mid-stream vblank while GP0 is queued
    (setq *now* (+ *now* 5000))
    (ps1-gp0-write #x60FF8040)
    (ps1-gp0-write #x00100010)
    (ps1-gp0-write #x00100010)
    (gp1-command #x05000000)                     ; mid-stream GP1 barrier
    (ps1-gp0-write #x6040FF80)
    (ps1-gp0-write #x00140014)
    (ps1-gp0-write #x00080008)
    (ps1-vblank)                                 ; mid-stream vblank barrier
    (gpu-drawing-time)
    ;; 6. GPUSTAT barrier + MMIO StoreImage readback + DMA2 GPU->RAM readback (dma-run-to-ram ch 2)
    (let ((gstat (gpu-stat-read)))
      (declare (type u32 gstat))
      (ps1-gp0-write #xC0000000)
      (ps1-gp0-write #x00100010)
      (ps1-gp0-write #x00010002)
      (let ((rdw (ps1-gpu-read)))
        (declare (type u32 rdw))
        ;; DMA2 GPU->RAM readback of the LoadImage area (32, 32) 4x2 into RAM 0x18000
        (ps1-gp0-write #xC0000000)
        (ps1-gp0-write #x00200020)
        (ps1-gp0-write #x00020004)
        (setf (aref *dma-madr* 2) #x18000
              (aref *dma-bcr* 2) #x00010004)
        (dma-write #x28 #x01000200)              ; CH2 CHCR: GPU->RAM (bit 0 = 0), SyncMode 1, start
        (let ((gpu-rd-hash (logxor (wrap 64 rdw) (u-hash-ram #x18000 4))))
          (declare (type u64 gpu-rd-hash))
          ;; 7. Active SPU synthesis + mid-stream register, DMA4 write, DMA4 read, and CD-DA barriers
          (u-setup-spu)
          (setq *spu-next* (+ *now* (* spu-cycles spu-batch)))
          (dotimes (burst 2)
            (setq *now* (+ *now* (* 4 spu-cycles spu-batch)))
            (spu-event))
          ;; Mid-stream DMA4 RAM->SPU write to SPU RAM 0x4000
          (dotimes (i 16) (ram-write32 (+ #x14000 (* i 4)) (+ #xA0B0C0D0 (* i #x01010101))))
          (spu-write16 #x1A6 #x0800)             ; TSA -> 0x4000
          (spu-write16 #x1AA #xC0A1)             ; ATTR: DMA write mode (bits 5:4 = 2)
          (setf (aref *dma-madr* 4) #x14000
                (aref *dma-bcr* 4) #x00010010)
          (dma-write #x48 #x01000201)            ; CH4: RAM->SPU
          ;; Mid-stream CD-DA sector injection + SPU register mutation
          (cdda-sector *u-cdda-ea*)
          (spu-write16 4 #x1200)                 ; voice 0 pitch change
          (dotimes (burst 2)
            (setq *now* (+ *now* (* 4 spu-cycles spu-batch)))
            (spu-event))
          ;; Mid-stream DMA4 SPU->RAM readback from SPU RAM 0x4000 + capture area 0x0000
          (spu-write16 #x1A6 #x0000)             ; TSA -> 0x0000 (capture RAM written by SPU worker!)
          (spu-write16 #x1AA #xC0B1)             ; ATTR: DMA read mode (bits 5:4 = 3)
          (setf (aref *dma-madr* 4) #x15000
                (aref *dma-bcr* 4) #x00010010)
          (dma-write #x48 #x01000200)            ; CH4: SPU->RAM
          (let ((dma4-rd-hash (u-hash-ram #x15000 16)))
            (declare (type u64 dma4-rd-hash))
            ;; 8. SPU IRQ9 inline fallback: arm IRQ9 at 0x1020 while voice 0 fetches blocks across it
            (spu-write16 #x1A4 (ash #x1020 -3))  ; IRQA = 0x1020
            (spu-write16 #x1AA #xC0C1)           ; ATTR: bit 6 = IRQ9 enable, transfer=0
            (spu-write16 6 #x0200)               ; voice 0 SSA -> 0x1000
            (spu-write16 4 #x2000)               ; fast pitch so block 0x1020 is crossed in 1 burst
            (spu-write16 #x188 #x0001)           ; KON voice 0
            (setq *now* (+ *now* (* 4 spu-cycles spu-batch)))
            (spu-event)
            (let ((irq9-state (logior (wrap 64 *spu-stat-irq*)
                                      (ash (wrap 64 (bit-at *i-stat* +irq-spu+)) 8)))
                  (envx-sum 0)
                  (endx (spu-read16 #x19C)))
              (declare (type u64 irq9-state envx-sum) (type u32 endx))
              (dotimes (v 4)
                (setq envx-sum (+ envx-sum (spu-read16 (+ (* v 16) #xC)))))
              (units-rest)
              (setf (aref out 0) (ps1-frame-hash)
                    (aref out 1) gstat
                    (aref out 2) *gpu-busy-until*
                    (aref out 3) (- (gpu-draws *gpu*) draws0)
                    (aref out 4) (- (gpu-pixels *gpu*) pixels0)
                    (aref out 5) gpu-rd-hash
                    (aref out 6) (u-hash-spu-ram)
                    (aref out 7) envx-sum
                    (aref out 8) endx
                    (aref out 9) *spu-capture*
                    (aref out 10) idle-audio
                    (aref out 11) lib::*aout-dropped*
                    (aref out 12) irq9-state
                    (aref out 13) dma4-rd-hash))))))
    ;; 9. Mid-stream warm ps1-reset barrier while both units have queued work
    (ps1-gp0-write #x60FFFFFF)
    (ps1-gp0-write #x00000000)
    (ps1-gp0-write #x00100010)
    (spu-write16 #x1AA #xC081)                   ; IRQ9 off -> async SPU push
    (setq *now* (+ *now* (* 2 spu-cycles spu-batch)))
    (spu-event)
    (ps1-reset))
  nil)

(defun u-compare (code)
  (declare (type u32 code))
  (dotimes (i 14)
    (unless (= (aref *u-ref* i) (aref *u-got* i))
      (host-write-string "MISMATCH mode=") (host-write-udec code)
      (host-write-string " idx=") (host-write-udec i)
      (host-write-string " ref=") (host-write-hex (aref *u-ref* i) 16)
      (host-write-string " got=") (host-write-hex (aref *u-got* i) 16)
      (host-newline)
      (u-fail (+ code i))))
  nil)

(define-entry main "main" ()
  ;; Allocate and fill a deterministic 2352-byte CD-DA sector once on the main thread
  (setq *u-cdda-ea* (stage-alloc 2352))
  (dotimes (i 588)
    (let ((s (logand (+ (* i 37) 123) #x3FFF)))
      (declare (type u32 s))
      (mem-write 16 (+ *u-cdda-ea* (* i 4)) s :le)
      (mem-write 16 (+ *u-cdda-ea* (* i 4) 2) (logxor s #x1555) :le)))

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

  (let ((m1-gpu 0) (m1-spu 0) (m2-gpu 0) (m2-spu 0))
    (declare (type u8 m1-gpu m1-spu m2-gpu m2-spu))

    ;; 1b. Default configuration on a 4-core non-deterministic host: both units stay inline (0 worker threads; #5288)
    (u-check (= *ps1-gpu-apart* 0) 12)
    (u-check (= *ps1-spu-apart* 0) 13)
    (sched:sched-conc-set-deterministic 0)
    (sched:sched-host-set 1)
    (ps1-units-reset)
    (ps1-units-start)
    (u-check (= *ps1-gpu-thread* 0) 14)
    (u-check (= *ps1-spu-thread* 0) 15)
    (build-case
      (:threads-host
       (u-check (= (aref sched:*unit-host* 0) 0) 16)
       (u-check (= (aref sched:*unit-host* 1) 0) 17)))
    (u-run-workload *u-ref*)

    ;; 2. Mode 0: --deterministic with both units opted in -> both PS1-GPU and PS1-SPU stay inline
    (sched:sched-conc-set-deterministic 1)
    (sched:sched-host-set 0)
    (setq *ps1-gpu-apart* 1 *ps1-spu-apart* 1)
    (ps1-units-reset)
    (ps1-units-start)
    (u-check (= *ps1-gpu-thread* 0) 20)
    (u-check (= *ps1-spu-thread* 0) 21)
    (u-run-workload *u-got*)
    (u-compare 60)
    (u-check (> (aref *u-ref* 3) 0) 22)
    (u-check (> (aref *u-ref* 4) 0) 23)
    (u-check (> (aref *u-ref* 9) 0) 24)
    (u-check (= (aref *u-ref* 10) 32) 25)        ; first idle spu-event must emit exactly 32 frames
    (u-check (> (aref *u-ref* 11) 32) 26)
    (u-check (= (aref *u-ref* 12) #x101) 27)     ; IRQ9 must fire (*spu-stat-irq*=1 & *i-stat* bit 9=1)

    ;; 3. Mode 1: 4-core threaded opt-in -> real OS worker threads in lower_ps1_units
    (sched:sched-conc-set-deterministic 0)
    (sched:sched-host-set 1)
    (setq *ps1-gpu-apart* 1 *ps1-spu-apart* 1)
    (ps1-units-reset)
    (ps1-units-start)
    (setq m1-gpu *ps1-gpu-thread* m1-spu *ps1-spu-thread*)
    (u-run-workload *u-got*)
    (u-compare 100)
    (when (= *ps1-gpu-thread* 1)
      (u-check (> *ps1-gpu-submitted* 0) 32)
      (u-check (= *ps1-gpu-submitted* *ps1-gpu-completed*) 33)
      (u-check (> *ps1-gpu-syncs* 0) 34))
    (when (= *ps1-spu-thread* 1)
      (u-check (> *ps1-spu-submitted* 0) 35)
      (u-check (= *ps1-spu-submitted* *ps1-spu-completed*) 36)
      (u-check (> *ps1-spu-syncs* 0) 37))

    ;; 4. Mode 2: *PS1-GPU-APART* = 0, *PS1-SPU-APART* = 1 -> PS1-GPU inline, PS1-SPU threaded
    (setq *ps1-gpu-apart* 0 *ps1-spu-apart* 1)
    (ps1-units-reset)
    (ps1-units-start)
    (setq m2-gpu *ps1-gpu-thread* m2-spu *ps1-spu-thread*)
    (u-check (= *ps1-gpu-thread* 0) 40)
    (u-run-workload *u-got*)
    (u-compare 200)
    (when (= *ps1-spu-thread* 1)
      (u-check (> *ps1-spu-submitted* 0) 42)
      (u-check (= *ps1-spu-submitted* *ps1-spu-completed*) 43)
      (u-check (> *ps1-spu-syncs* 0) 44))

    ;; 5. Mode 3: 1-core host -> CORE:CONCPLAN keeps both units inline
    (setq *ps1-gpu-apart* 1 *ps1-spu-apart* 1)
    (setf (ccrt-nclusters sched:*sched-conc-table*) 1
          (ccrt-total-cores sched:*sched-conc-table*) 1)
    (sched:sched-conc-set-cluster 0 0 1 3200 1 0)
    (ps1-units-reset)
    (ps1-units-start)
    (u-check (= *ps1-gpu-thread* 0) 50)
    (u-check (= *ps1-spu-thread* 0) 51)
    (u-run-workload *u-got*)
    (u-compare 300)

    ;; Restore defaults before returning so ctil --emit snapshots the default inline state (0, 0)
    (setq *ps1-gpu-apart* 0 *ps1-spu-apart* 0)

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

    (host-write-string "ps1_units: m1=") (host-write-udec m1-gpu)
    (host-write-string ",") (host-write-udec m1-spu)
    (host-write-string " m2=") (host-write-udec m2-gpu)
    (host-write-string ",") (host-write-udec m2-spu)
    (host-write-string " draws=") (host-write-udec (aref *u-ref* 3))
    (host-write-string " pixels=") (host-write-udec (aref *u-ref* 4))
    (host-write-string " capture=") (host-write-udec (aref *u-ref* 9))
    (host-write-string " audio=") (host-write-udec (aref *u-ref* 11))
    (host-write-string " PASS")
    (host-newline))
  nil)

(main)
