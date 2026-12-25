;;;; sys.lisp - CDC 12-bit system-mode tests: 160-A 4-line IRQs, buffer channel, PP 24-channel R/W/F/A/D & Exchange Jump.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.cdc12)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun run-tests ()
  (let ((cpu (make-cdc12)))
    (cdc12-reset-sys cpu #o200)
    ;; 1. 160-A 4-line interrupt controller: line 1 vector = 0020 (saves P at 0020, locks ILOCK, jumps to 0021)
    (setf (aref (cdc12-bank cpu) +bank-r+) 3)
    (cdc12-raise-irq cpu 1)
    (chk "irq-delivered" (cdc12-deliver-irq cpu) 1)
    (chk "irq-saved-p" (cdc12-mem-rd cpu 0 #o20) #o200)
    (chk "irq-pc" (cdc12-pc cpu) #o21)
    (chk "irq-rbank0" (aref (cdc12-bank cpu) +bank-r+) 0)
    (chk "irq-ilock" (cdc12-ilock cpu) 1)
    ;; While ILOCK=1, another IRQ stays blocked
    (cdc12-raise-irq cpu 0)
    (chk "irq-blocked-by-ilock" (cdc12-deliver-irq cpu) 0)

    ;; 2. 160-A Buffer channel input transfer (BER -> BXR) asserts line 0 IRQ on completion
    (cdc12-reset-sys cpu #o200)
    (setf (cdc12-ber cpu) #o300)
    (cdc12-buf-start cpu +buf-in+ #o302)
    (cdc12-buf-dev-put cpu #o1234)
    (cdc12-buf-step cpu)
    (cdc12-buf-dev-put cpu #o5670)
    (cdc12-buf-step cpu)
    (chk "buf-word0" (cdc12-mem-rd cpu 0 #o300) #o1234)
    (chk "buf-word1" (cdc12-mem-rd cpu 0 #o301) #o5670)
    (chk "buf-done-idle" (cdc12-buf-active cpu) +buf-idle+)
    (chk "buf-irq0" (logand (cdc12-ipend cpu) 1) 1)

    ;; 3. PP 24-channel R/W/F/A/D interface + Exchange Jump trigger + Deadstart
    (cdc12-sys-chan-activate cpu 5)
    (chk "ch5-active" (cdc12-sys-chan-active cpu 5) 1)
    (chk "ch5-fn" (cdc12-sys-chan-function cpu 5 #o4321) 1)
    (chk "ch5-out" (cdc12-sys-chan-out cpu 5 #o2467) 1)
    (chk "ch5-dev-get" (cdc12-dev-get cpu 5) #o2467)
    (cdc12-dev-put cpu 5 #o1357)
    (chk "ch5-in" (cdc12-sys-chan-in cpu 5) #o1357)
    (cdc12-sys-chan-disconnect cpu 5)
    (chk "ch5-disconnected" (cdc12-sys-chan-active cpu 5) 0)

    (chk "xj-latch" (cdc12-sys-exchange cpu #o1234 +xj-mxn+) 1)
    (chk "xj-busy-reject" (cdc12-sys-exchange cpu #o2000 +xj-exn+) 0)
    (cdc12-ack-exchange cpu)
    (chk "xj-acked" (cdc12-xj-pending cpu) 0)

    (cdc12-deadstart cpu 2 #o100)
    (chk "deadstart-active" (cdc12-ds-active cpu) 1)
    (chk "deadstart-ch2" (cdc12-sys-chan-active cpu 2) 1))
  (format t "cdc12_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "cdc12_sys failed")))

(run-tests)
