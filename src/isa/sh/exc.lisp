;;;; exc.lisp - SuperH exception processing: the vector table of level 1 and 2, EXPEVT/INTEVT and VBR offsets of level 3 and 4; interrupts; reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An instruction raises (state.lisp); the step (exec.lisp) calls
;;;; M-EXCEPTION with the code. Interrupts are the machine's: it sets
;;;; sh-irq (the level 1-15, 0 none) and sh-ivec (level 1, 2: the vector
;;;; number its interrupt controller gives; level 3, 4: the INTEVT code),
;;;; or sh-nmi to 1 for an NMI. The interrupt controllers themselves (the
;;;; SH7604's INTC, the SH7750's INTC and its IRL decoding) are the
;;;; machine's (README.md, "The boundary").
;;;;
;;;; Level 1 and 2 [SH1SH2PM] 5 *(unverified)*, [MAME] sh2.cpp: SR then PC
;;;; pushed on the R15 stack, the PC read from VBR + 4 * vector. The vectors:
;;;; 4 a general illegal instruction, 6 a slot illegal instruction, 9 a CPU
;;;; address error, 11 NMI, 32-63 TRAPA, 64-127 the interrupt controller's.
;;;; The PC pushed: a general illegal instruction's own address; for a slot
;;;; illegal instruction the branch's target (npc) [SH1SH2PM] *(unverified)*;
;;;; for TRAPA and an address error of a data access the next
;;;; instruction (npc); for an interrupt the instruction it comes before.
;;;; An interrupt sets SR.IMASK to its level (15 for NMI).
;;;;
;;;; Level 3 and 4 [SH3SM] 4, [SH4SM] 5 *(unverified)*, [MAME] sh4comn.cpp
;;;; (exception_codes, sh4_exception_process): SPC <- the PC, SSR <- SR,
;;;; SGR <- R15 (the SH-4), EXPEVT (INTEVT for an interrupt) <- the code,
;;;; SR.MD, RB and BL <- 1, PC <- VBR + #x100 (#x400 for a TLB miss, #x600
;;;; for an interrupt). SPC is the instruction's own address, or the
;;;; branch's when it is in a delay slot; for TRAPA the next instruction.
;;;; An address error or a TLB exception also writes TEA (the address);
;;;; a TLB exception PTEH.VPN (its page) too. The codes: TLB miss #x040 (read) #x060
;;;; (write), initial page write #x080, TLB protection #x0A0 #x0C0, address
;;;; error #x0E0 #x100, FPU #x120, TLB multiple hit #x140, TRAPA #x160,
;;;; illegal #x180, slot illegal #x1A0, NMI #x1C0, FPU disable #x800, slot
;;;; FPU disable #x820. A TLB multiple hit, and any exception while SR.BL
;;;; = 1, resets the CPU (a manual reset, EXPEVT #x020, PC #xA0000000).
;;;; LLE: that reset is in the LLE build only; the HLE build refuses it
;;;; (+refused-blocked+), as no commercial game makes it.

(in-package :isa.sh)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *sh-expevt*
    '((+exc-illegal+ #x180) (+exc-slot-illegal+ #x1A0) (+exc-addr-load+ #x0E0) (+exc-addr-store+ #x100)
      (+exc-addr-fetch+ #x0E0) (+exc-trapa+ #x160) (+exc-tlb-load+ #x040) (+exc-tlb-store+ #x060)
      (+exc-tlb-fetch+ #x040) (+exc-prot-load+ #x0A0) (+exc-prot-store+ #x0C0) (+exc-prot-fetch+ #x0A0)
      (+exc-initial-write+ #x080) (+exc-fpu-disable+ #x800) (+exc-slot-fpu-disable+ #x820)
      (+exc-fpu+ #x120) (+exc-tlb-multi+ #x140))
    "the EXPEVT code of each exception of level 3 and 4 (header)"))

(defmacro expevt-of (code)
  `(case ,code ,@(mapcar (lambda (e) `(,(symbol-value (first e)) ,(second e))) *sh-expevt*) (t 0)))

;; the vector of an exception on level 1 and 2 (header)
(defmacro vector-of (code)
  `(case ,code
     (,+exc-illegal+ 4) (,+exc-slot-illegal+ 6)
     ((,+exc-addr-load+ ,+exc-addr-store+ ,+exc-addr-fetch+) 9)
     (,+exc-trapa+ (ash (sh-tra cpu) -2))
     (t 4)))

;; level 1 and 2: push SR and PC, then the PC from vector VEC
(defmacro push-and-vector (pc vec)
  `(let* ((sp (reg r 15)) (s1 (wrap 32 (- sp 4))) (s2 (wrap 32 (- sp 8))))
     (wr 32 s1 (reg sr))
     (wr 32 s2 ,pc)
     (set-reg r 15 s2)
     (let ((h (rd 32 (wrap 32 (+ (reg vbr) (* 4 ,vec))))))
       (jump-to h))))

