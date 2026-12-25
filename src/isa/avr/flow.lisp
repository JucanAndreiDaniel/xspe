;;;; flow.lisp - AVR branches, jumps, calls, returns, skips and MCU control.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AVRISAM] chapter 5: PC is word-addressed (16 or 22 bits). Relative
;;;; branches (BRBS, BRBC, RJMP, RCALL) target PC + 1 + signed-offset.
;;;; Skip instructions (CPSE, SBRC, SBRS, SBIC, SBIS) skip 1 or 2 words
;;;; depending on the next instruction's length.

(in-package :isa.avr)

;;; ---- unconditional jumps and calls ----------------------------------------

(defavr rjmp (:asm "rjmp" (rel12 k)) (:doc "Relative Jump")
  (branch-to (pc-rel (sext 12 k))))

(defavr ijmp (:asm "ijmp") (:doc "Indirect Jump (Z)")
  (branch-to (avr-pair-read cpu 30)))

(defavr eijmp (:asm "eijmp") (:doc "Extended Indirect Jump (EIND:Z)")
  (branch-to (logior (ash (logand (reg eind) #x3F) 16) (avr-pair-read cpu 30))))

(defavr jmp (:asm "jmp" (abs22 h1 h0)) (:doc "Jump (22-bit word address)")
  (let ((lo (avr-next-word cpu)))
    (branch-to (logior (ash h1 17) (ash h0 16) lo))))

(defavr rcall (:asm "rcall" (rel12 k)) (:doc "Relative Call to Subroutine")
  (avr-push-pc cpu (avr-npc cpu))
  (branch-to (pc-rel (sext 12 k))))

(defavr icall (:asm "icall") (:doc "Indirect Call to Subroutine (Z)")
  (avr-push-pc cpu (avr-npc cpu))
  (branch-to (avr-pair-read cpu 30)))

(defavr eicall (:asm "eicall") (:doc "Extended Indirect Call to Subroutine (EIND:Z)")
  (avr-push-pc cpu (avr-npc cpu))
  (branch-to (logior (ash (logand (reg eind) #x3F) 16) (avr-pair-read cpu 30))))

(defavr call (:asm "call" (abs22 h1 h0)) (:doc "Long Call to a Subroutine (22-bit word address)")
  (let ((lo (avr-next-word cpu)))
    (avr-push-pc cpu (avr-npc cpu))
    (branch-to (logior (ash h1 17) (ash h0 16) lo))))

(defavr ret (:asm "ret") (:doc "Return from Subroutine")
  (branch-to (avr-pop-pc cpu)))

(defavr reti (:asm "reti") (:doc "Return from Interrupt (sets SREG.I with 1-instruction delay)")
  (set-reg-field sreg i 1)
  (setf (avr-sei-delay cpu) 1)
  (branch-to (avr-pop-pc cpu)))

;;; ---- conditional branches on SREG bits ------------------------------------

(defavr brbc (:asm "brbc" s (rel7 k)) (:doc "Branch if Bit in SREG is Cleared")
  (when (= (bit-at (reg sreg) s) 0)
    (branch-to (pc-rel (sext 7 k)))))

(defavr brbs (:asm "brbs" s (rel7 k)) (:doc "Branch if Bit in SREG is Set")
  (when (/= (bit-at (reg sreg) s) 0)
    (branch-to (pc-rel (sext 7 k)))))

;;; ---- conditional skip instructions (skip 1 or 2 words) --------------------

(defavr cpse (:asm "cpse" rd (rr r1 r0)) (:doc "Compare, Skip if Equal")
  (when (= (reg gpr rd) (reg gpr (avr-rr)))
    (avr-skip-next cpu)))

(defavr sbrc (:asm "sbrc" rr s) (:doc "Skip if Bit in Register is Cleared")
  (when (= (bit-at (reg gpr rr) s) 0)
    (avr-skip-next cpu)))

(defavr sbrs (:asm "sbrs" rr s) (:doc "Skip if Bit in Register is Set")
  (when (/= (bit-at (reg gpr rr) s) 0)
    (avr-skip-next cpu)))

(defavr sbic (:asm "sbic" p s) (:doc "Skip if Bit in I/O Register is Cleared")
  (when (= (bit-at (avr-io-read cpu p) s) 0)
    (avr-skip-next cpu)))

(defavr sbis (:asm "sbis" p s) (:doc "Skip if Bit in I/O Register is Set")
  (when (/= (bit-at (avr-io-read cpu p) s) 0)
    (avr-skip-next cpu)))

;;; ---- MCU control instructions ---------------------------------------------

(defavr nop (:asm "nop") (:doc "No Operation")
  nil)

(defavr wdr (:asm "wdr") (:doc "Watchdog Reset")
  (setf (avr-wdr-count cpu) (wrap 32 (+ (avr-wdr-count cpu) 1))))

(defavr sleep (:asm "sleep") (:doc "Sleep")
  (avr-do-sleep cpu))

(defavr break (:asm "break") (:doc "Break")
  (raise :break))
