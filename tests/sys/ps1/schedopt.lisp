;;;; schedopt.lisp - lazy video beam sync, hblank timer 1 scheduling, SPU idle/silent batching, 15-bit RGB555 conversion.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ps1)

(defun advance (cycles)
  (declare (type u64 cycles))
  (setq *now* (+ *now* cycles))
  (run-events))

(defun schedopt-main ()
  (let ((fails 0))
    (declare (type u32 fails))
    (flet ((check (label ok)
             (unless ok
               (setq fails (+ fails 1))
               (format t "FAIL: ~A~%" label))))
      ;; 1. Lazy ev-video fires once per frame (at line 240), not 526 times/frame
      (ps1-reset)
      (let ((first-due (aref *ev-at* ev-video))
            (expected (gclk-cycle (* 240 3413))))
        (check "initial ev-video scheduled at line 240" (= first-due expected)))

      ;; 2. GPUSTAT bit 31 (odd-line) and bit 13 (field) stay exact across scanlines & frame wrap
      (let ((gs-odd (lambda () (bit-at (mips-bus-read32 #x1F801814) 31)))
            (gs-fld (lambda () (bit-at (mips-bus-read32 #x1F801814) 13))))
        (check "line 0 odd=0 field=0" (and (= (funcall gs-odd) 0) (= (funcall gs-fld) 0)))
        (advance (gclk-cycle 3413))
        (check "line 1 odd=1 field=0" (and (= (funcall gs-odd) 1) (= (funcall gs-fld) 0) (= *line* 1)))
        (advance (- (gclk-cycle (* 2 3413)) *now*))
        (check "line 2 odd=0 field=0" (and (= (funcall gs-odd) 0) (= *line* 2)))
        (advance (- (gclk-cycle (* 239 3413)) *now*))
        (check "line 239 odd=1" (and (= (funcall gs-odd) 1) (= *line* 239)))
        (advance (- (gclk-cycle (* 240 3413)) *now*))
        (check "line 240 vblank odd=0 vblanks=1" (and (= (funcall gs-odd) 0) (= *line* 240) (= *vblanks* 1)))
        (advance (- (gclk-cycle (* 263 3413)) *now*))
        (check "frame 2 line 0 odd=0 field=1" (and (= (funcall gs-odd) 0) (= (funcall gs-fld) 1) (= *line* 0))))

      ;; 3. Switching Timer 1 from sysclk to hblank mid-frame does not leak elapsed hblanks
      (ps1-reset)
      (advance (gclk-cycle (* 40 3413)))
      (mips-bus-write32 #x1F801114 #x100)       ; hblank clock, no IRQ
      (check "timer 1 count=0 right after mid-frame switch" (= (mips-bus-read32 #x1F801110) 0))
      (advance (- (gclk-cycle (* 50 3413)) *now*))
      (check "timer 1 count=10 after 10 lines" (= (mips-bus-read32 #x1F801110) 10))

      ;; 4. Timer 1 hblank target IRQ fires on the exact target hblank cycle
      (ps1-reset)
      (mips-bus-write32 #x1F801118 25)          ; target = 25
      (mips-bus-write32 #x1F801114 #x118)       ; hblank clock, ZRET, IRQ on target
      (let ((want-g (+ (* 24 3413) 2560)))      ; 25th hblank starts on line 24
        (check "ev-video pulled to timer 1 target hblank" (= (aref *ev-at* ev-video) (gclk-cycle want-g)))
        (advance (- (gclk-cycle want-g) 1))
        (check "timer 1 IRQ not early" (= (bit-at *i-stat* +irq-timer1+) 0))
        (advance 1)
        (check "timer 1 IRQ fires on exact cycle" (= (bit-at *i-stat* +irq-timer1+) 1)))

      ;; 5. GP1(08h) PAL -> NTSC switch past line 263 wraps cleanly without underflow
      (ps1-reset)
      (mips-bus-write32 #x1F801814 #x08000008)  ; PAL (314 lines)
      (advance (gclk-cycle (* 280 3406)))
      (video-sync)
      (check "PAL reached line 280" (= *line* 280))
      (mips-bus-write32 #x1F801814 #x08000000)  ; switch back to NTSC (263 lines)
      (advance 4000)
      (video-sync)
      (check "PAL->NTSC past 263 wraps cleanly" (< *line* 263))

      ;; 6. SPU 256-sample scheduling when IRQ9 off, pulled to 32 samples when IRQ9 armed, and silent-voice IRQ9
      (ps1-reset)
      (check "SPU scheduled 256 samples ahead at reset" (= (aref *ev-at* ev-spu) (* 768 256)))
      ;; write a looping block at 1000h and 1010h, set IRQA to 1010h, key on voice 0 with env=0 (released/silent)
      (bus-write16 #x1F801DAC 4)
      (bus-write16 #x1F801DAA #xC000)
      (bus-write16 #x1F801DA6 #x200)
      (dotimes (k 16) (bus-write16 #x1F801DA8 0))
      (bus-write16 #x1F801C06 #x200)            ; SSA = 1000h
      (bus-write16 #x1F801C04 #x1000)           ; pitch = 1000h (1 block = 28 samples)
      (bus-write16 #x1F801C0C 0)                ; ENVX = 0
      (bus-write16 #x1F801DA4 #x202)            ; IRQA = 1010h
      (bus-write16 #x1F801DAA #xC040)           ; enable IRQ9
      (check "SPU pulled to 32-sample cadence when IRQ9 armed" (= (aref *ev-at* ev-spu) *spu-next*))
      (setf (aref (spuv-addr *spu-voices*) 0) #x1000
            (aref (spuv-phase *spu-voices*) 0) 0
            (aref (spuv-env *spu-voices*) 0) 0
            (aref (spuv-counter *spu-voices*) 0) 0)
      (advance (* 768 32))
      (check "silent voice block fetch triggers IRQ9 at 1010h"
             (and (= (bit-at *i-stat* +irq-spu+) 1) (= *spu-stat-irq* 1)))

      ;; 7. Direct 15-bit RGB555 -> #xFFBBGGRR matches vram-rgb + bswap 32 exhaustively for all 65,536 values
      (let ((mismatch 0))
        (declare (type u32 mismatch))
        (dotimes (h 65536)
          (let ((ref (bswap 32 (logior (ash (vram-rgb h) 8) #xFF)))
                (fast (logior #xFF000000
                              (ash (logand h #x001F) 3)
                              (ash (logand h #x03E0) 6)
                              (ash (logand h #x7C00) 9))))
            (declare (type u32 ref fast))
            (unless (= ref fast) (setq mismatch (+ mismatch 1)))))
        (check "exhaustive 65536-value RGB555->ABGR parity" (= mismatch 0))))
    (format t "ps1_schedopt: ~D failures~%" fails)))

(schedopt-main)
