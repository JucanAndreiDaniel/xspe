;;;; sys.lisp - CDC 1700 / Cyber 18 system-mode tests: PM0 page translation on data load/store & LLB/LUB bounds.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.cdc16)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun run-tests ()
  (let ((cpu (make-cdc16)))
    (cdc16-reset-sys cpu #x0400)
    ;; Configure Cyber 18 PM0: logical page 1 (#x0400..#x07FF) -> frame 1 (#x0400)
    ;;                         logical page 2 (#x0800..#x0BFF) -> frame 5 (#x1400)
    (setf (cdc16-pmode cpu) 1
          (aref (cdc16-page cpu) 1) 1
          (aref (cdc16-page cpu) 2) 5)
    ;; Physical word at frame 5 + #x10 (#x1410) = #x1234
    (mem-write 16 (* 2 #x1410) #x1234 :be)
    (mem-write 16 (* 2 #x1411) 0 :be)
    ;; Assemble at #x0400: LDA #x0810, STA #x0811 (2-word absolute memory references)
    (let ((ws (cdc16-assemble :cy18 '((lda #x0810) (sta #x0811)) #x0400)))
      (loop for w in ws for i from 0 do (mem-write 16 (* 2 (+ #x0400 i)) w :be)))
    (cy18-step-sys cpu)
    (chk "pm0-data-load" (aref (cdc16-r cpu) 0) #x1234)
    (cy18-step-sys cpu)
    (chk "pm0-data-store" (mem-read 16 (* 2 #x1411) :be) #x1234)

    ;; Unprotected LLB/LUB bounds violation: PC #x0404 unprotected, LLB=#x0800 LUB=#x080F, STA #x0812 faults
    (setf (cdc16-keys cpu) +key-protect+
          (cdc16-prot-irq cpu) 1
          (cdc16-llb cpu) #x0800
          (cdc16-lub cpu) #x080F
          (cdc16-pfault cpu) 0
          (cdc16-irq-pend cpu) 0)
    (mem-write 16 (* 2 #x1412) #x7777 :be)
    (let ((ws (cdc16-assemble :cy18 '((sta #x0812)) #x0404)))
      (loop for w in ws for i from 0 do (mem-write 16 (* 2 (+ #x0404 i)) w :be)))
    (cy18-step-sys cpu)
    (chk "bounds-pfault" (cdc16-pfault cpu) 1)
    (chk "bounds-irq0" (logand (cdc16-irq-pend cpu) 1) 1)
    (chk "bounds-aborted-write" (mem-read 16 (* 2 #x1412) :be) #x7777)

    ;; LLB = LUB = #x0800 still enforces bounds (rejects write to #x0801)
    (setf (cdc16-llb cpu) #x0800 (cdc16-lub cpu) #x0800 (cdc16-pfault cpu) 0)
    (chk "bounds-eq-reject" (cdc16-bounds-ok-p cpu #x0801) 0)
    (chk "bounds-eq-allow" (cdc16-bounds-ok-p cpu #x0800) 1)

    ;; Unprotected jump to protected word with IEN=0 sets pfault and must NOT advance PC
    (cdc16-prot-set cpu #x0406 0)
    (cdc16-prot-set cpu #x0600 1)
    (setf (cdc16-pc cpu) #x0406 (cdc16-npc cpu) #x0406
          (cdc16-ien cpu) 0 (cdc16-pfault cpu) 0 (cdc16-irq-pend cpu) 0)
    (let ((ws (cdc16-assemble :cy18 '((jmp #x0600)) #x0406)))
      (loop for w in ws for i from 0 do (mem-write 16 (* 2 (+ #x0406 i)) w :be)))
    (cy18-step-sys cpu)
    (chk "jump-prot-pfault" (cdc16-pfault cpu) 1)
    (chk "jump-prot-pc-held" (cdc16-pc cpu) #x0406)

    ;; Interrupt delivery resets pmode to 0 (APM) so handler runs in low memory
    (setf (cdc16-pmode cpu) 1 (cdc16-ien cpu) 1 (aref (cdc16-m cpu) 0) 1)
    (cdc16-raise-irq cpu 0)
    (chk "irq-delivered" (cdc16-poll-irq cpu) 1)
    (chk "irq-resets-pmode" (cdc16-pmode cpu) 0))
  (format t "cdc16_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "cdc16_sys failed")))

(run-tests)
