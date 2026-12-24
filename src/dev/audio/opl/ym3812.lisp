;;;; ym3812.lisp - a board's one YM3812 (OPL2) as a sound chip that DEFINE-MACHINE-SOUND takes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The same chip as opl.lisp's, at the board's own crystal: one sample each 72 clocks of its input ([YM3812];
;;;; 49716 Hz from 3.579545 MHz, 48611 Hz from 3.5 MHz). The timers count samples, so they follow it. A board
;;;; writes the two ports, reads the status and takes the IRQ line from here; the PC's cards keep their own OPL
;;;; structures and OPL-CATCH-UP.

(in-package :dev.audio.opl)

(defparameter *ym3812* (make-opl))

(defun ym3812-reset () (opl-reset *ym3812* 2 48000 0))
(defun ym3812-write-addr (v) (declare (type u8 v)) (opl-write *ym3812* 0 v))
(defun ym3812-write-data (v) (declare (type u8 v)) (opl-write *ym3812* 1 v))
(defun ym3812-read-status () (opl-read *ym3812* 0))
(defun ym3812-irq-p () "1 while a timer's flag is set (status bit 7)" (if (= (opl-flags *ym3812*) 0) 0 1))
(defun ym3812-step () (opl-sample *ym3812*))
(defun ym3812-out () (aref (aud-fm-outs (opl-fm *ym3812*)) 0))

(defsoundchip ym3812 :divider 72 :reset (ym3812-reset) :step (ym3812-step) :out ((ym3812-out)))
