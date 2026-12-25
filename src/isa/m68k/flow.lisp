;;;; flow.lisp - the 680x0 program control: Bcc BRA BSR DBcc Scc, JMP JSR RTS RTR RTD, TRAP TRAPV TRAPcc, NOP ILLEGAL BKPT STOP RESET TAS.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [M68000PM] chapter 4 and 6. A branch is relative to the address of the
;;;; word after the opcode (pc + 2): an 8-bit displacement in the opcode, 0
;;;; for a 16-bit one in the next word, #xFF for a 32-bit one in the next
;;;; two (68020 and later, CPU32; on the 68000 and 68010 #xFF is an 8-bit
;;;; displacement of -1, an odd target that faults when fetched). The
;;;; decoder takes the most specific encoding: Bcc.W and Bcc.L before Bcc.S.
;;;;
;;;; The traps of the instructions (TRAP, TRAPV, TRAPcc, CHK, zero divide)
;;;; are taken after the instruction: their frame holds the next
;;;; instruction's address (exc.lisp).

(in-package :isa.m68k)

;; the address of the word after the opcode
(defmacro pc2 () `(wrap 32 (+ (m68k-pc cpu) 2)))

;; Bcc: T is BRA (bra*), F is BSR (bsr*) [M68000PM] table 3-19 note
(defmacro bcc-body (cc target)
  (case cc
    (0 `(branch-to ,target))
    (1 `(progn (push32 (link-address)) (branch-to ,target)))
    (t `(when (cond-true ,cc) (branch-to ,target)))))

(defmacro def-bcc ()
  `(progn
     ,@(loop for cc from 0 below 16 for c in *conditions*
             for mn = (case cc (0 "bra") (1 "bsr") (t (format nil "b~A" c)))
             append (list
                     `(defm68k ,(m68k-name "~As.rel" mn) (:doc ,(format nil "~:@(~A~).S" mn))
                        (let ((target (wrap 32 (+ (pc2) (sext 8 disp))))) (bcc-body ,cc target)))
                     `(defm68k ,(m68k-name "~Aw.rel" mn) (:doc ,(format nil "~:@(~A~).W" mn))
                        (let ((target (wrap 32 (+ (pc2) (sext 16 (next-word)))))) (bcc-body ,cc target)))
                     `(defm68k ,(m68k-name "~Al.rel" mn) (:doc ,(format nil "~:@(~A~).L (68020 and later, CPU32)" mn))
                        (let ((target (wrap 32 (+ (pc2) (next-long))))) (bcc-body ,cc target)))))))
(def-bcc)

