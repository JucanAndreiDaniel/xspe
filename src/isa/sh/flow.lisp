;;;; flow.lisp - the SuperH branches, RTE, TRAPA, SLEEP and the moves to and from the control and system registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [SH1SH2PM] 6, [SH4SM] 9 *(unverified)*, [MAME] sh.cpp, sh2.cpp, sh4.cpp.
;;;; A branch target is the operand PC (the instruction + 4, state.lisp)
;;;; plus 2 * disp; BRAF and BSRF add Rn to it. The delayed branches write
;;;; nnpc (core's branch-to): the next instruction runs in the delay slot.
;;;; BT and BF have no delay slot (core's branch-now). Every branch is
;;;; slot illegal in a delay slot (:no-slot, defsh.lisp).
;;;;
;;;; RTE: level 1 and 2 pop PC, then SR, from the stack; level 3 and 4
;;;; restore SR from SSR and branch to SPC. The new SR is in effect for
;;;; the delay slot, as [MAME] sh2.cpp and sh4.cpp RTE write it at once
;;;; *(unverified)*.
;;;;
;;;; The control registers: on level 3 and 4 every LDC and STC is
;;;; privileged except those of GBR [SH4SM] 9 *(unverified)*. LDC.L
;;;; @Rm+,SR advances Rm in the bank in use before the write of SR (MAME's
;;;; LDCMSR advances it in the new bank: a choice, named).

(in-package :isa.sh)

;; the target of a disp field of WIDTH bits
(defmacro disp-target (width) `(pc-rel (+ 2 (* 2 (sext ,width d)))))

(defsh bra.d (:doc "BRA label: delayed") (:no-slot) (branch-to (disp-target 12)))
(defsh bsr.d (:doc "BSR label: delayed, PR the return address") (:no-slot)
  (set-reg pr (wrap 32 (link-address)))
  (branch-to (disp-target 12)))
(defsh bt.d (:doc "BT label: when T = 1, no delay slot") (:no-slot)
  (when (= (tbit) 1) (branch-now (disp-target 8))))
(defsh bf.d (:doc "BF label: when T = 0, no delay slot") (:no-slot)
  (when (= (tbit) 0) (branch-now (disp-target 8))))
(defsh bt.s.d (:doc "BT/S label: when T = 1, delayed") (:no-slot)
  (when (= (tbit) 1) (branch-to (disp-target 8))))
(defsh bf.s.d (:doc "BF/S label: when T = 0, delayed") (:no-slot)
  (when (= (tbit) 0) (branch-to (disp-target 8))))
(defsh braf.n (:doc "BRAF Rn: delayed, to the operand PC + Rn") (:no-slot)
  (branch-to (+ (op-pc) (reg r n))))
(defsh bsrf.n (:doc "BSRF Rn: delayed, to the operand PC + Rn, PR the return address") (:no-slot)
  (let ((to (+ (op-pc) (reg r n))))
    (set-reg pr (wrap 32 (link-address)))
    (branch-to to)))
(defsh jmp.atn (:doc "JMP @Rn: delayed") (:no-slot) (branch-to (reg r n)))
(defsh jsr.atn (:doc "JSR @Rn: delayed, PR the return address") (:no-slot)
  (let ((to (reg r n)))
    (set-reg pr (wrap 32 (link-address)))
    (branch-to to)))
(defsh rts (:doc "RTS: delayed, to PR") (:no-slot) (branch-to (reg pr)))

(defsh rte (:doc "RTE: return from an exception, delayed") (:no-slot) (:privileged)
  (prop-case :level
    ((1 2)
     (let* ((sp (reg r 15)) (pc (rd 32 sp)) (sr (rd 32 (wrap 32 (+ sp 4)))))
       (set-reg r 15 (wrap 32 (+ sp 8)))
       (mcall set-sr sr)
       (branch-to pc)))
    (t
     (let ((pc (reg spc)))
       (mcall set-sr (reg ssr))
       (branch-to pc)))))

;; TRAPA #imm: the number (times 4, TRA's format [SH4SM] 5.?) is kept in
;; tra; the step delivers it (exc.lisp)
(defsh trapa.i (:doc "TRAPA #imm: an unconditional trap") (:no-slot)
  (setf (sh-tra cpu) (* 4 i))
  (raise :syscall))

;; SLEEP: the CPU waits for an interrupt (exec.lisp's step, stop 1); the
;; next instruction is the one an interrupt returns to [MAME] sh2.cpp
(defsh sleep (:doc "SLEEP: wait for an interrupt") (:privileged)
  (setf (sh-stop cpu) 1))

;;; ---- SR ----------------------------------------------------------------------------

(defsh ldc.n.sr (:doc "LDC Rm,SR") (:privileged) (mcall set-sr (reg r n)))
(defsh ldc.l.pin.sr (:doc "LDC.L @Rm+,SR") (:privileged)
  (let* ((a (reg r n)) (v (rd 32 a)))
    (set-reg r n (wrap 32 (+ a 4)))
    (mcall set-sr v)))
(defsh stc.sr.n (:doc "STC SR,Rn") (:privileged) (set-reg r n (reg sr)))
(defsh stc.l.sr.pdn (:doc "STC.L SR,@-Rn") (:privileged)
  (let ((a (wrap 32 (- (reg r n) 4))))
    (wr 32 a (reg sr))
    (set-reg r n a)))

;;; ---- the other control and system registers ---------------------------------------
;;;
;;; (define-crmoves reg ldc ldc.l stc stc.l privileged): the four moves of
;;; one register; nil names a move the table does not have

(defmacro define-crmoves (file ldc ldcl stc stcl priv)
  (let ((p (if priv '((:privileged)) nil)))
    `(progn
       ,@(when ldc
           `((defsh ,ldc (:doc ,(format nil "~(~A~) Rm,~A" ldc file)) ,@p
               (set-reg ,file (reg r n)))))
       ,@(when ldcl
           `((defsh ,ldcl (:doc ,(format nil "~(~A~) @Rm+,~A" ldcl file)) ,@p
               (let* ((a (reg r n)) (v (rd 32 a)))
                 (set-reg r n (wrap 32 (+ a 4)))
                 (set-reg ,file v)))))
       ,@(when stc
           `((defsh ,stc (:doc ,(format nil "~(~A~) ~A,Rn" stc file)) ,@p
               (set-reg r n (reg ,file)))))
       ,@(when stcl
           `((defsh ,stcl (:doc ,(format nil "~(~A~) ~A,@-Rn" stcl file)) ,@p
               (let ((a (wrap 32 (- (reg r n) 4))))
                 (wr 32 a (reg ,file))
                 (set-reg r n a))))))))

(define-crmoves gbr ldc.n.gbr ldc.l.pin.gbr stc.gbr.n stc.l.gbr.pdn nil)
(define-crmoves vbr ldc.n.vbr ldc.l.pin.vbr stc.vbr.n stc.l.vbr.pdn t)
(define-crmoves ssr ldc.n.ssr ldc.l.pin.ssr stc.ssr.n stc.l.ssr.pdn t)
(define-crmoves spc ldc.n.spc ldc.l.pin.spc stc.spc.n stc.l.spc.pdn t)
(define-crmoves sgr ldc.n.sgr ldc.l.pin.sgr stc.sgr.n stc.l.sgr.pdn t)
(define-crmoves dbr ldc.n.dbr ldc.l.pin.dbr stc.dbr.n stc.l.dbr.pdn t)
(define-crmoves mach lds.n.mach lds.l.pin.mach sts.mach.n sts.l.mach.pdn nil)
(define-crmoves macl lds.n.macl lds.l.pin.macl sts.macl.n sts.l.macl.pdn nil)
(define-crmoves pr lds.n.pr lds.l.pin.pr sts.pr.n sts.l.pr.pdn nil)

;;; the banked registers (level 3 and 4): Rb_BANK is R0-R7 of the bank not
;;; in use, rbank (state.lisp) [MAME] sh4.cpp LDCRBANK

(defsh ldc.n.bank (:doc "LDC Rm,Rb_BANK") (:privileged) (set-reg rbank b (reg r n)))
(defsh ldc.l.pin.bank (:doc "LDC.L @Rm+,Rb_BANK") (:privileged)
  (let* ((a (reg r n)) (v (rd 32 a)))
    (set-reg r n (wrap 32 (+ a 4)))
    (set-reg rbank b v)))
(defsh stc.bank.n (:doc "STC Rb_BANK,Rn") (:privileged) (set-reg r n (reg rbank b)))
(defsh stc.l.bank.pdn (:doc "STC.L Rb_BANK,@-Rn") (:privileged)
  (let ((a (wrap 32 (- (reg r n) 4))))
    (wr 32 a (reg rbank b))
    (set-reg r n a)))

;;; ---- ABI relocation facts (src/core/reloc.lisp) ---------------------------

(defabi-relocs sh-elf
  :isa isa.sh::sh4
  :ref "[SH4SM]; SuperH ELF relocations (R_SH_DIR32=1)"
  :elf (:machine 42 :flags 9 :abs64 1 :patch-bytes 2
        :call-reloc 1 :call-addend 0
        :addr-reloc 1 :addr-off 0 :addr-addend 0
        :addr-lo-pcrel nil :pad-byte 0 :nop-bytes ((#x09 #x00))))
