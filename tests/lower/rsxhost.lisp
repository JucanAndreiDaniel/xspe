;;;; rsxhost.lisp - C99 lowering check for src/isa/rsx/hostdraw.lisp (lower_rsx_hostdraw).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.rsx)

(declaim (type (simple-array u32 (4096)) *test-fifo*))
(defvar *test-fifo* (make-array 4096 :element-type 'u32 :initial-element 0))

(define-entry main "main" ()
  (rsx-hd-reset-hw)
  (let ((n0 0) (n1 0) (n2 0) (n3 0) (n4 0) (n5 0) (n6 0))
    (declare (type u32 n0 n1 n2 n3 n4 n5 n6))
    (setq n0 (rsx-hd-emit-init *test-fifo* 0 #xFEED0000 #xFEED0001))
    (setq n1 (rsx-hd-emit-clear *test-fifo* n0))
    (setq *rsx-hd-tex-en* 1 *rsx-hd-tex-dirty* 1 *rsx-hd-va-dirty* 1 *rsx-hd-count* 6)
    (setq n2 (rsx-hd-emit-draw *test-fifo* n1))
    (setq n3 (rsx-hd-emit-copy *test-fifo* n2 #xFEED0000 #xFEED0001 0 #x20000 256 256 256 64))
    ;; Frame 2 clear after copy emits +2 words (WAIT_FOR_IDLE); RTT draw sampling surface 0 emits +6 (WFI + L2 + VC)
    (setq n4 (rsx-hd-emit-clear *test-fifo* n3))
    (setq *rsx-hd-surf-off* #x40000 *rsx-hd-tex-off* 0 *rsx-hd-tex-dirty* 0)
    (setq n5 (rsx-hd-emit-draw *test-fifo* n4))
    ;; Surface height 4096 refuses without writing
    (setq *rsx-hd-surf-h* 4096)
    (setq n6 (rsx-hd-emit-clear *test-fifo* n5))
    (host-write-string "hostdraw words: init ") (host-write-dec n0)
    (host-write-string " clear ") (host-write-dec (- n1 n0))
    (host-write-string " draw ") (host-write-dec (- n2 n1))
    (host-write-string " copy ") (host-write-dec (- n3 n2))
    (host-write-string " clear2 ") (host-write-dec (- n4 n3))
    (host-write-string " rtt ") (host-write-dec (- n5 n4))
    (host-write-string " ref ") (host-write-dec (- n6 n5))
    (host-write-string " err ") (host-write-dec *rsx-hd-error*)
    (host-newline)))

#-ctil (main)
