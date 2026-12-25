;;;; flow.lisp - Axis CRIS v10 / v32 branches, calls, jumps, flags, CCS stack and traps.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Semantics follow [CRISV32PRM] and GNU binutils' cpu/cris.cpu [BINUTILS].

(in-package :isa.cris)

(defsemantics cris cris-rfe-pop-ccs ()
  "Pop one 10-bit level off the 3-level CCS stack (shared by RFE and RFN, v32)."
  (let* ((old (reg ccs))
         (keep (logand old #xC0000000))
         (shifted (logand (ash (logand old #x3FFDFC00) -10) #x3FFFFFFF))
         (p1 (if (/= (logand old #x20000) 0) 1 0))
         (rbit (cris-flag cpu 8))
         (new-p (if (and (/= rbit 0) (= p1 0)) 0 #x80)))
    (cris-preg-write cpu 13 (logior keep shifted new-p)))
  nil)

;;; ---- conditional branches and conditional set -----------------------------

(defcris bcc (:asm "bcc" cc (rel9 o)) (:doc "Conditional branch with 9-bit signed byte offset (delayed)")
  (let* ((disp9 (sext 9 (logior (ash (logand o 1) 8) (logand o #xFE))))
         (base (feature-case (:crisv32 (cris-pc cpu)) (t (cris-npc cpu))))
         (target (wrap 32 (+ base disp9)))
         (taken (cris-cond-p cpu cc)))
    (cris-reset-xp cpu)
    (when (/= taken 0)
      (cris-delay-branch cpu target))))

(defcris bcc-w (:asm "bcc-w" cc (rel16)) (:doc "Conditional branch with 16-bit signed byte offset (delayed)")
  (let* ((disp16 (sext 16 (cris-next16 cpu)))
         (base (feature-case (:crisv32 (cris-pc cpu)) (t (cris-npc cpu))))
         (target (wrap 32 (+ base disp16)))
         (taken (cris-cond-p cpu cc)))
    (cris-reset-xp cpu)
    (when (/= taken 0)
      (cris-delay-branch cpu target))))

(defcris scc (:asm "scc" cc r1) (:doc "Set register to 1 if condition holds, else 0")
  (let ((v (cris-cond-p cpu cc)))
    (cris-gpr-write cpu r1 v)
    (cris-reset-xp cpu)))

;;; ---- CRISv32 PC-relative & absolute jumps/calls (all delayed) -------------

(defcris bas (:asm "bas" (rel32) p) (:doc "Branch and save PC+8 to P (v32, delayed); aliases ba.d, bsr")
  (let* ((disp (sext 32 (cris-next32 cpu)))
         (target (wrap 32 (+ (cris-pc cpu) disp)))
         (ret (wrap 32 (+ (cris-pc cpu) 8))))
    (cris-preg-write cpu p ret)
    (cris-reset-xp cpu)
    (cris-delay-branch cpu target)))

(defcris basc (:asm "basc" (rel32) p) (:doc "Branch and save PC+10 to P for 32-bit delay slot (v32); alias bsrc")
  (let* ((disp (sext 32 (cris-next32 cpu)))
         (target (wrap 32 (+ (cris-pc cpu) disp)))
         (ret (wrap 32 (+ (cris-pc cpu) 10))))
    (cris-preg-write cpu p ret)
    (cris-reset-xp cpu)
    (cris-delay-branch cpu target)))

(defcris jas-r (:asm "jas-r" r1 p) (:doc "Jump to register and save PC+4 to P (v32, delayed); aliases jump, jsr")
  (let ((target (cris-gpr-read cpu r1))
        (ret (wrap 32 (+ (cris-pc cpu) 4))))
    (cris-preg-write cpu p ret)
    (cris-reset-xp cpu)
    (cris-delay-branch cpu target)))

(defcris jas-c (:asm "jas-c" (abs32) p) (:doc "Jump to 32-bit address and save PC+8 to P (v32, delayed); aliases jump, jsr")
  (let ((target (cris-next32 cpu))
        (ret (wrap 32 (+ (cris-pc cpu) 8))))
    (cris-preg-write cpu p ret)
    (cris-reset-xp cpu)
    (cris-delay-branch cpu target)))

(defcris jasc-r (:asm "jasc-r" r1 p) (:doc "Jump to register and save PC+6 to P (v32, delayed); alias jsrc")
  (let ((target (cris-gpr-read cpu r1))
        (ret (wrap 32 (+ (cris-pc cpu) 6))))
    (cris-preg-write cpu p ret)
    (cris-reset-xp cpu)
    (cris-delay-branch cpu target)))

(defcris jasc-c (:asm "jasc-c" (abs32) p) (:doc "Jump to 32-bit address and save PC+10 to P (v32, delayed); alias jsrc")
  (let ((target (cris-next32 cpu))
        (ret (wrap 32 (+ (cris-pc cpu) 10))))
    (cris-preg-write cpu p ret)
    (cris-reset-xp cpu)
    (cris-delay-branch cpu target)))

(defcris jump-p (:asm "jump-p" p) (:doc "Jump to special register P (v32, delayed); aliases ret, rete, retn")
  (let ((target (cris-preg-read cpu p)))
    (cris-reset-xp cpu)
    (cris-delay-branch cpu target)))

;;; ---- CRISv10 jumps / calls (no delay slot) --------------------------------

(defcris jump-r (:asm "jump-r" r1 p) (:doc "Jump/JSR/JIR register (v10, no delay slot)")
  (let ((target (cris-gpr-read cpu r1))
        (ret (cris-npc cpu)))
    (cris-preg-write cpu p ret)
    (cris-reset-xp cpu)
    (branch-to target)))

(defcris jump-m (:asm "jump-m" i r1 p) (:doc "Jump/JSR/JIR memory or 32-bit immediate (v10, no delay slot)")
  (let* ((target (cris-read-src-op cpu r1 i 4))
         (ret (cris-npc cpu)))
    (cris-preg-write cpu p ret)
    (cris-reset-xp cpu)
    (branch-to target)))

;;; ---- explicit flag manipulation & CCS stack (v32) -------------------------

(defcris setf (:asm "setf" fhi flo) (:doc "Set condition code flags explicitly; aliases ax, ei, v32 nop")
  (let* ((raw (logior (ash fhi 4) flo))
         ;; User mode (U=1) may only modify user flags C,V,Z,N,X,P (#x9F)
         (mask (if (/= (cris-flag cpu 6) 0) (logand raw #x9F) raw))
         (next (logior (cris-ccs cpu) mask)))
    (feature-case
      (:crisv32 (cris-preg-write cpu +p-ccs+ next))
      (t (setf (cris-ccs cpu) next)))
    (setf (cris-prefix-active cpu) 0)
    ;; X stays 1 only if explicitly set by this SETF (e.g. AX)
    (when (= (logand mask +cc-x+) 0)
      (cris-set-flag cpu 4 0))))

(defcris clearf (:asm "clearf" fhi flo) (:doc "Clear condition code flags explicitly; alias di")
  (let* ((raw (logior (ash fhi 4) flo))
         (mask (if (/= (cris-flag cpu 6) 0) (logand raw #x9F) raw))
         (next (logand (cris-ccs cpu) (wrap 32 (lognot mask)))))
    (feature-case
      (:crisv32 (cris-preg-write cpu +p-ccs+ next))
      (t (setf (cris-ccs cpu) next)))
    (cris-reset-xp cpu)))

(defcris rfe (:asm "rfe") (:doc "Return from exception: pop CCS stack (v32, privileged)")
  (cris-priv-check
    (cris-rfe-pop-ccs cpu)
    (cris-reset-xp cpu)))

(defcris sfe (:asm "sfe") (:doc "Save flags on exception: push CCS stack left 10 bits (v32, privileged)")
  (cris-priv-check
    (let* ((old (cris-ccs cpu))
           (keep (logand old #xC0000000))
           (pushed (logand (wrap 32 (ash old 10)) #x3FFFFFFF)))
      (cris-preg-write cpu 13 (logior keep pushed)))
    (cris-reset-xp cpu)))

(defcris rfg (:asm "rfg") (:doc "Return from guru mode: clear G/Q and pop CCS stack (v32, privileged)")
  (cris-priv-check
    (cris-rfe-pop-ccs cpu)
    (cris-set-flag cpu 31 0)
    (cris-reset-xp cpu)))

(defcris rfn (:asm "rfn") (:doc "Return from NMI: pop CCS stack and re-enable NMI M=1 (v32, privileged)")
  (cris-priv-check
    (cris-rfe-pop-ccs cpu)
    (cris-set-flag cpu 30 1)
    (cris-reset-xp cpu)))

;;; ---- software breakpoint and halt -----------------------------------------

(defcris break (:asm "break" imm4) (:doc "Software breakpoint trap #imm4")
  (cris-reset-xp cpu)
  (setf (cris-break-vec cpu) imm4)
  (raise :break))

(defcris halt (:asm "halt") (:doc "Halt processor until interrupt (v32, privileged)")
  (cris-priv-check
    (cris-reset-xp cpu)
    (raise :halt)))
