;;;; iopdma.lisp - tests of intrman's DMA channel interrupts, run by an IRX.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An IRX made here (irx.lisp) whose start:
;;;;  - registers a handler for SIO2in's channel (code #x2C) and enables it;
;;;;    the DMA line, which intrman holds, is refused as taken, #x2E as no
;;;;    code; DisableIntr of SIO2out's before and after enabling it with
;;;;    option #x200.
;;;; The test then ends SIO2in's transfer twice: its handler runs in the DMA
;;;; line's interrupt and returns 0, which turns the channel's interrupt off,
;;;; so the second end raises nothing.

(in-package :sys.ps2)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun iop-ram (a) (ram-read32 (+ +iop-flat+ a)))

(defparameter *dma-items*
  `(;; ---- the start
    start
    (addiu 29 29 -32) (sw 31 28 29)
    (addiu 4 0 #x2C) (addiu 5 0 1) (:la 6 dh) (addiu 7 0 #x77) (:call RegisterIntrHandler) (:store 2 r-reg)
    (addiu 4 0 #x2C) (:call EnableIntr) (:store 2 r-en)
    (addiu 4 0 3) (addiu 5 0 1) (:la 6 dh) (addiu 7 0 0) (:call RegisterIntrHandler) (:store 2 r-reg-dma)
    (addiu 4 0 #x2E) (addiu 5 0 1) (:la 6 dh) (addiu 7 0 0) (:call RegisterIntrHandler) (:store 2 r-reg-bad)
    (addiu 4 0 #x2D) (:la 5 res1) (:call DisableIntr) (:store 2 r-dis1)
    (addiu 4 0 #x22D) (:call EnableIntr)
    (:call dicr2) (:store 2 dicr2-on)
    (addiu 4 0 #x2D) (:la 5 res2) (:call DisableIntr) (:store 2 r-dis2)
    (:call dicr2) (:store 2 dicr2-off)
    (lw 31 28 29) (addiu 29 29 32) (jr 31) (addiu 2 0 2)
    ;; ---- dicr2(): DICR2 as read
    dicr2 (:li 8 #x1F801574) (lw 2 0 8) (jr 31) (sll 0 0 0)
    ;; ---- SIO2in's handler: its argument and context kept, counted; 0 turns its interrupt off
    dh (addiu 29 29 -24) (sw 31 20 29)
    (:store 4 d-arg) (:call QueryIntrContext) (:store 2 d-intr)
    (:load 8 d-count) (addiu 8 8 1) (:store 8 d-count)
    (lw 31 20 29) (addiu 29 29 24) (jr 31) (addiu 2 0 0)
    ;; ---- imports
    (:import "intrman" #x0102 (4 RegisterIntrHandler) (6 EnableIntr) (7 DisableIntr) (23 QueryIntrContext))
    ;; ---- data
    r-reg 0 r-en 0 r-reg-dma 0 r-reg-bad 0 r-dis1 0 res1 0 r-dis2 0 res2 0
    dicr2-on 0 dicr2-off 0
    d-arg 0 d-intr 0 d-count 0))

(defun iopdma-main ()
  (stage-reset)
  (iop-cpu-reset)
  (iop-kernel-reset)
  (setq *kern-log* 0 *sifq-head* 0 *sifq-tail* 0)
  (multiple-value-bind (words relocs labels) (irx-assemble *dma-items*)
    (let* ((v (make-irx words #() (* 4 (length words)) relocs "testD" #x0101))
           (id (iop-load-module #x100000 (put-file v #x100000)))
           (base (aref *iop-mod-base* 0)))
      (flet ((adr (l) (+ base (irx-label labels l)))
             (at (l) (iop-ram (+ base (irx-label labels l)))))
        (check "the module loads" id 1)
        (mem-write 8 #x180010 109) (mem-write 8 #x180011 0)
        (iop-start-module 1 #x180010 1 0 0)
        (iop-run 50000)
        (check "SIO2in's code registered and enabled: 0, 0; its enable in DICR2"
               (list (at 'r-reg) (at 'r-en) (logbitp 20 (aref *iop-dma* 61))) '(0 0 t))
        (check "the DMA line intrman's (KE_FOUND_HANDLER), #x2E no code (KE_ILLEGAL_INTRCODE)"
               (list (at 'r-reg-dma) (at 'r-reg-bad)) (list (wrap 32 -104) (wrap 32 -101)))
        (check "DisableIntr of SIO2out's: KE_INTRDISABLE; enabled with #x200 (bits 21 and 12), then 0 and #x22D"
               (list (at 'r-dis1) (at 'res1) (logand (at 'dicr2-on) #x201000) (at 'r-dis2) (at 'res2)
                     (logand (at 'dicr2-off) #x200000))
               (list (wrap 32 -103) (wrap 32 -103) #x201000 0 #x22D 0))
        (check "the module waits for nothing: the IOP idles" *iop-idle* 1)
        ;; SIO2in's transfer ends
        (iop-dma-done 11)
        (check "SIO2in's flag up in DICR2, DICR's master flag" (list (logbitp 28 (aref *iop-dma* 61)) (logbitp 31 (aref *iop-dma* 29)))
               '(t t))
        (iop-run 50000)
        (check "its handler ran in the interrupt with its argument; the flag cleared, its 0 turned the channel off"
               (list (at 'd-count) (at 'd-arg) (at 'd-intr) (logbitp 28 (aref *iop-dma* 61)) (logbitp 20 (aref *iop-dma* 61)))
               (list 1 #x77 1 nil nil))
        (iop-dma-done 11)
        (iop-run 50000)
        (check "a second end raises nothing: the handler not called again" (list (at 'd-count) (logbitp 28 (aref *iop-dma* 61)))
               '(1 nil))
)))
  nil)

(iopdma-main)
