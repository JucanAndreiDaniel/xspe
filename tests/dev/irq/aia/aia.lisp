;;;; aia.lisp - tests of RISC-V AIA APLIC level setipnum and simultaneous MSI burst delivery.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.irq.aia)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun run-aia-tests ()
  (let ((a (make-aplic)))
    ;; ---- 1. setipnum on level source with line low must NOT latch pending (direct & MSI modes) ----
    (aplic-reset a)
    ;; Direct mode (IE=1, DM=0), source 5 = Level1 (SM=6), enabled, targeting IDC 0 prio 1
    (aplic-write a #x0000 #x100 #xFFFFFFFF)
    (aplic-write a (* 4 5) 6 #xFFFFFFFF)
    (aplic-write a #x1EDC 5 #xFFFFFFFF)
    (aplic-write a (+ #x3000 (* 4 5)) 1 #xFFFFFFFF)
    (aplic-write a #x4000 1 #xFFFFFFFF)
    (aplic-write a #x1CDC 5 #xFFFFFFFF) ; setipnum(5) while line is low
    (check "direct mode: setipnum with level line low stays non-pending"
           (list (logbitp 5 (aplic-read a #x1C00)) (aplic-idc-irq a 0)) '(nil 0))
    ;; MSI mode (IE=1, DM=1): setipnum(5) while line is low must NOT latch pending or emit MSI
    (aplic-write a #x0000 #x104 #xFFFFFFFF)
    (aplic-write a (+ #x3000 (* 4 5)) 5 #xFFFFFFFF)
    (aplic-write a #x1CDC 5 #xFFFFFFFF)
    (check "MSI mode: setipnum with level line low emits no MSI and stays non-pending"
           (list (logbitp 5 (aplic-read a #x1C00)) (aplic-take-msi a)) '(nil 0))
    ;; Raise level line -> MSI delivered; while line stays high, setipnum re-triggers MSI
    (aplic-set-irq a 5 1)
    (check "MSI mode: level line high delivers MSI eiid=5" (logand (aplic-take-msi a) #x7FF) 5)
    (aplic-write a #x1CDC 5 #xFFFFFFFF)
    (check "MSI mode: setipnum while level line high re-emits MSI eiid=5" (logand (aplic-take-msi a) #x7FF) 5)
    ;; Drop line -> setipnum again must do nothing
    (aplic-set-irq a 5 0)
    (aplic-write a #x1CDC 5 #xFFFFFFFF)
    (check "MSI mode: setipnum after line drops emits no MSI" (aplic-take-msi a) 0)

    ;; ---- 2. 100 simultaneous edge interrupts must deliver all 100 MSIs (zero dropped) ----
    (aplic-reset a)
    ;; Configure MSI mode with IE=0 first so all 100 edges latch simultaneously
    (aplic-write a #x0000 #x004 #xFFFFFFFF)
    (dotimes (k 100)
      (let ((id (+ k 1)))
        (aplic-write a (* 4 id) 4 #xFFFFFFFF)            ; Edge1
        (aplic-write a (+ #x3000 (* 4 id)) id #xFFFFFFFF) ; hart 0, eiid = id
        (aplic-write a #x1EDC id #xFFFFFFFF)             ; enable
        (aplic-set-irq a id 1)))                         ; rising edge
    ;; Enable domain IE=1 to flush all 100 simultaneous pending edges
    (aplic-write a #x0000 #x104 #xFFFFFFFF)
    (let ((got 0) (sum 0))
      (loop for msg = (aplic-take-msi a)
            while (/= msg 0)
            do (incf got) (incf sum (logand msg #x7FF)))
      (check "100 simultaneous edges deliver all 100 MSIs with exact EIID sum"
             (list got sum) '(100 5050)))

    ;; ---- 3. Full 1024-entry MSI queue with extra pending sources: aplic-deliver-imsic preserves other harts ----
    (aplic-reset a)
    (let ((im0 (make-imsic)) (im1 (make-imsic)))
      (imsic-reset im0) (imsic-reset im1)
      ;; MSI mode, IE=0 first
      (aplic-write a #x0000 #x004 #xFFFFFFFF)
      ;; Queue 500 MSIs for hart 1 + 524 MSIs for hart 0 via genmsi -> queue is completely full (1024/1024)
      (dotimes (k 500)
        (aplic-write a #x3000 (logior (ash 1 18) (+ k 1)) #xFFFFFFFF))
      (dotimes (k 524)
        (aplic-write a #x3000 (logior (ash 0 18) (+ k 1)) #xFFFFFFFF))
      ;; Latch 3 extra pending enabled edge sources targeting hart 0 while queue is full
      (dotimes (k 3)
        (let ((id (+ k 1)))
          (aplic-write a (* 4 id) 4 #xFFFFFFFF)
          (aplic-write a (+ #x3000 (* 4 id)) (+ 600 id) #xFFFFFFFF)
          (aplic-write a #x1EDC id #xFFFFFFFF)
          (aplic-set-irq a id 1)))
      ;; Turn on IE=1: queue is full, so the 3 pending sources must remain pending until drained
      (aplic-write a #x0000 #x104 #xFFFFFFFF)
      ;; Drain hart 0 via aplic-deliver-imsic: delivers 524 hart-0 MSIs, preserves ALL 500 hart-1 MSIs,
      ;; and flushes the 3 pending hart-0 sources after the loop!
      (let ((d0-a (aplic-deliver-imsic a im0 0))
            (d0-b (aplic-deliver-imsic a im0 0))
            (d1   (aplic-deliver-imsic a im1 1)))
        (check "full-queue aplic-deliver-imsic delivers all hart-0 (524 + 3 spilled) and preserves all 500 hart-1 MSIs"
               (list d0-a d0-b d1 (aplic-take-msi a))
               '(524 3 500 0))))))

(run-aia-tests)
