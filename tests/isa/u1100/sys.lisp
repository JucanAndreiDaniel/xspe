;;;; sys.lisp - UNIVAC 1108 system-mode tests: SLR relocation, guard trap, and fault-precise indirect store.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.u1100)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun wd (f j a x h i u)
  (logior (ash f 30) (ash j 26) (ash a 22) (ash x 18) (ash h 17) (ash i 16) (logand u #o177777)))

(defun run-tests ()
  (let ((cpu (make-u1100)))
    ;; Reset 1108 into system mode: basic-p=1, MSR=#o10000, ASA=#o10400, start P=#o1000
    (u1100-reset-sys cpu #o1000 1 #o10000)
    (setf (u1100-asa-base cpu) #o10400)
    ;; Configure Basic Mode SLR:
    ;;   I-bank: blocks 1..3 (#o1000..#o3777) -> physical base BI=#o20000
    ;;   D-bank: blocks 4..5 (#o4000..#o5777) -> physical base BD=#o30000
    (u1100-load-slr cpu (logior (ash 1 27) (ash 3 18) (ash 4 9) 5))
    (u1100-set-bases cpu #o20000 #o30000 0)
    ;; Put Guard + Relative mode (D3 + D5, D7=0)
    (setf (u1100-psr cpu) (logior +d-guard+ +d-rel+))

    ;; 1. Relocated fetch + data load/store:
    ;;    P=#o1000 -> PA #o20000: LA A0, #o4010 -> reads PA #o30010
    ;;    P=#o1001 -> PA #o20001: SA A0, #o4011 -> writes PA #o30011
    (u1100-set-word cpu #o30010 #o123456701234)
    (u1100-set-word cpu #o30011 0)
    (u1100-set-word cpu #o20000 (wd #o10 0 0 0 0 0 #o4010)) ; LA A0, #o4010
    (u1100-set-word cpu #o20001 (wd #o01 0 0 0 0 0 #o4011)) ; SA A0, #o4011
    (u1108-step-sys cpu)
    (chk "slr-load" (aref (u1100-cr cpu) (u1100-a cpu 0)) #o123456701234)
    (u1108-step-sys cpu)
    (chk "slr-store" (u1100-word cpu #o30011) #o123456701234)

    ;; 2. Fault-precise indirect store: SA A0, *#o7000 (i=1, #o7000 out of D-bank #o4000..#o5777)
    ;;    Must raise :limit -> MSR+#o240 (#o10240) and MUST NOT corrupt CR[0] (X0)!
    (setf (aref (u1100-cr cpu) 0) #o765432107654)
    (u1100-set-word cpu #o20002 (wd #o01 0 0 0 0 1 #o7000)) ; SA A0, *#o7000
    (u1108-step-sys cpu)
    (chk "ind-fault-vec" (u1100-pc cpu) (+ #o10000 #o240))
    (chk "ind-fault-cr0-intact" (aref (u1100-cr cpu) 0) #o765432107654)

    ;; 3. Privileged LPS (072-15) in Guard mode -> MSR+#o241 (#o10241)
    (setf (u1100-pc cpu) #o1003
          (u1100-psr cpu) (logior +d-guard+ +d-rel+))
    (u1100-set-word cpu #o20003 (wd #o72 #o15 0 0 0 0 #o4010)) ; LPS #o4010
    (u1108-step-sys cpu)
    (chk "guard-lps-vec" (u1100-pc cpu) (+ #o10000 #o241))
    (chk "guard-lps-exec-mode" (u1100-guard-p cpu) 0)

    ;; 4. Guard-mode read/write of Executive GRS (#o100..#o177) raises :guard (#o10241)
    (setf (aref (u1100-cr cpu) #o100) #o555555555555
          (u1100-pc cpu) #o1004
          (u1100-psr cpu) (logior +d-guard+ +d-rel+))
    (u1100-set-word cpu #o20004 (wd #o10 0 0 0 0 0 #o100)) ; LA A0, #o100 (Exec GRS)
    (u1108-step-sys cpu)
    (chk "guard-exec-grs-rd-vec" (u1100-pc cpu) (+ #o10000 #o241))
    (setf (u1100-pc cpu) #o1005
          (u1100-psr cpu) (logior +d-guard+ +d-rel+))
    (u1100-set-word cpu #o20005 (wd #o01 0 0 0 0 0 #o100)) ; SA A0, #o100 (Exec GRS)
    (u1108-step-sys cpu)
    (chk "guard-exec-grs-wr-vec" (u1100-pc cpu) (+ #o10000 #o241))
    (chk "guard-exec-grs-intact" (aref (u1100-cr cpu) #o100) #o555555555555)

    ;; 5. Guard-mode AAIJ (074-07) raises :guard (#o10241)
    (setf (u1100-pc cpu) #o1006
          (u1100-psr cpu) (logior +d-guard+ +d-rel+))
    (u1100-set-word cpu #o20006 (wd #o74 #o07 0 0 0 0 #o1010))
    (u1108-step-sys cpu)
    (chk "guard-aaij-vec" (u1100-pc cpu) (+ #o10000 #o241))

    ;; 6. Exception delivery from Extended Mode (DB16=0) sets +db-basic+ so Executive vector fetches cleanly
    (u1100-reset-sys cpu #o1000 0 #o10000) ; basic-p = 0 (Extended Mode)
    (setf (u1100-exc cpu) +exc-bdt+)
    (chk "ext-deliver-ok" (u1100-deliver-exc cpu) 1)
    (chk "ext-deliver-basic-mode" (u1100-basic-mode-p cpu) 1)
    (chk "ext-deliver-vec" (u1100-pc cpu) (+ #o10000 #o251)))
  (format t "u1100_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "u1100_sys failed")))

(run-tests)