;; DBcc Dn,<label>: if the condition is false, Dn.W - 1, and branch unless it became -1
(defmacro def-dbcc ()
  `(progn
     ,@(loop for cc from 0 below 16 for c in *conditions*
             collect `(defm68k ,(m68k-name "db~A.d.rel" c) (:doc ,(format nil "DB~:@(~A~) Dn,<label>" c))
                        (let ((target (wrap 32 (+ (pc2) (sext 16 (next-word))))))
                          (unless (cond-true ,cc)
                            (let ((n (wrap 16 (- (reg d dy) 1))))
                              (set-dn 16 dy n)
                              (unless (= n #xFFFF) (branch-to target)))))))))
(def-dbcc)

;; Scc <ea>: the byte all ones if the condition is true, else zero
(defmacro def-scc ()
  `(progn
     ,@(loop for cc from 0 below 16 for c in *conditions*
             collect `(defm68k ,(m68k-name "s~A.ea" c) (:doc ,(format nil "S~:@(~A~) <ea>" c))
                        (with-ea (loc ea 1)
                          (loc-write 8 loc (if (cond-true ,cc) #xFF 0)))))))
(def-scc)

;; TRAPcc (68020 and later, CPU32): an optional word or long operand,
;; read and ignored; vector 7 when the condition is true
(defmacro def-trapcc ()
  `(progn
     ,@(loop for cc from 0 below 16 for c in *conditions*
             append (list
                     `(defm68k ,(m68k-name "trap~A" c) (:doc ,(format nil "TRAP~:@(~A~)" c))
                        (when (cond-true ,cc) (raise :trap)))
                     `(defm68k ,(m68k-name "trap~Aw.i" c) (:doc ,(format nil "TRAP~:@(~A~).W #<data>" c))
                        (next-word)
                        (when (cond-true ,cc) (raise :trap)))
                     `(defm68k ,(m68k-name "trap~Al.i" c) (:doc ,(format nil "TRAP~:@(~A~).L #<data>" c))
                        (next-long)
                        (when (cond-true ,cc) (raise :trap)))))))
(def-trapcc)

(defm68k trapv (:doc "TRAPV: vector 7 if V") (when (= (reg-field sr v) 1) (raise :trap)))
(defm68k trap.i (:doc "TRAP #n: vector 32 + n (exc.lisp takes n from the opcode)") (raise :syscall))

(defm68k jmp.ea (:doc "JMP <ea>")
  (with-ea (loc ea 4) (branch-to (ea-address loc))))
(defm68k jsr.ea (:doc "JSR <ea>: push the next instruction's address")
  (with-ea (loc ea 4)
    (push32 (link-address))
    (branch-to (ea-address loc))))
(defm68k rts (:doc "RTS")
  (let ((sp (reg a 7)))
    (let ((to (rd 32 sp)))
      (set-reg a 7 (wrap 32 (+ sp 4)))
      (branch-to to))))
(defm68k rtr (:doc "RTR: the CCR, then the PC, from the stack")
  (let* ((sp (reg a 7)) (ccr (rd 16 sp)) (to (rd 32 (wrap 32 (+ sp 2)))))
    (set-reg a 7 (wrap 32 (+ sp 6)))
    (set-reg sr (logior (logand (reg sr) #xFF00) (logand ccr #x1F)))
    (branch-to to)))
(defm68k rtd.i (:doc "RTD #<displacement> (68010 and later): RTS, then SP + displacement")
  (let* ((disp (sext 16 (next-word))) (sp (reg a 7)) (to (rd 32 sp)))
    (set-reg a 7 (wrap 32 (+ sp 4 disp)))
    (branch-to to)))

(defm68k nop (:doc "NOP") nil)
;; PULSE (68060): asserts PST=$4 for one clock cycle; no programming-model state change
(defm68k pulse (:doc "PULSE (68060)") nil)
(defm68k illegal (:doc "ILLEGAL: vector 4") (raise :illegal))

;; BKPT #n (68010 and later): a breakpoint acknowledge cycle; a system
;; that answers it with no instruction (none is modelled) makes it an
;; illegal instruction [M68000PM] "BKPT"
(defm68k bkpt.i (:doc "BKPT #n") (raise :breakpoint))

;; STOP #<data>: SR loaded, then the processor waits for an interrupt
;; (or a trace: T set by the new SR traces the STOP) [M68000PM] "STOP"
(defm68k stop.i (:doc "STOP #<data> (privileged)")
  (supervisor-only
    (let ((v (next-word)))
      (mcall set-sr v)
      (setf (m68k-stop cpu) 1))))

;; LPSTOP #<data> (CPU32, 68060): STOP with the low-power mode; the power
;; mode is not state of the processor's programming model
(defm68k lpstop.i (:doc "LPSTOP #<data> (privileged)")
  (supervisor-only
    (let ((v (next-word)))
      (mcall set-sr v)
      (setf (m68k-stop cpu) 1))))

;; RESET: the RESET line asserted for the external devices; the processor's
;; own state is unchanged. The machine sees the count (m68k-resets)
(defm68k reset (:doc "RESET (privileged)")
  (supervisor-only
    (setf (m68k-resets cpu) (wrap 32 (+ (m68k-resets cpu) 1)))))

;; TAS <ea>: test the byte, then set its bit 7 (one indivisible cycle)
(defm68k tas.ea (:doc "TAS <ea>")
  (with-ea (loc ea 1)
    (let ((v (loc-read 8 loc)))
      (ccr-logic 8 v)
      (loc-write 8 loc (logior v #x80)))))

;;; ---- CALLM / RTM (68020), BGND (CPU32), HALT (68060) ------------------------------

;; CALLM #<data>,<ea> (68020) [MC68020UM] 9, [M68000PM] "CALLM":
;; reads the module descriptor at <ea> (header: OPT 31-29, TYPE 28-24,
;; ACCESS LEVEL 23-16; +4 entry word pointer; +8 module data pointer;
;; +12 module stack pointer for TYPE $01 stack switches), pushes a module
;; stack frame (20 bytes, or 24 bytes with caller SP on a privilege-level
;; stack switch), loads the module data pointer into the register named
;; by the entry word (bit 15 D/A, 14-12 reg), and jumps to entry + 2.
(defm68k callm.i.ea (:doc "CALLM #<data>,<ea> (68020)")
  (let ((argcnt (wrap 8 (next-word))))
    (with-ea (loc ea 4)
      (let* ((desc (ea-address loc))
             (hdr (rd 32 desc))
             (opt (bit-field hdr 29 3))
             (typ (bit-field hdr 24 5))
             (al (logand (bit-field hdr 16 8) #xE0)))
        (if (or (and (/= opt 0) (/= opt 4))
                (and (/= typ 0) (/= typ 1)))
            (raise :format-error)
            (let ((cur-al (logand (m68k-cal cpu) #xE0))
                  (has-851 (prop-case :mmu (:68851 t) (t nil))))
              (if (and (= typ 1)
                       (or (not has-851) (= (bit-at (m68k-ac cpu) 7) 0) (> al cur-al)))
                  (raise :format-error)
                  (let* ((entry-ptr (rd 32 (wrap 32 (+ desc 4))))
                         (data-ptr (rd 32 (wrap 32 (+ desc 8))))
                         (entry-word (rd 16 entry-ptr))
                         (da (bit-at entry-word 15))
                         (rn (bit-field entry-word 12 3))
                         (old-dp (if (= da 1) (reg a rn) (reg d rn)))
                         (old-sp (reg a 7))
                         (saved-ccr (logand (reg sr) #x1F))
                         (saved-pc (link-address))
                         (switch (and (= typ 1) (< al cur-al))))
                    (if switch
                        (let ((new-sp (rd 32 (wrap 32 (+ desc 12)))))
                          ;; OPT=100: copy argument bytes onto the new module stack above the frame
                          (when (= opt 4)
                            (setq new-sp (wrap 32 (- new-sp argcnt)))
                            (let ((i 0))
                              (declare (type (unsigned-byte 32) i))
                              (loop while (< i argcnt)
                                    do (wr 8 (wrap 32 (+ new-sp i)) (rd 8 (wrap 32 (+ old-sp i))))
                                       (setq i (+ i 1)))))
                          (let ((sp (wrap 32 (- new-sp 24))))
                            (wr 16 sp (logior (ash opt 13) (ash typ 8) cur-al))
                            (wr 16 (wrap 32 (+ sp 2)) saved-ccr)
                            (wr 16 (wrap 32 (+ sp 4)) argcnt)
                            (wr 16 (wrap 32 (+ sp 6)) 0)
                            (wr 32 (wrap 32 (+ sp 8)) desc)
                            (wr 32 (wrap 32 (+ sp 12)) saved-pc)
                            (wr 32 (wrap 32 (+ sp 16)) old-dp)
                            (wr 32 (wrap 32 (+ sp 20)) old-sp)
                            (set-reg a 7 sp)
                            (setf (m68k-val cpu) cur-al (m68k-cal cpu) al)))
                        (let ((sp (wrap 32 (- old-sp 20))))
                          (wr 16 sp (logior (ash opt 13) (ash typ 8) (if (= typ 1) cur-al 0)))
                          (wr 16 (wrap 32 (+ sp 2)) saved-ccr)
                          (wr 16 (wrap 32 (+ sp 4)) argcnt)
                          (wr 16 (wrap 32 (+ sp 6)) 0)
                          (wr 32 (wrap 32 (+ sp 8)) desc)
                          (wr 32 (wrap 32 (+ sp 12)) saved-pc)
                          (wr 32 (wrap 32 (+ sp 16)) old-dp)
                          (set-reg a 7 sp)))
                    (if (= da 1) (set-reg a rn data-ptr) (set-reg d rn data-ptr))
                    (branch-to (wrap 32 (+ entry-ptr 2)))))))))))

;; RTM Rn (68020) [MC68020UM] 9, [M68000PM] "RTM":
;; validates and pops the module stack frame, restores CCR, PC, Rn (the
;; saved module data pointer), and caller stack + argument count bytes.
(defm68k rtm.r (:doc "RTM Rn (68020)")
  (let* ((sp (reg a 7))
         (w0 (rd 16 sp))
         (w1 (rd 16 (wrap 32 (+ sp 2))))
         (w2 (rd 16 (wrap 32 (+ sp 4))))
         (opt (bit-field w0 13 3))
         (typ (bit-field w0 8 5))
         (saved-al (logand (bit-field w0 0 8) #xE0))
         (saved-ccr (logand w1 #x1F))
         (argcnt (bit-field w2 0 8)))
    (if (or (and (/= opt 0) (/= opt 4))
            (and (/= typ 0) (/= typ 1)))
        (raise :format-error)
        (let ((cur-al (logand (m68k-cal cpu) #xE0))
              (has-851 (prop-case :mmu (:68851 t) (t nil))))
          (if (and (= typ 1) (or (not has-851) (< saved-al cur-al)))
              (raise :format-error)
              (let* ((saved-pc (rd 32 (wrap 32 (+ sp 12))))
                     (saved-dp (rd 32 (wrap 32 (+ sp 16))))
                     (new-sp (if (and (= typ 1) (> saved-al cur-al))
                                 (let ((caller-sp (rd 32 (wrap 32 (+ sp 20)))))
                                   (setf (m68k-cal cpu) saved-al)
                                   (wrap 32 (+ caller-sp argcnt)))
                                 (wrap 32 (+ sp 20 argcnt)))))
                (set-reg a 7 new-sp)
                (if (= (bit-at ry 3) 1)
                    (set-reg a (wrap 3 ry) saved-dp)
                    (set-reg d (wrap 3 ry) saved-dp))
                (set-reg sr (logior (logand (reg sr) #xFF00) saved-ccr))
                (branch-to saved-pc)))))))

;; BGND (CPU32): enters background debug mode when BDM is enabled at reset,
;; else raises an illegal instruction exception (vector 4) [CPU32RM] "BGND";
;; no external BDM probe is modelled (same convention as BKPT above).
(defm68k bgnd (:doc "BGND (CPU32): illegal instruction when BDM is disabled")
  (raise :illegal))

;; HALT (68060, privileged): synchronizes the pipeline and enters the halted
;; state [MC68060UM] "HALT" (stop 2; registers and next PC preserved).
(defm68k halt (:doc "HALT (68060, privileged)")
  (supervisor-only (setf (m68k-stop cpu) 2)))

;;; ---- ABI relocation facts (src/core/reloc.lisp) ---------------------------

(defabi-relocs m68k-sysv
  :isa isa.m68k::m68000
  :ref "[M68000PM]; SVR4 m68k ELF relocations (R_68K_32=1)"
  :elf (:machine 4 :abs64 1 :jump-reloc t :call-reloc 1 :call-addend 0
        :addr-reloc 1 :addr-off 0 :addr-addend 0
        :addr-lo-pcrel nil :pad-byte 0 :nop-bytes ((#x4E #x71)))
  :entries
  ((:name :b16 :role :jump :insns (braw.rel)
    :ext16 t :pc-delta 2 :align 2 :live-patch nil
    :ref "[M68000PM] BRA.W")
   (:name :bcc16 :role :cond-branch :insns (beqw.rel bnew.rel bccw.rel)
    :ext16 t :pc-delta 2 :align 2 :live-patch nil
    :ref "[M68000PM] Bcc.W"))
  :emit
  (:own ("D0" "D1" "D7" "A0" "A1" "A2" "A3" "A4" "A6")
   :ip0 1 :ip1 0 :ip2 7 :jump-len 6 :insn-bytes 2 :insn-shift 16
   :mov ((movel.ea.ea :dr (logand dst 7) :dm (if (>= dst 8) 1 0)
                      :em (if (>= src 8) 1 0) :er (logand src 7)))
   :imm ((let ((w (ldb (byte 32 0) v)))
           (declare (type u32 w))
           (if (and (< r 8) (or (< w 128) (>= w #xFFFFFF80)))
               (moveq.i.d :dx r :my (ldb (byte 8 0) w))
               (progn
                 (movel.ea.ea :dr (logand r 7) :dm (if (>= r 8) 1 0) :em 7 :er 4)
                 (:ext32 w)))))
   :add ((if (>= dst 8)
             (progn (:mov dst a)
                    (addal.ea.a :ax (logand dst 7) :em (if (>= b 8) 1 0) :er (logand b 7)))
             (if (= dst b)
                 (addl.ea.d :dx dst :em (if (>= a 8) 1 0) :er (logand a 7))
                 (progn (:mov dst a)
                        (addl.ea.d :dx dst :em (if (>= b 8) 1 0) :er (logand b 7))))))
   :sub ((if (and (= dst b) (/= dst a))
             (let ((treg (cond ((and (/= dst 1) (/= a 1)) 1)
                               ((and (/= dst 7) (/= a 7)) 7)
                               (t 0))))
               (declare (type u8 treg))
               (:mov treg b)
               (:mov dst a)
               (subl.ea.d :dx dst :em 0 :er treg))
             (progn (:mov dst a)
                    (subl.ea.d :dx dst :em (if (>= b 8) 1 0) :er (logand b 7)))))
   :and ((if (= dst b)
             (andl.ea.d :dx dst :em 0 :er a)
             (progn (:mov dst a)
                    (andl.ea.d :dx dst :em 0 :er b))))
   :or  ((if (= dst b)
             (orl.ea.d :dx dst :em 0 :er a)
             (progn (:mov dst a)
                    (orl.ea.d :dx dst :em 0 :er b))))
   :shli ((let ((cnt (cond ((and (/= dst 1) (/= src 1)) 1)
                           ((and (/= dst 7) (/= src 7)) 7)
                           (t 0))))
            (declare (type u8 cnt))
            (:mov dst src)
            (moveq.i.d :dx cnt :my (logand n 31))
            (lsll.d.d :dx cnt :dy dst)))
   :shri ((let ((cnt (cond ((and (/= dst 1) (/= src 1)) 1)
                           ((and (/= dst 7) (/= src 7)) 7)
                           (t 0))))
            (declare (type u8 cnt))
            (:mov dst src)
            (moveq.i.d :dx cnt :my (logand n 31))
            (lsrl.d.d :dx cnt :dy dst)))
   :srai ((let ((cnt (cond ((and (/= dst 1) (/= src 1)) 1)
                           ((and (/= dst 7) (/= src 7)) 7)
                           (t 0))))
            (declare (type u8 cnt))
            (:mov dst src)
            (moveq.i.d :dx cnt :my (logand n 31))
            (asrl.d.d :dx cnt :dy dst)))
   :load-mem ((let ((areg (if (>= base 8) (logand base 7) 0)))
                (declare (type u8 areg))
                (unless (>= base 8)
                  (moveal.ea.a :ax 0 :em 0 :er base))
                (when (and (/= off 0) (>= off 32768))
                  (unless (= areg 0)
                    (moveal.ea.a :ax 0 :em 1 :er areg)
                    (setq areg 0))
                  (addal.ea.a :ax 0 :em 7 :er 4)
                  (:ext32 off)
                  (setq off 0))
                (let ((mode (if (= off 0) 2 5)))
                  (declare (type u8 mode))
                  (case size
                    (1 (moveq.i.d :dx r :my 0)
                       (moveb.ea.ea :dr r :dm 0 :em mode :er areg)
                       (when (= mode 5) (:ext16 off)))
                    (2 (moveq.i.d :dx r :my 0)
                       (movew.ea.ea :dr r :dm 0 :em mode :er areg)
                       (when (= mode 5) (:ext16 off)))
                    (t (movel.ea.ea :dr (logand r 7) :dm (if (>= r 8) 1 0) :em mode :er areg)
                       (when (= mode 5) (:ext16 off)))))))
   :store-mem ((let ((areg (if (>= base 8) (logand base 7) 0)))
                 (declare (type u8 areg))
                 (unless (>= base 8)
                   (moveal.ea.a :ax 0 :em 0 :er base))
                 (when (and (/= off 0) (>= off 32768))
                   (unless (= areg 0)
                     (moveal.ea.a :ax 0 :em 1 :er areg)
                     (setq areg 0))
                   (addal.ea.a :ax 0 :em 7 :er 4)
                   (:ext32 off)
                   (setq off 0))
                 (let ((mode (if (= off 0) 2 5)))
                   (declare (type u8 mode))
                   (case size
                     (1 (moveb.ea.ea :dr areg :dm mode :em 0 :er r)
                        (when (= mode 5) (:ext16 off)))
                     (2 (movew.ea.ea :dr areg :dm mode :em 0 :er r)
                        (when (= mode 5) (:ext16 off)))
                     (t (movel.ea.ea :dr areg :dm mode :em (if (>= r 8) 1 0) :er (logand r 7))
                        (when (= mode 5) (:ext16 off)))))))
   :add-sp ((addal.ea.a :ax 7 :em 7 :er 4)
            (:ext32 (wrap 32 delta)))
   :ret ((rts))
   :jump ((braw.rel)
          (:ext16 (ldb (byte 16 0) (wrap 64 (- d 2))))
          (:mark mark))
   :branch-eq ((cmpl.ea.d :dx a :em 0 :er b)
               (beqw.rel)
               (:ext16 0)
               (:mark mark))
   :branch-ne ((cmpl.ea.d :dx a :em 0 :er b)
               (bnew.rel)
               (:ext16 0)
               (:mark mark))
   :branch-geu ((cmpl.ea.d :dx a :em 0 :er b)
                (bccw.rel)
                (:ext16 0)
                (:mark mark))
   :branch-z ((tstl.ea :em 0 :er r)
              (if (= nz 1) (bnew.rel) (beqw.rel))
              (:ext16 0)
              (:mark mark))
   :call-aot ((jsr.ea :em 7 :er 1)
              (let ((p *rec-pos*))
                (declare (type u32 p))
                (:ext32 0)
                (:note addr kind p)))
   :addr-aot ((movel.ea.ea :dr (logand r 7) :dm (if (>= r 8) 1 0) :em 7 :er 4)
              (let ((p *rec-pos*))
                (declare (type u32 p))
                (:ext32 0)
                (:note sym 4 p)))
   :jump-aot ((jmp.ea :em 7 :er 1)
              (let ((p *rec-pos*))
                (declare (type u32 p))
                (:ext32 0)
                (:note pc kind p)))
   :jump-reg ((moveal.ea.a :ax 0 :em (if (>= r 8) 1 0) :er (logand r 7))
              (jmp.ea :em 2 :er 0))))
