;;;; sys.lisp - CDC Cyber 180 system-mode tests: Key/Lock & limit on TLB hit, unaligned non-paged base, clean-TLB dirty bit & Exchange.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.cy180)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun w64 (pa v) (with-isa (cy180) (set-mem 64 pa v)))
(defun r64 (pa) (with-isa (cy180) (mem 64 pa)))

(defun run-tests ()
  (let ((cpu (make-cy180)))
    (cy180-reset-sys cpu (cy180-make-pva 1 0 #x1000))
    (setf (cy180-mmu-en cpu) 1
          (cy180-stba cpu) #x00010000
          (cy180-stlen cpu) 16
          (cy180-page-shift cpu) 12 ; 4 KiB pages
          (cy180-ptba cpu) #x00020000
          (cy180-ptlen cpu) 16)

    ;; Segment 1: Paged, lock=#x0042, R/W/X rings=8/8/8, limit=#x0100 (sub-page limit!)
    (w64 (+ #x00010000 (* 1 16)) (cy180-make-seg-desc 1 1 #x0042 8 8 8 #x0100))
    (w64 (+ #x00010000 (* 1 16) 8) #x00020000)
    ;; PTE[0] for seg 1 -> PA #x00030000, Valid=1, R=1, W=1, X=1, Dirty=0
    (w64 #x00020000 (cy180-make-pte 1 1 1 1 #x00030000))
    (w64 #x00030010 #x1122334455667788)

    ;; Segment 2: Non-paged with UNALIGNED base #x00040123 (low 12 bits non-zero!), lock=0, R/W/X=8, limit=#x1000
    (w64 (+ #x00010000 (* 2 16)) (cy180-make-seg-desc 1 0 0 8 8 8 #x1000))
    (w64 (+ #x00010000 (* 2 16) 8) #x00040123)

    ;; 1. Monitor (mon=1) reads seg 1 off #x10 -> populates TLB (clean: Dirty=0)
    (setf (cy180-mon cpu) 1 (cy180-key cpu) #x0042 (cy180-exc cpu) +exc-none+)
    (chk "seg1-mon-read" (cy180-sys-load cpu 64 (cy180-make-pva 8 1 #x10)) #x1122334455667788)

    ;; 2. User (mon=0) with WRONG key hits TLB -> must STILL raise +exc-prot-fault+!
    (setf (cy180-mon cpu) 0
          (cy180-p cpu) (cy180-make-pva 8 0 #x1000)
          (cy180-key cpu) #x0099
          (cy180-exc cpu) +exc-none+)
    (cy180-sys-load cpu 64 (cy180-make-pva 8 1 #x10))
    (chk "tlb-hit-wrong-key-fault" (cy180-exc cpu) +exc-prot-fault+)

    ;; 3. User with RIGHT key but offset #x0200 >= limit #x0100 (same 4 KiB page!) -> +exc-seg-fault+!
    (setf (cy180-key cpu) #x0042 (cy180-exc cpu) +exc-none+)
    (cy180-sys-load cpu 64 (cy180-make-pva 8 1 #x0200))
    (chk "tlb-hit-subpage-limit-fault" (cy180-exc cpu) +exc-seg-fault+)

    ;; 4. Clean-TLB write hit on seg 1 off #x18 -> updates Dirty (bit 62) in in-memory PTE!
    (setf (cy180-exc cpu) +exc-none+)
    (chk "pte-dirty-before" (bit-at (r64 #x00020000) 62) 0)
    (cy180-sys-store cpu 64 (cy180-make-pva 8 1 #x18) #xAABBCCDDEEFF0011)
    (chk "pte-dirty-after-tlb-wr" (bit-at (r64 #x00020000) 62) 1)
    (chk "seg1-written-val" (r64 #x00030018) #xAABBCCDDEEFF0011)

    ;; 5. Non-paged segment with unaligned base #x40123 preserves low 12 bits on both miss and TLB hit
    (setf (cy180-exc cpu) +exc-none+)
    (chk "unaligned-base-miss" (cy180-mmu-translate cpu (cy180-make-pva 8 2 #x0010) +cy180-acc-read+) #x00040133)
    (chk "unaligned-base-hit"  (cy180-mmu-translate cpu (cy180-make-pva 8 2 #x0020) +cy180-acc-read+) #x00040143)

    ;; 6. page-shift = 11 (2 KiB pages) preserves bit 11 of PPN
    (setf (cy180-page-shift cpu) 11)
    (cy180-tlb-flush cpu)
    (w64 (+ #x00020000 8) (logior (ash 1 63) (ash 1 60) #x00030800)) ; VPN 1 -> PA #x30800 (bit 11 set!)
    (w64 (+ #x00010000 (* 1 16)) (cy180-make-seg-desc 1 1 #x0042 8 8 8 #x2000))
    (chk "shift11-pa" (cy180-mmu-translate cpu (cy180-make-pva 8 1 #x0810) +cy180-acc-read+) #x00030810)

    ;; 7. Process State Exchange swaps X0 and toggles Monitor mode
    (setf (aref (cy180-x cpu) 0) #xDEADBEEF)
    (w64 #x00050000 #xCAFEBABE) ; incoming X0
    (w64 (+ #x00050000 (* 32 8)) (cy180-make-pva 1 0 #x2000)) ; incoming P
    (cy180-exchange cpu #x00050000 1)
    (chk "exchange-x0-in" (aref (cy180-x cpu) 0) #xCAFEBABE)
    (chk "exchange-x0-out" (r64 #x00050000) #xDEADBEEF)
    (chk "exchange-mon-toggled" (cy180-mon cpu) 1))
  (format t "cy180_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "cy180_sys failed")))

(run-tests)
