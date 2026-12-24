;;;; dma.lisp - the Game Boy's OAM DMA: 160 bytes from $XX00 to OAM, a byte an M-cycle.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PANDOCS "OAM DMA Transfer"]. A write of XX to $FF46 copies $XX00-$XX9F to
;;;; $FE00-$FE9F, one byte each M-cycle for 160 M-cycles. Mooneye's
;;;; oam_dma_start, oam_dma_timing and oam_dma_restart give the timing, checked
;;;; on the consoles [MOONEYE]: the write's M-cycle is M = 0, OAM still reads at
;;;; M = 1, the transfer holds it from M = 2 (its first byte) to M = 161 (its
;;;; last), and it reads again at M = 162. A write while one runs starts a new
;;;; one the same way, the old one going on until then. Sources at $E000 and
;;;; above read the work RAM's echo (Pan Docs lists $00 to $DF; above, the echo
;;;; is a choice).
;;;;
;;;; While it runs the CPU reads $FF from OAM ($FE00-$FEFF), and the bus the
;;;; transfer reads is its: the video bus ($8000-$9FFF) for a source there, the
;;;; external bus (the cartridge, the work RAM and its echo) for any other. The
;;;; CPU reads the other bus as usual (mooneye's call_timing and oam_dma_start
;;;; run code from the work RAM and the ROM while a transfer from VRAM runs, on a
;;;; monochrome console); on the transfer's bus it reads the byte the transfer
;;;; reads in that M-cycle and its writes are lost (a choice: Pan Docs says only
;;;; that HRAM is safe). The PPU's scan sees no object meanwhile.

(in-package :sys.gb)

(declaim (type u8 *dma-active* *dma-reg* *dma-wait* *dma-pos* *dma-byte*) (type u16 *dma-src* *dma-next*))
(defparameter *dma-active* 0)
(defparameter *dma-reg* #xFF)           ; $FF46 as written
(defparameter *dma-wait* 0)             ; M-cycles to the start of the transfer written last
(defparameter *dma-pos* 0)              ; the next byte of the running transfer
(defparameter *dma-src* 0)              ; the running transfer's source
(defparameter *dma-next* 0)             ; the source written last
(defparameter *dma-byte* 0)             ; the byte the transfer read in this M-cycle

(defun dma-write (v)
  (declare (type u8 v))
  (setq *dma-reg* v *dma-next* (ash v 8) *dma-wait* 2)
  nil)

(defun dma-copy ()
  "the running transfer's next byte"
  (let ((a (+ *dma-src* *dma-pos*)))
    (declare (type u16 a))
    (setq *dma-byte* (gb-raw-read8 (if (>= a #xE000) (- a #x2000) a)))
    (mem-write 8 (+ +oam+ *dma-pos*) *dma-byte*)
    (setq *dma-pos* (+ *dma-pos* 1)))
  nil)

(defun dma-tick ()
  "one M-cycle, after the CPU's access: the running transfer's byte, its end the M-cycle after its last, or a
   written one's start (its first byte)"
  (when (= *dma-active* 1)
    (if (= *dma-pos* 160) (setq *dma-active* 0) (dma-copy)))
  (when (> *dma-wait* 0)
    (setq *dma-wait* (- *dma-wait* 1))
    (when (= *dma-wait* 0)
      (setq *dma-active* 1 *dma-pos* 0 *dma-src* *dma-next*)
      (dma-copy)))
  nil)