;; the next instruction is at H: the step's chain from there
(defmacro jump-to (h)
  `(let ((g ,h))
     (setf (sh-pc cpu) g (sh-npc cpu) (wrap 32 (+ g 2)) (sh-taken cpu) 0)))

;; level 3 and 4: the entry of an exception or interrupt (header)
(defmacro enter-34 (spc offset)
  `(progn
     (set-reg spc ,spc)
     (set-reg ssr (reg sr))
     (feature-case (:sgr (set-reg sgr (reg r 15))) (t nil))
     (mcall set-sr (logior (reg sr) #x70000000))
     (jump-to (wrap 32 (+ (reg vbr) ,offset)))))

;; the manual reset of an exception while BL = 1, or a TLB multiple hit
;; (EXPEVT #x140, TEA = faulting address): LLE only
(defmacro blocked-reset (code)
  `(build-case
    (:hle (setf (sh-refused cpu) +refused-blocked+ (sh-stop cpu) 3))
    (t (when (= ,code +exc-tlb-multi+) (setf (sh-tea cpu) (sh-faddr cpu)))
       (setf (sh-expevt cpu) (if (= ,code +exc-tlb-multi+) #x140 #x020))
       (mcall reset-core))))

(defshfn exception ((code (unsigned-byte 16)))
  (prop-case :level
    ((1 2)
     (let ((pc (cond ((= code +exc-illegal+) (sh-pc cpu))
                     ((= code +exc-addr-fetch+) (sh-pc cpu))
                     (t (sh-npc cpu)))))
       (push-and-vector pc (vector-of code))))
    (t
     (cond
       ((or (= (reg-field sr bl) 1) (= code +exc-tlb-multi+))
        (blocked-reset code))
       (t
        (let ((spc (cond ((= code +exc-trapa+) (sh-npc cpu))
                         ((= (sh-slot cpu) 1) (wrap 32 (- (sh-pc cpu) 2)))
                         (t (sh-pc cpu)))))
          (setf (sh-expevt cpu) (expevt-of code))
          (when (and (>= code +exc-addr-load+) (<= code +exc-initial-write+) (/= code +exc-trapa+))
            (setf (sh-tea cpu) (sh-faddr cpu)))
          (when (and (>= code +exc-tlb-load+) (<= code +exc-initial-write+))
            (setf (sh-pteh cpu) (logior (logand (sh-faddr cpu) #xFFFFFC00) (logand (sh-pteh cpu) #xFF))))
          (enter-34 spc (if (or (= code +exc-tlb-load+) (= code +exc-tlb-store+) (= code +exc-tlb-fetch+))
                            #x400 #x100)))))))
  0)

;; an interrupt the machine asserts, when the CPU accepts it (state.lisp, :interrupts);
;; -> 1 when one was taken
(defshfn (interrupt (unsigned-byte 8)) ()
  (let ((nmi (sh-nmi cpu)) (lvl (sh-irq cpu)))
    (if (interrupt-p)
        (progn
          (setf (sh-stop cpu) 0)
          (prop-case :level
            ((1 2)
             (let ((vec (if (= nmi 1) 11 (sh-ivec cpu))))
               (setf (sh-nmi cpu) 0)
               (push-and-vector (sh-pc cpu) vec)
               (set-reg-field sr imask (if (= nmi 1) 15 lvl))))
            (t
             (setf (sh-intevt cpu) (if (= nmi 1) #x1C0 (sh-ivec cpu)) (sh-nmi cpu) 0)
             (enter-34 (sh-pc cpu) #x600)))
          1)
        0)))

;; the processor's reset, level 3 and 4's core [SH4SM] 5.? "Reset"
;; *(unverified)*: SR MD RB BL 1, IMASK 15, FD 0; VBR 0; FPSCR #x00040001;
;; MMUCR and CCR 0; PC #xA0000000
(defshfn reset-core ()
  (mcall set-sr #x700000F0)
  (set-reg vbr 0)
  (set-reg fpscr #x00040001)
  (setf (sh-mmucr cpu) 0 (sh-ccr cpu) 0 (sh-stop cpu) 0 (sh-exc cpu) 0)
  (jump-to #xA0000000)
  0)

;; the power-on reset [SH1SH2PM] 5 *(unverified)*, [MAME] sh2.cpp
;; device_reset: level 1 and 2 read the PC from vector 0 and R15 from
;; vector 1, SR.IMASK 15, VBR 0; level 3 and 4 as RESET-CORE, EXPEVT 0
(defshfn reset ()
  (setf (sh-exc cpu) 0 (sh-stop cpu) 0 (sh-refused cpu) 0 (sh-slot cpu) 0)
  (prop-case :level
    ((1 2)
     (set-reg sr #xF0)
     (set-reg vbr 0)
     (let ((pc (rd 32 0)) (sp (rd 32 4)))
       (set-reg r 15 sp)
       (jump-to pc)))
    (t
     (setf (sh-expevt cpu) 0)
     (mcall reset-core)))
  0)
