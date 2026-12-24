;;;; onlymem.lisp - which instructions only load, and which only load or store (REC-ONLY-MEMORY-P, src/rec/guest.lisp)
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; After one of these a machine's block goes on, after any other instruction with an effect it is left. So a name too
;;;; many lets a block run past what the instruction changed, and a missing one only costs time. The Gekko's
;;;; instructions with the bus (DEFBUS PPC-BUS), then those that are neither, whatever files a machine names.

(in-package :rec)

(defun only-memory-names (state places stores)
  (loop for i in (isa-insn-list state)
        when (rec-only-memory-p i state places :stores stores) collect (insn-name i)))

(format t "loads:~{ ~A~}~%" (only-memory-names 'isa.ppc::ppu nil nil))
(format t "stores:~{ ~A~}~%" (set-difference (only-memory-names 'isa.ppc::ppu nil t) (only-memory-names 'isa.ppc::ppu nil nil)))
;; the FPU's loads read MSR by a function that is no reader of the state (GUEST-READERS), DCBZ is a function of the
;; machine's, LWARX and STWCX. have the reservation, the last ones no access at all
(dolist (n '("LFD" "PSQ_L" "STFD" "DCBZ" "DCBI" "ICBI" "SYNC" "LWARX" "STWCX." "MTMSR" "ADD" "B"))
  (let ((i (find n (isa-insn-list 'isa.ppc::ppu) :key (lambda (i) (symbol-name (insn-name i))) :test #'string=)))
    (format t "~A: ~A~%" n (if i (rec-only-memory-p i 'isa.ppc::ppu '(fpr ppu-ps1) :stores t) "no such instruction"))))
