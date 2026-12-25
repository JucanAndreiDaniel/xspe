;;;; mem.lisp - OpenRISC 1000 loads, stores, LL/SC atomics, movhi, adrp and SPR access.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.or1k)

;;; ---- loads (big-endian) ---------------------------------------------------

(defor1k l-lwz (:asm "l.lwz" rd (simm simm16) ra) (:doc "Load Single Word and Extend with Zero")
  (set-reg gpr rd (mem 32 (wrap 32 (+ (reg gpr ra) (sext 16 simm16))))))

(defor1k l-lws (:asm "l.lws" rd (simm simm16) ra) (:doc "Load Single Word and Extend with Sign")
  (set-reg gpr rd (mem 32 (wrap 32 (+ (reg gpr ra) (sext 16 simm16))))))

(defor1k l-lwa (:asm "l.lwa" rd (simm simm16) ra) (:doc "Load Single Word Atomic (LL)")
  (let ((addr (wrap 32 (+ (reg gpr ra) (sext 16 simm16)))))
    (set-reg gpr rd (mem 32 addr))
    (setf (or1k-lr-valid cpu) 1 (or1k-lr-addr cpu) addr)))

(defor1k l-lbz (:asm "l.lbz" rd (simm simm16) ra) (:doc "Load Byte and Extend with Zero")
  (set-reg gpr rd (mem 8 (wrap 32 (+ (reg gpr ra) (sext 16 simm16))))))

(defor1k l-lbs (:asm "l.lbs" rd (simm simm16) ra) (:doc "Load Byte and Extend with Sign")
  (set-reg gpr rd (wrap 32 (sext 8 (mem 8 (wrap 32 (+ (reg gpr ra) (sext 16 simm16))))))))

(defor1k l-lhz (:asm "l.lhz" rd (simm simm16) ra) (:doc "Load Half Word and Extend with Zero")
  (set-reg gpr rd (mem 16 (wrap 32 (+ (reg gpr ra) (sext 16 simm16))))))

(defor1k l-lhs (:asm "l.lhs" rd (simm simm16) ra) (:doc "Load Half Word and Extend with Sign")
  (set-reg gpr rd (wrap 32 (sext 16 (mem 16 (wrap 32 (+ (reg gpr ra) (sext 16 simm16))))))))

;;; ---- stores (big-endian, split 16-bit signed immediate) -------------------

(defor1k l-sw (:asm "l.sw" (split16 immhi immlo) ra rb) (:doc "Store Single Word")
  (set-mem 32 (wrap 32 (+ (reg gpr ra) (or1k-split-s16))) (reg gpr rb)))

(defor1k l-sb (:asm "l.sb" (split16 immhi immlo) ra rb) (:doc "Store Byte")
  (set-mem 8 (wrap 32 (+ (reg gpr ra) (or1k-split-s16))) (wrap 8 (reg gpr rb))))

(defor1k l-sh (:asm "l.sh" (split16 immhi immlo) ra rb) (:doc "Store Half Word")
  (set-mem 16 (wrap 32 (+ (reg gpr ra) (or1k-split-s16))) (wrap 16 (reg gpr rb))))

(defor1k l-swa (:asm "l.swa" (split16 immhi immlo) ra rb) (:doc "Store Single Word Atomic (SC)")
  (let* ((addr (wrap 32 (+ (reg gpr ra) (or1k-split-s16))))
         (ok (and (/= (or1k-lr-valid cpu) 0) (= addr (or1k-lr-addr cpu)))))
    (set-reg-field sr f (b2i ok))
    (when ok
      (set-mem 32 addr (reg gpr rb)))
    (setf (or1k-lr-valid cpu) 0)))

;;; ---- immediate high / page address / SPR transfer -------------------------

(defor1k l-movhi (:asm "l.movhi" rd uimm16) (:doc "Move Immediate High")
  (set-reg gpr rd (wrap 32 (ash uimm16 16))))

(defor1k l-adrp (:asm "l.adrp" rd (disp21 disp21)) (:doc "PC-Relative 8 KiB Page Address")
  (set-reg gpr rd (wrap 32 (+ (logand (insn-pc) #xFFFFE000) (ash (sext 21 disp21) 13)))))

(defor1k l-mfspr (:asm "l.mfspr" rd ra uimm16) (:doc "Move From Special-Purpose Register (privileged unless SR.SUMRA=1)")
  (if (and (= (or1k-supervisor-p cpu) 0) (= (logand (or1k-sr cpu) +sr-sumra+) 0))
      (raise :illegal)
      (let ((idx (wrap 16 (logior (reg gpr ra) uimm16))))
        (set-reg gpr rd (or1k-spr-read cpu idx)))))

(defor1k l-mtspr (:asm "l.mtspr" ra rb (usplit16 immhi immlo)) (:doc "Move To Special-Purpose Register (privileged)")
  (if (= (or1k-supervisor-p cpu) 0)
      (raise :illegal)
      (let ((idx (wrap 16 (logior (reg gpr ra) (or1k-split-u16)))))
        (or1k-spr-write cpu idx (reg gpr rb)))))
