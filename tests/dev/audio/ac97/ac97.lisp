;;;; ac97.lisp - tests of ICH AC'97 LVI resume after halt and CAS semaphore clearing on NAM access.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.audio.ac97)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun wr16 (pa v)
  (dev-dma-write8 pa (logand v #xFF))
  (dev-dma-write8 (+ pa 1) (logand (ash v -8) #xFF)))

(defun run-ac97-tests ()
  (host-wmem-reserve 36)
  (let ((a (make-ac97)))
    (ac97-reset a)
    ;; ---- 1. CAS semaphore acquires on read (0 -> 1) and clears on NAM codec access ----
    (check "CAS first read returns 0 (acquired)" (ac97-nabm-read-part a #x34 1) 0)
    (check "CAS second read before NAM access returns 1 (busy)" (ac97-nabm-read-part a #x34 1) 1)
    ;; Unmute Master Volume (02h = 0) and PCM Out Volume (18h = #x0808 -> 0 dB) via NAM
    (ac97-nam-write a #x02 #x0000 #xFFFF)
    (check "CAS clears to 0 after NAM write" (ac97-nabm-read-part a #x34 1) 0)
    (check "CAS busy again after re-acquire" (ac97-nabm-read-part a #x34 1) 1)
    (ac97-nam-read a #x02)
    (check "CAS clears to 0 after NAM read" (ac97-nabm-read-part a #x34 1) 0)
    (ac97-nam-write a #x18 #x0808 #xFFFF)

    ;; ---- 2. New LVI after halt at CELV advances to next buffer (does not replay last one) ----
    ;; PCM Out channel (NABM base 0x10): BDL at 0x1000
    ;;   Entry 0: buf at 0x2000 (2 frames = 4 samples: L=1000, R=1001)
    ;;   Entry 1: buf at 0x2100 (2 frames = 4 samples: L=2000, R=2001)
    (dev-dma-write32 #x1000 #x2000) (dev-dma-write32 #x1004 4)
    (dev-dma-write32 #x1008 #x2100) (dev-dma-write32 #x100C 4)
    (wr16 #x2000 1000) (wr16 #x2002 1001) (wr16 #x2004 1000) (wr16 #x2006 1001)
    (wr16 #x2100 2000) (wr16 #x2102 2001) (wr16 #x2104 2000) (wr16 #x2106 2001)
    (ac97-nabm-write a #x10 #x1000 #xFFFFFFFF) ; PO BDBAR
    (ac97-nabm-write-part a #x15 1 0)          ; PO LVI = 0
    (ac97-nabm-write-part a #x1B 1 #x01)       ; PO CR = RPBM
    (ac97-step a 2)
    ;; After 2 frames of buffer 0: CIV=0, DCH=1, CELV=1, last-l=999 (Q15 0 dB of 1000)
    (check "buffer 0 played and halted at CIV=0 with DCH|CELV"
           (list (ac97-nabm-read-part a #x14 1)
                 (logand (ac97-nabm-read-part a #x16 2) #x0003)
                 (ac97-last-l a) (ac97-frames-played a))
           '(0 3 999 2))
    ;; Now write LVI = 1 -> MUST advance CIV to 1 and play buffer 1 (1999), NOT replay buffer 0 (999)!
    (ac97-nabm-write-part a #x15 1 1)
    (check "writing LVI=1 after halt advances CIV to 1 and clears DCH|CELV"
           (list (ac97-nabm-read-part a #x14 1)
                 (logand (ac97-nabm-read-part a #x16 2) #x0003))
           '(1 0))
    (ac97-step a 2)
    (check "step after LVI=1 plays buffer 1 (L=1999, R=2000), never replays buffer 0"
           (list (ac97-last-l a) (ac97-last-r a) (ac97-frames-played a))
           '(1999 2000 4))))

(run-ac97-tests)
