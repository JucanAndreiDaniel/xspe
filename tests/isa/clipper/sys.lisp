;;;; sys.lisp - CLIPPER system-mode tests: D-CAMMU translation, precise fault, privilege trap & RETI.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.clipper)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun put32 (a v) (with-isa (clipper) (set-mem 32 a v)))
(defun get32 (a) (with-isa (clipper) (mem 32 a)))

(defun load-code (at items)
  (multiple-value-bind (ps labels) (clipper-assemble at items)
    (declare (ignore labels))
    (with-isa (clipper)
      (loop for p in ps for i from 0 do (set-mem 16 (+ at (* 2 i)) p)))))

(defun run-tests ()
  (let ((cpu (make-clipper)))
    ;; Reset vector #x0000 -> PC=#x1000, SSW=0 (Supervisor, unmapped)
    (put32 #x0000 #x00001000)
    (put32 #x0004 #x00000000)
    ;; Page-0 trap vectors:
    ;;   #x0118 D-page-fault -> PC=#x2000, SSW=0
    ;;   #x0128 D-wprot      -> PC=#x2100, SSW=0
    ;;   #x0308 Privileged   -> PC=#x2200, SSW=0
    (put32 #x0118 #x00002000) (put32 #x011C #x00000000)
    (put32 #x0128 #x00002100) (put32 #x012C #x00000000)
    (put32 #x0308 #x00002200) (put32 #x030C #x00000000)
    (clipper-reset-sys cpu)
    (setf (aref (clipper-r cpu) 15) #x00003F00) ; supervisor stack in hardwired low page 3

    ;; 2-level page tables for mapped mode (SSW.M = 1):
    ;; S-PDO at #x00030000; PDE[0] -> PTO at #x00031000 (bit 0 = 0 = valid)
    (put32 #x00030000 #x00031000)
    ;; PTE[16] (VA #x00010000): PA #x00020000, PL=3 (S:RWX U:RWX, bits 6:3 = 3 -> #x18), F=0
    (put32 (+ #x00031000 (* 16 4)) (logior #x00020000 (ash 3 3)))
    ;; PTE[17] (VA #x00011000): PA #x00021000, PL=10 (S:R-- U:---, bits 6:3 = 10 -> #x50), F=0
    (put32 (+ #x00031000 (* 17 4)) (logior #x00021000 (ash 10 3)))
    ;; PTE[18] (VA #x00012000): invalid (F=1)
    (put32 (+ #x00031000 (* 18 4)) 1)

    (clipper-cammu-write cpu +cammu-d-spdo+ #x00030000)
    (clipper-cammu-write cpu +cammu-i-spdo+ #x00030000)
    (setf (clipper-ssw cpu) +ssw-m+)

    ;; 1. Translated D-CAMMU loadw and storw: VA #x10000 -> PA #x20000
    (put32 #x00020000 #x11223344)
    (put32 #x00020004 0)
    (load-code #x1000 '((loadw 1 2)       ; R2 <- *(R1)
                        (storw 3 2)))     ; *(R3) <- R2
    (setf (aref (clipper-r cpu) 1) #x00010000
          (aref (clipper-r cpu) 3) #x00010004
          (aref (clipper-r cpu) 2) 0)
    (clipper-step-sys cpu)
    (chk "dcammu-loadw" (aref (clipper-r cpu) 2) #x11223344)
    (clipper-step-sys cpu)
    (chk "dcammu-storw" (get32 #x00020004) #x11223344)

    ;; 2. Write-protection fault on PL=10 (VA #x11000) -> vector #x0128 (#x2100)
    (put32 #x00021000 #xCAFEBABE)
    (load-code #x1020 '((storw 1 2)))
    (setf (clipper-pc cpu) #x1020
          (aref (clipper-r cpu) 1) #x00011000
          (aref (clipper-r cpu) 2) #xDEAD0000)
    (clipper-step-sys cpu)
    (chk "dcammu-wprot-pc" (clipper-pc cpu) #x2100)
    (chk "dcammu-wprot-mem" (get32 #x00021000) #xCAFEBABE)
    (chk "dcammu-wprot-faddr" (clipper-dc-fault cpu) #x00011000)

    ;; 3. Precise fault on popw from invalid page (VA #x12000): R1 and R2 unchanged, trap -> #x2000
    (load-code #x1030 '((popw 1 2)))
    (setf (clipper-pc cpu) #x1030
          (clipper-ssw cpu) +ssw-m+
          (aref (clipper-r cpu) 1) #x00012000
          (aref (clipper-r cpu) 2) #xABCDEF01)
    (clipper-step-sys cpu)
    (chk "dcammu-popw-trap" (clipper-pc cpu) #x2000)
    (chk "dcammu-popw-r1-precise" (aref (clipper-r cpu) 1) #x00012000)
    (chk "dcammu-popw-r2-precise" (aref (clipper-r cpu) 2) #xABCDEF01)

    ;; 4. Privileged WAIT in user mode -> vector #x0308 (#x2200), then RETI returns to user mode
    (load-code #x1040 '((wait)))
    (load-code #x2200 '((reti 15)))
    (setf (clipper-pc cpu) #x1040
          (clipper-ssw cpu) 0
          (aref (clipper-r cpu) 15) #x00003F00)
    (clipper-set-mode cpu 1) ; user mode (unmapped for code at #x1040)
    (clipper-step-sys cpu)
    (chk "priv-trap-pc" (clipper-pc cpu) #x2200)
    (chk "priv-trap-sup" (bit-at (clipper-ssw cpu) 30) 0)
    (clipper-step-sys cpu) ; RETI
    (chk "reti-pc" (clipper-pc cpu) #x1040)
    (chk "reti-user" (bit-at (clipper-ssw cpu) 30) 1)

    ;; 5. Unverified C400 movs2c/movc2s encodings (#xB606 / #xB607) are refused (decode = -1)
    (chk "no-movs2c" (clipper-decode (ash #xB606 48)) -1)
    (chk "no-movc2s" (clipper-decode (ash #xB607 48)) -1)

    ;; 6. PTE PL check precedes Dirty update & clean-TLB write hit updates hit-slot in place (no duplicate)
    (clipper-dcammu-flush cpu 0)
    ;; Page 19 (VA #x13000 -> PA #x23000): PL=3 (RW), R=0, D=0
    (put32 (+ #x00031000 (* 19 4)) (logior #x00023000 (ash 3 3)))
    ;; Page 20 (VA #x14000 -> PA #x24000): PL=10 (S:R--), R=0, D=0
    (put32 (+ #x00031000 (* 20 4)) (logior #x00024000 (ash 10 3)))
    (setf (clipper-ssw cpu) +ssw-m+
          (clipper-exc cpu) +exc-none+)
    ;; Denied write to VA #x14000 must NOT set Dirty (bit 2) or Referenced (bit 1) in PTE[20]
    (clipper-sys-store cpu 32 #x00014000 #x12345678)
    (chk "wprot-no-dirty" (logand (get32 (+ #x00031000 (* 20 4))) 6) 0)
    ;; Read VA #x13000 (populates TLB clean: R=1, D=0), then write VA #x13000 (clean-TLB write hit)
    (setf (clipper-exc cpu) +exc-none+)
    (put32 #x00023000 #x00000042)
    (chk "clean-tlb-rd" (clipper-sys-load cpu 32 #x00013000) #x42)
    (chk "clean-tlb-pte-r-only" (logand (get32 (+ #x00031000 (* 19 4))) 6) 2)
    (clipper-sys-store cpu 32 #x00013000 #x00000099)
    (chk "clean-tlb-wr-dirty" (logand (get32 (+ #x00031000 (* 19 4))) 6) 6)
    ;; Verify set 19 does not hold duplicate tags in both ways
    (let* ((base (* (logand 19 63) 2))
           (t0 (aref (clipper-dtlb-tag cpu) base))
           (t1 (aref (clipper-dtlb-tag cpu) (+ base 1))))
      (chk "clean-tlb-no-dup" (if (and (/= t0 0) (= t0 t1)) 1 0) 0))

    ;; 7. clipper-intrap pushes frame via D-CAMMU in mapped system mode (matching RETI)
    ;; Map supervisor stack page VA #x15000 -> PA #x25000 (PL=3 RW)
    (put32 (+ #x00031000 (* 21 4)) (logior #x00025000 (ash 3 3)))
    (put32 #x0118 #x00002000) (put32 #x011C +ssw-m+)
    (load-code #x2000 '((reti 15)))
    (load-code #x1050 '((loadw 1 2))) ; R1 = invalid VA #x12000 -> D-page-fault
    (setf (clipper-pc cpu) #x1050
          (clipper-ssw cpu) +ssw-m+
          (clipper-exc cpu) +exc-none+
          (aref (clipper-r cpu) 15) #x00015100
          (aref (clipper-r cpu) 1) #x00012000)
    (clipper-step-sys cpu)
    (chk "mapped-intrap-pc" (clipper-pc cpu) #x2000)
    (chk "mapped-intrap-pushed-pc" (get32 #x000250FC) #x1050)
    (clipper-step-sys cpu) ; RETI pops via D-CAMMU from VA #x150F4 -> PA #x250F4
    (chk "mapped-reti-pc" (clipper-pc cpu) #x1050)

    ;; 8. Trace trap clears SSW.TP and does not re-set TP inside trace handler SSW
    (put32 #x0310 #x00002300) (put32 #x0314 #x00000000)
    (load-code #x1060 '((noop 0) (noop 0)))
    (setf (clipper-pc cpu) #x1060
          (clipper-ssw cpu) 0
          (clipper-psw cpu) #x00800000 ; PSW.T = 1
          (aref (clipper-r cpu) 15) #x00003F00)
    (clipper-step-sys cpu) ; arms SSW.TP = 1
    (chk "trace-armed" (if (/= (logand (clipper-ssw cpu) +ssw-tp+) 0) 1 0) 1)
    (clipper-step-sys cpu) ; fires trace trap -> #x2300 with SSW.TP = 0
    (chk "trace-vec-pc" (clipper-pc cpu) #x2300)
    (chk "trace-handler-tp-clear" (logand (clipper-ssw cpu) +ssw-tp+) 0)

    ;; 9. Prioritized IRQ masking: SSW.IL=5 blocks level 5, allows level 6
    (put32 (+ #x0800 (* (+ (* 6 16) 1) 8)) #x00002400)
    (put32 (+ #x0800 (* (+ (* 6 16) 1) 8) 4) #x00000000)
    (setf (clipper-pc cpu) #x1070
          (clipper-ssw cpu) (logior +ssw-ei+ (ash 5 4)))
    (clipper-raise-irq cpu 5 0)
    (chk "irq-same-lvl-masked" (clipper-check-interrupts cpu) 0)
    (clipper-raise-irq cpu 6 1)
    (chk "irq-higher-lvl-taken" (clipper-check-interrupts cpu) 1)
    (chk "irq-higher-pc" (clipper-pc cpu) #x2400))
  (format t "clipper_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "clipper_sys failed")))

(run-tests)
