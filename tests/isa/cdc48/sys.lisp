;;;; sys.lisp - CDC 48-bit system-mode tests: Program-mode relocation on data load/store & bounds trap delivery.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.cdc48)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun run-tests ()
  (let ((cpu (make-cdc48)))
    (cdc48-reset-sys cpu #o100 0)
    ;; Program mode with relocation base = #o2000, limit = #o400
    (setf (cdc48-mon cpu) 0)
    (cdc48-set-reloc cpu #o2000 #o400 1)
    ;; Physical word at base + #o200 (#o2200) = #o123456
    (mem-write 64 (* 8 #o2200) #o123456 :be)
    (mem-write 64 (* 8 #o2201) 0 :be)
    ;; Assemble LDA 0, #o200 / STA 0, #o201 at logical #o100 -> physical #o2100
    (let ((ws (cdc48-assemble :cdc1604 '((lda 0 #o200) (sta 0 #o201)) #o100)))
      (loop for w in ws for i from 0 do (mem-write 64 (* 8 (+ #o2100 i)) w :be)))
    (cdc1604-step-sys cpu)
    (chk "reloc-data-load" (aref (cdc48-r cpu) 0) #o123456)
    (cdc1604-step-sys cpu)
    (chk "reloc-data-store" (mem-read 64 (* 8 #o2201) :be) #o123456)

    ;; Out-of-limit instruction fetch (P = #o500 >= limit #o400) with INT-EN=1 delivers +irq-bounds+ to Monitor
    (setf (cdc48-pc cpu) (ash #o500 1)
          (cdc48-npc cpu) (ash #o500 1)
          (cdc48-int-en cpu) 1
          (cdc48-int-mask cpu) (ash 1 +irq-bounds+)
          (cdc48-fault cpu) 0
          (cdc48-stop cpu) +stop-run+)
    (cdc1604-step-sys cpu)
    (chk "fetch-limit-monitor" (cdc48-mon cpu) 1)
    (chk "fetch-limit-running" (cdc48-stop cpu) +stop-run+)
    (chk "fetch-limit-vec" (ash (cdc48-pc cpu) -1) (+ (cdc48-int-vec-base cpu) (* 2 +irq-bounds+) 1))

    ;; Program-mode privileged EXF with INT-EN=0 must halt with +stop-fault+ rather than advance
    (setf (cdc48-mon cpu) 0
          (cdc48-int-en cpu) 0
          (cdc48-int-mask cpu) 0
          (cdc48-int-pend cpu) 0
          (cdc48-stop cpu) +stop-run+
          (cdc48-pc cpu) (ash #o110 1)
          (cdc48-npc cpu) (ash #o110 1))
    (let ((ws (cdc48-assemble :cdc1604 '((exf 0 #o224)) #o110)))
      (loop for w in ws for i from 0 do (mem-write 64 (* 8 (+ #o2110 i)) w :be)))
    (cdc1604-step-sys cpu)
    (chk "priv-exf-masked-stop" (cdc48-stop cpu) +stop-fault+)
    (chk "priv-exf-masked-pc-held" (ash (cdc48-pc cpu) -1) #o110))
  (format t "cdc48_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "cdc48_sys failed")))

(run-tests)
