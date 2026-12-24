;;;; m68k.lisp - shared 68000 recompiler glue for machines using the auto pair.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded automatically by src/rec/files.cmake for every machine naming
;;;; XSPE_MACHINE_REC m68k. Keeps the shared bus-cycle accounting, prefix-exit
;;;; run loop, Work RAM self-modifying-code invalidation, interrupt guard, and
;;;; summary in one place; each machine's src/rec/<machine>.lisp calls
;;;; DEFINE-REC-M68K-MACHINE with its address map and loop hooks.
;;;;
;;;; Does not redefine any shared src/rec/emit.lisp offset functions
;;;; (rec-gpr-off, rec-fpr-off, rec-pc-off, rec-npc-off): guest layout flows
;;;; solely through the rec context.

(in-package :rec)

(define-rec-auto-guest :m68k :x86)

(defun rec-irq-pending-p (cpu)
  "true when an interrupt will be taken before the next instruction (exec.lisp)"
  (declare (type isa.m68k::m68k cpu))
  (let ((lvl (isa.m68k::m68k-irq cpu))
        (ipl (ldb (byte 3 8) (isa.m68k::m68k-sr cpu))))
    (declare (type u8 lvl ipl))
    (and (> lvl 0) (or (> lvl ipl) (and (= lvl 7) (/= (isa.m68k::m68k-irqlast cpu) 7))))))

(defmacro define-rec-m68k-machine (&key step step-block peek16 cycles bus-clocks
                                        now next-event insns insn-limit
                                        machine rom-size rom-max extra-code-p
                                   &aux (w (or (cdr (assoc (string machine) *code-watches* :test #'string=))
                                               (error "define-rec-m68k-machine: ~S declares no code memory" machine)))
                                        (ram-base (getf w :base))
                                        (ram-end (+ ram-base (getf w :bytes))))
  "wire a 68000 machine with fixed bus-cycle cost to the shared recompiler; its Work RAM is what the package MACHINE
   declares with DEFINE-CODE-WATCH: code there runs recompiled at the views it names, interpreted at another mirror"
  `(progn
     (defun rec-code-p (pc)
       "true when PC is an even address in executable ROM or Work RAM with room for a full block"
       (declare (type u32 pc))
       (let ((a (logand pc #xFFFFFF))
             (margin (* 2 +rec-max-insns+)))
         (declare (type u32 a margin))
         (and (= (logand a 1) 0)
              (or (let ((span ,(if rom-max `(min ,rom-size ,rom-max) rom-size)))
                    (declare (type u32 span))
                    (and (> span margin) (< a (- span margin))))
                  ,@(loop for v in (getf w :views)
                          collect `(< (wrap 32 (- pc ,(logior v ram-base))) (- ,(getf w :bytes) margin)))
                  ,@(when extra-code-p (list extra-code-p))))))

     (defun rec-fetch (addr)
       "the 32-bit decoder word (w0 << 16 | w1) at 68000 address ADDR; marks
        WRAM code lines for self-modifying code invalidation"
       (declare (type u64 addr))
       (let ((a (logand addr #xFFFFFF)))
         (declare (type u32 a))
         (when (and (>= a ,ram-base) (< a ,ram-end))
           (,(find-symbol "CODE-MARK" machine) a))
         (logior (ash (,peek16 a) 16)
                 (,peek16 (logand (+ a 2) #xFFFFFF)))))

     (define-rec-prefix-run isa.m68k::m68k :step isa.m68k::m68000-step :stops ((isa.m68k::m68k-stop cpu))
       :cost ,bus-clocks :charge (,cycles (* n ,bus-clocks)))

     (define-rec-code-check ,machine isa.m68k::m68k)

     (defun ,step-block (cpu)
       "run a recompiled block at CPU's pc when possible, else one interpreted step"
       (declare (type isa.m68k::m68k cpu))
       (let* ((pc (isa.m68k::m68k-pc cpu))
              (a (logand pc #xFFFFFF)))
         (declare (type u32 pc a))
         (if (or (= *rec-enabled* 0)
                 (/= (isa.m68k::m68k-stop cpu) 0)
                 (/= (ldb (byte 1 15) (isa.m68k::m68k-sr cpu)) 0)  ; SR.T1 trace
                 (rec-irq-pending-p cpu)
                 (not (rec-code-p pc))
                 ;; Only enter a block when a plan takes the first instruction
                 (not (rec-native-p (logior (ash (,peek16 a) 16)
                                            (,peek16 (logand (+ a 2) #xFFFFFF))))))
             (,step cpu)
             (progn
               (rec-code-check)
               (let ((ran (if (and (/= ,insn-limit 0) (>= ,insns ,insn-limit))
                              0         ; the run's limit is reached
                              (rec-run-prefix cpu (rec-lookup pc) (if (> ,next-event ,now) (- ,next-event ,now) 0)
                                              (if (= ,insn-limit 0) 0 (- ,insn-limit ,insns))))))
                 (declare (type u32 ran))
                 (if (= ran 0)
                     (,step cpu)
                     (progn
                       (setq ,insns (wrap 64 (+ ,insns ran)))
                       (when (= (isa.m68k::m68k-stop cpu) 1)
                         (,cycles (max ,bus-clocks (- ,next-event ,now))))))))))
       nil)

     (defun rec-summary ()
       "the recompiler's counts, after the run's summary"
       (rec-say-blocks)
       (host-write-string ", code lines dropped ") (host-write-udec *rec-dropped*)
       (rec-say-runs ,insns))))
