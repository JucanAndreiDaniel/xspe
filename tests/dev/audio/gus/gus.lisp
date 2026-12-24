;;;; gus.lisp - tests of the Gravis UltraSound (src/dev/audio/gus): DRAM, DMA, a voice to its end, IRQs, timers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The card at 240h, IRQ 11, DMA 1, programmed by its ports as the
;;;; UltraSound Lowlevel ToolKit does ([GUS-SDK]), on a clock of 1 MHz the
;;;; test moves; the output's frames are the voices' own (44100 Hz at 14).

(in-package :dev.audio.gus)

(declaim (type gus *g*) (type isadma *dma*) (type u32 *fails*) (type u64 *now*))
(defparameter *g* (make-gus))
(defparameter *dma* (make-isadma))
(defparameter *fails* 0)
(defparameter *now* 0)

(defun chk (what got want)
  (declare (type u64 got want))
  (host-write-string (if (= got want) "ok " "FAIL ")) (host-write-string what) (host-write-string ": ")
  (host-write-hex got 8)
  (unless (= got want)
    (host-write-string " want ") (host-write-hex want 8)
    (setq *fails* (+ *fails* 1)))
  (host-newline))

(defun at (us) (declare (type u64 us)) (setq *now* (+ *now* us)) (gus-catch-up *g* *now*))
(defun rd (port) (declare (type u32 port)) (gus-read *g* *dma* port *now*))
(defun wr (port v) (declare (type u32 port v)) (gus-write *g* *dma* port v *now*))
(defun reg8 (r v) (declare (type u32 r v)) (wr #x343 r) (wr #x345 v))
(defun reg16 (r v) (declare (type u32 r v)) (wr #x343 r) (wr #x344 (logand v #xFF)) (wr #x345 (ash v -8)))
(defun rreg8 (r) (declare (type u32 r)) (wr #x343 r) (rd #x345))
(defun rreg16 (r) (declare (type u32 r)) (wr #x343 r) (logior (rd #x344) (ash (rd #x345) 8)))
(defun poke (a v) (declare (type u32 a v)) (reg16 #x43 (logand a #xFFFF)) (reg8 #x44 (ash a -16)) (wr #x347 v))
(defun peek (a) (declare (type u32 a)) (reg16 #x43 (logand a #xFFFF)) (reg8 #x44 (ash a -16)) (rd #x347))

(defun addr-hi (a) (declare (type u32 a)) (logand (ash a -7) #x1FFF))
(defun addr-lo (a) (declare (type u32 a)) (ash (logand a #x7F) 9))

(defun main ()
  (gus-reset *g* 1000000 44100 0 #x100000)
  (setf (isa-card-present (gus-card *g*)) 1 (isa-card-iobase (gus-card *g*)) #x240 (isa-card-irq (gus-card *g*)) 11
        (isa-card-dma (gus-card *g*)) 1)
  (isadma-reset *dma*)
  (isadma-port-write *dma* #xD4 0)                      ; the cascade unmasked, as the BIOS leaves it
  ;; the reset, then running with the DAC and IRQs
  (reg8 #x4C 0) (at 100) (reg8 #x4C 7)
  (chk "4Ch: running" (rreg8 #x4C) 7)
  ;; DRAM by poke and peek: the ToolKit's size probe writes a byte in each 256 KiB bank
  (poke 0 #xAA) (poke #x40000 #x55) (poke #xC0000 #x5A)
  (chk "peek 0" (peek 0) #xAA)
  (chk "peek 40000h" (peek #x40000) #x55)
  (chk "peek C0000h" (peek #xC0000) #x5A)
  ;; DMA into DRAM: 256 bytes on channel 1 from 20000h, the sign bit flipped (41h bit 7), its IRQ
  (dotimes (k 256) (dev-dma-write8 (+ #x20000 k) k))
  (isadma-port-write *dma* #x0A 5) (isadma-port-write *dma* #x0C 0) (isadma-port-write *dma* #x0B #x49)
  (isadma-port-write *dma* 2 0) (isadma-port-write *dma* 2 0) (isadma-port-write *dma* 3 255) (isadma-port-write *dma* 3 0)
  (isadma-port-write *dma* #x83 2) (isadma-port-write *dma* #x0A 1)
  (reg16 #x42 (ash #x1000 -4))
  (reg8 #x41 #xA1)
  (chk "DMA: the byte at 1000h, its sign flipped" (peek #x1000) #x80)
  (chk "DMA: the byte at 10FFh" (peek #x10FF) #x7F)
  (chk "DMA: 2x6h's terminal count" (logand (rd #x246) #x80) #x80)
  (chk "DMA: the IRQ line" (gus-line *g*) 1)
  (chk "41h: the IRQ pending (bit 6)" (logand (rreg8 #x41) #x40) #x40)
  (chk "41h's read cleared it" (gus-line *g*) 0)
  ;; voice 3: 8-bit, 1000h-1100h, step 1.0 (01h = 400h), full volume, at its end its IRQ, no loop
  (reg8 #x0E (- 14 1))
  (chk "0Eh: 14 voices" (rreg8 #x8E) (logior #xC0 13))
  (wr #x342 3)
  (reg16 2 (addr-hi #x1000)) (reg16 3 (addr-lo #x1000))
  (reg16 4 (addr-hi #x1100)) (reg16 5 (addr-lo #x1100))
  (reg16 10 (addr-hi #x1000)) (reg16 11 (addr-lo #x1000))
  (reg16 1 #x400) (reg16 9 #xFFF0) (reg8 12 7)
  (reg8 13 3)
  (reg8 0 #x20)
  (at 1000)                                           ; from 100 us: frames 5-48, 44 at 44100 Hz
  (chk "the position after 44 frames (0Ah)" (rreg16 #x8A) (addr-hi (+ #x1000 44)))
  (chk "the position after 44 frames (0Bh)" (rreg16 #x8B) (addr-lo (+ #x1000 44)))
  (chk "the voice's last sample: byte 43 (2Bh, its sign flipped: ABh) as s16" (logand (aref (aud-wt-last (gus-wt *g*)) 3) #xFFFF) #xAB00)
  (chk "no IRQ yet" (gus-line *g*) 0)
  (at 5000)                                           ; past 256 frames
  (chk "the wave IRQ at the end" (logand (rd #x246) #x20) #x20)
  (chk "the voice stopped (80h bit 0) with its IRQ (bit 7)" (logand (rreg8 #x80) #x81) #x81)
  (chk "8Fh: voice 3's wave" (rreg8 #x8F) #x63)
  (chk "8Fh's read cleared it" (gus-line *g*) 0)
  (chk "8Fh: none" (rreg8 #x8F) #xE0)
  ;; a volume ramp on voice 5: 100h up to FF0h by 3Fh a frame, its IRQ: (FF0h - 100h) / 3Fh = 60.9: 61 frames
  (wr #x342 5)
  (reg16 9 #x1000) (reg8 6 #x3F) (reg8 7 #x10) (reg8 8 #xFF)
  (reg8 13 #x20)
  (at 1360)                                           ; from 6100 us, frames 270-328: 59
  (chk "the ramp: no IRQ after 59 frames" (gus-line *g*) 0)
  (at 60)                                             ; to 331: 62
  (chk "the ramp's IRQ" (logand (rd #x246) #x40) #x40)
  (chk "8Fh: voice 5's ramp" (rreg8 #x8F) #xA5)
  (chk "the ramp at its end" (rreg16 #x89) #xFF00)
  ;; timer 1: from F6h at 7520 us, 10 counts of 80 us (7600, 7680 .. 8320); its IRQ enabled by 45h bit 2
  (reg8 #x45 4) (reg8 #x46 #xF6)
  (at 760)
  (chk "timer 1: not yet after 9 counts" (gus-line *g*) 0)
  (at 40)
  (chk "timer 1: its IRQ at the 10th" (logand (rd #x246) 4) 4)
  (reg8 #x45 0)
  (chk "45h cleared: no IRQ" (gus-line *g*) 0)
  ;; timer 2: from FEh at 8320 us, 2 counts of 320 us (8640, 8960); its IRQ enabled by 45h bit 3, its own status bits
  (reg8 #x45 8) (reg8 #x47 #xFE)
  (at 320)
  (chk "timer 2: not yet after 1 count" (gus-line *g*) 0)
  (at 320)
  (chk "timer 2: its IRQ at the 2nd" (logand (rd #x246) 8) 8)
  (chk "2x8h: both timers' bits" (logand (rd #x248) #x66) #x66)
  (reg8 #x45 0)
  ;; 32 voices: 19293 Hz
  (reg8 #x0E 31)
  (chk "32 voices: the rate" (gus-rate *g*) 19293)
  (host-write-string (if (= *fails* 0) "PASS" "FAILED")) (host-newline))

(define-entry gus-main "main" () (main))
#-ctil (main)
