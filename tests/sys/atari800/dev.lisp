;;;; dev.lisp - Atari 800 unit tests: GTIA colors, ANTIC Mode E/F, POKEY, MC6821 PIA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.atari800)

(defparameter *fails* 0)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~8,'0X want ~8,'0X~%" name got want)))

(defun run-tests ()
  (setq *os-size* 0 *cart-size* 0)
  (a8-power-on 1)
  ;; GTIA color writes
  (a8-write8 #xD01A #x82) ; COLBK
  (a8-write8 #xD016 #x46) ; COLPF0
  (a8-write8 #xD017 #xCA) ; COLPF1
  (a8-write8 #xD018 #x1E) ; COLPF2
  ;; ANTIC Display List at 3000h: Mode E LMS 4000h, JVB 3000h
  (a8-write8 #x3000 #x4E) (a8-write8 #x3001 #x00) (a8-write8 #x3002 #x40)
  (a8-write8 #x3003 #x41) (a8-write8 #x3004 #x00) (a8-write8 #x3005 #x30)
  (a8-write8 #x4000 #x5A) (a8-write8 #x4001 #xFF)
  (a8-write8 #xD402 #x00) (a8-write8 #xD403 #x30) (a8-write8 #xD400 #x22)
  (antic-render-frame)
  (chk "pf0-px" (screen-pixel 0 0) (gtia-color-rgb #x46))
  (chk "pf1-px" (screen-pixel 4 0) (gtia-color-rgb #xCA))
  (chk "pf2-px" (screen-pixel 8 0) (gtia-color-rgb #x1E))
  (chk "bg-px"  (screen-pixel 0 10) (gtia-color-rgb #x82))
  ;; a list of more than one instruction, and the background after its JVB: 8 blank lines, a line of Mode E, one of Mode F
  (a8-write8 #xD01A #x26) (antic-render-frame) ; paint every line another colour first
  (a8-write8 #xD01A #x82)
  (a8-write8 #x3000 #x70) (a8-write8 #x3001 #x4E) (a8-write8 #x3002 #x00) (a8-write8 #x3003 #x40)
  (a8-write8 #x3004 #x0F) (a8-write8 #x3005 #x41) (a8-write8 #x3006 #x00) (a8-write8 #x3007 #x30)
  (a8-write8 #x4028 #x80)
  (antic-render-frame)
  (chk "list-blank" (screen-pixel 0 7) (gtia-color-rgb #x82))
  (chk "list-e" (screen-pixel 0 8) (gtia-color-rgb #x46))
  (chk "list-f-on" (screen-pixel 0 9) (gtia-color-rgb #xCA))
  (chk "list-f-off" (screen-pixel 1 9) (gtia-color-rgb #x1E))
  (chk "list-after" (screen-pixel 0 10) (gtia-color-rgb #x82))
  (chk "list-last" (screen-pixel 319 191) (gtia-color-rgb #x82))
  ;; POKEY RANDOM + Timer 1 IRQ routed to 6502 IRQ
  (a8-write8 #xD20F #x03)
  (a8-write8 #xD200 #x02)
  (a8-write8 #xD201 #xAF)
  (a8-write8 #xD209 #x00)
  (a8-write8 #xD20E #x01)
  (pokey-step-cycles 200)
  (a8-update-irq)
  (chk "pokey-irq" (m6502-irq *cpu*) 1)
  (a8-write8 #xD20E #x00)
  (chk "pokey-clr" (m6502-irq *cpu*) 0)
  ;; PIA Port A read/write
  (a8-write8 #xD302 #x00) (a8-write8 #xD300 #xFF) (a8-write8 #xD302 #x04)
  (a8-write8 #xD300 #x55)
  (chk "pia-pa" (a8-read8 #xD300) #x55)
  (format t "atari800_dev: ~D failures~%" *fails*))

(run-tests)
