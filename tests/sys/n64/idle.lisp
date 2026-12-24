;;;; idle.lisp - an idle loop's turns counted at once end where running each one ends (src/sys/n64/loop.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Our own program in RDRAM (physical 1000h, run from kseg1): a branch at 1000h and the nop in its delay slot.
;;;; The machine runs it to an odd instruction limit twice: with *IDLE-SKIP* 1, the turns left of a batch counted
;;;; at once once two turns in a row came back to the branch, and with 0, each instruction run. Both runs must end
;;;; with the same instructions, pc, cycles, Count, instructions retired (which Random follows), time and frames.
;;;;   BEQ R0, R0, -1   a branch to itself: an idle loop, batches ended early with *IDLE-SKIP* 1 only
;;;;   JALR R1, R1      R1 the branch's own address: its first turn comes back to it and links R1 past the slot,
;;;;                    so its second jumps out: never two turns in a row, no batch ended early

(in-package :sys.n64)

(defun idle-run (skip word r1)
  "the branch WORD at A000_1000h, R1 its R1, run to 100001 instructions with *IDLE-SKIP* SKIP -> the machine's
   state after"
  (n64-power-on)
  (n64-reset)
  (mem-write 32 #x1000 word)
  (mem-write 32 #x1004 0)                                ; its delay slot: the nop (SLL R0, R0, 0)
  (mips-reset *cpu* #xA0001000)
  (setf (aref (mips-gpr *cpu*) 1) r1)
  (setq *frame-limit* 0 *insn-limit* 100001 *cpi* 1 *idle-skip* skip *idle-skips* 0 *idle-insns* 0)
  (n64-run)
  (list *insns* (mips-pc *cpu*) (mips-cycles *cpu*) (aref (mips-cop0 *cpu*) 9) (mips-retired *cpu*) *now* *frames*
        (aref (mips-gpr *cpu*) 1) *idle-skips* *idle-insns*))

(defun idle-case (name word r1)
  (let ((on (idle-run 1 word r1)) (off (idle-run 0 word r1)))
    (format t "~A: insns ~D ~D~%" name (first on) (first off))
    (format t "~A: the same pc, cycles, Count, retired, time, frames and R1: ~D~%"
            name (if (equal (subseq on 1 8) (subseq off 1 8)) 1 0))
    (format t "~A: batches ended early ~D ~D; instructions counted without running ~D ~D~%" name
            (if (> (nth 8 on) 0) 1 0) (if (> (nth 8 off) 0) 1 0) (if (> (nth 9 on) 0) 1 0) (if (> (nth 9 off) 0) 1 0))
    (unless (equal (subseq on 1 8) (subseq off 1 8))
      (format t "~A: with ~S, without ~S~%" name on off))))

(idle-case "beq" #x1000FFFF 0)                            ; BEQ R0, R0, -1
(idle-case "jalr" #x00200809 #xFFFFFFFFA0001000)          ; JALR R1, R1

;;; ---- RSP active in step while CPU idles (#3978) ----------------------------------------------
;;; Every case compares *IDLE-SKIP* 1 against 0 bit-for-bit across CPU, COP0 (including EPC and
;;; Cause.BD when an SP/DP interrupt fires in the delay slot), RSP, MI, DPC, DMEM and RDRAM.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun idle-rsp-word (name &rest fields)
    (apply #'isa-encode 'isa.mips::rsp (find-symbol (symbol-name name) :isa.mips) fields)))

(defun load-rsp-loop (iters &key dp-sync dma-addr (halt-break t) odd-pad read-dpc-clock)
  "load an RSP program into IMEM: loop ITERS times (4 insns/iter), optionally DMA DMEM[0..7] to
   DMA-ADDR, optionally submit a SYNC_FULL XBUS RDP list, optionally sample/clear DPC_CLOCK into
   DMEM[4] and DMEM[8], then BREAK (or spin forever)"
  (let ((idx 0))
    (flet ((emit (w) (mem-write 32 (+ +imem+ (* 4 idx)) w) (incf idx)))
      (when odd-pad (emit 0))
      (emit (idle-rsp-word 'addiu :rt 1 :rs 0 :imm 0))
      (emit (idle-rsp-word 'addiu :rt 2 :rs 0 :imm iters))
      (emit (idle-rsp-word 'addiu :rt 3 :rs 0 :imm 0))
      ;; loop at word 3: 4 instructions per iteration
      (emit (idle-rsp-word 'addu  :rd 3 :rs 3 :rt 1))
      (emit (idle-rsp-word 'addiu :rt 1 :rs 1 :imm 1))
      (emit (idle-rsp-word 'bne   :rs 1 :rt 2 :offset -3))
      (emit 0)
      (emit (idle-rsp-word 'sw    :rt 3 :rs 0 :imm 0))
      (when read-dpc-clock
        (emit (idle-rsp-word 'mfc0  :rt 11 :rd 12))            ; DPC_CLOCK after first loop
        (emit (idle-rsp-word 'sw    :rt 11 :rs 0 :imm 4))
        (emit (idle-rsp-word 'addiu :rt 11 :rs 0 :imm #x200))
        (emit (idle-rsp-word 'mtc0  :rt 11 :rd 11))            ; DPC_STATUS: clear clock counter
        (emit (idle-rsp-word 'addiu :rt 12 :rs 0 :imm 25))
        (emit (idle-rsp-word 'addiu :rt 12 :rs 12 :imm #xFFFF))
        (emit (idle-rsp-word 'bne   :rs 12 :rt 0 :offset -2))
        (emit 0)
        (emit (idle-rsp-word 'mfc0  :rt 11 :rd 12))            ; DPC_CLOCK after clear + second loop
        (emit (idle-rsp-word 'sw    :rt 11 :rs 0 :imm 8)))
      (when dma-addr
        (emit (idle-rsp-word 'mtc0  :rt 0 :rd 0))              ; SP_MEM_ADDR = 0
        (emit (idle-rsp-word 'lui   :rt 4 :imm (ash dma-addr -16)))
        (emit (idle-rsp-word 'ori   :rt 4 :rs 4 :imm (logand dma-addr #xFFFF)))
        (emit (idle-rsp-word 'mtc0  :rt 4 :rd 1))              ; SP_DRAM_ADDR = dma-addr
        (emit (idle-rsp-word 'addiu :rt 5 :rs 0 :imm 7))
        (emit (idle-rsp-word 'mtc0  :rt 5 :rd 3)))             ; SP_WR_LEN = 7 (8 bytes to RDRAM)
      (when dp-sync
        (emit (idle-rsp-word 'lui   :rt 6 :imm #x2900))        ; SYNC_FULL
        (emit (idle-rsp-word 'sw    :rt 6 :rs 0 :imm #x100))
        (emit (idle-rsp-word 'sw    :rt 0 :rs 0 :imm #x104))
        (emit (idle-rsp-word 'addiu :rt 7 :rs 0 :imm 2))
        (emit (idle-rsp-word 'mtc0  :rt 7 :rd 11))             ; DPC_STATUS: XBUS
        (emit (idle-rsp-word 'addiu :rt 8 :rs 0 :imm #x100))
        (emit (idle-rsp-word 'mtc0  :rt 8 :rd 8))              ; DPC_START = 100h
        (emit (idle-rsp-word 'addiu :rt 9 :rs 0 :imm #x108))
        (emit (idle-rsp-word 'mtc0  :rt 9 :rd 9))              ; DPC_END = 108h -> DP IRQ
        ;; continue running 40 more RSP instructions after raising DP IRQ
        (emit (idle-rsp-word 'addiu :rt 10 :rs 0 :imm 10))
        (emit (idle-rsp-word 'addiu :rt 10 :rs 10 :imm #xFFFF))
        (emit (idle-rsp-word 'bne   :rs 10 :rt 0 :offset -2))
        (emit 0))
      (if halt-break
          (emit (idle-rsp-word 'break))
          (progn
            (emit (idle-rsp-word 'beq :rs 0 :rt 0 :offset -1))
            (emit 0)))
      (emit 0))))

(defparameter *test-hle-target* 0)
(defparameter *test-hle-steps* 0)
(defparameter *test-hle-phase* 0)

(defun rsp-hle-booted (pc)
  (declare (type u32 pc) (ignore pc))
  (when (= *test-hle-target* 0) (return-from rsp-hle-booted 0))
  (setq *test-hle-steps* (+ *test-hle-steps* 1))
  (if (= *test-hle-steps* *test-hle-target*)
      (progn
        (setq *rsp-hle* 1 *test-hle-phase* 0)
        (rsp-hle-event)
        1)
      0))

(defun rsp-hle-finish ()
  (when (= *test-hle-target* 0) (return-from rsp-hle-finish nil))
  (if (= *test-hle-phase* 0)
      (progn (setq *test-hle-phase* 1) (sched-in ev-sp-task 1000))
      (progn
        (setq *sp-status* (logior *sp-status* sp-halt sp-broke)
              *rsp-hle* 0)
        (mi-raise +mi-sp+)))
  nil)

(defun rsp-idle-run (skip cpu-word r1 iters &key (cpi 1) (limit 5000) (sp-irq t) (cpu-ie t)
                                                 dp-sync dma-addr dma-word (halt-break t) odd-pad
                                                 read-dpc-clock (hle-steps 0) (rsp-turns 0))
  (setq sched:*sched-host* 0 *rsp-turns* rsp-turns
        *test-hle-target* hle-steps *test-hle-steps* 0 *test-hle-phase* 0)
  (n64-power-on)
  (n64-reset)
  (rsp-thread-start)
  ;; CPU idle loop at A000_1000h; simple exception handler at 8000_0180h (spins on self)
  (mem-write 32 #x1000 cpu-word)
  (mem-write 32 #x1004 0)
  (mem-write 32 #x1008 #x2401002A)                             ; ADDIU R1, R0, 42 (after JALR or DMA overwrite)
  (mem-write 32 #x100C #x1000FFFF)
  (mem-write 32 #x1010 0)
  (mem-write 32 #x0180 #x1000FFFF)                             ; exception handler: BEQ R0, R0, -1; NOP
  (mem-write 32 #x0184 0)
  (mem-write 64 #x200000 0)
  (mips-reset *cpu* #xA0001000)
  (setf (aref (mips-gpr *cpu*) 1) r1)
  ;; Enable IE + IM2 (MI interrupt) on COP0 Status when CPU-IE is true
  (when cpu-ie (setf (aref (mips-cop0 *cpu*) 12) #x00000401))
  (load-rsp-loop iters :dp-sync dp-sync :dma-addr dma-addr :halt-break halt-break :odd-pad odd-pad
                 :read-dpc-clock read-dpc-clock)
  (when dma-word
    (mem-write 32 +dmem+ dma-word)
    (mem-write 32 (+ +dmem+ 4) 0))
  (bus-write32 #x04080000 0 #xFFFFFFFF)                        ; SP_PC = 0
  (bus-write32 #x0430000C (if dp-sync #x802 #x002) #xFFFFFFFF) ; MI_MASK: SP (+ DP)
  (bus-write32 #x04040010 (if sp-irq #x101 #x001) #xFFFFFFFF)  ; SP_STATUS: unhalt (+ intr on BREAK)
  (when (> hle-steps 0) (setq *rsp-hle* 2))
  (setq *frame-limit* 0 *insn-limit* limit *cpi* cpi
        *idle-skip* skip *idle-skips* 0 *idle-insns* 0
        *rsp-idle-skips* 0 *rsp-idle-insns* 0)
  (n64-run)
  (list *insns* (mips-pc *cpu*) (mips-cycles *cpu*) (aref (mips-cop0 *cpu*) 9) (mips-retired *cpu*)
        (aref (mips-cop0 *cpu*) 13) (aref (mips-cop0 *cpu*) 14) *now* *frames*
        (aref (mips-gpr *cpu*) 1) *rsp-insns* *rsp-budget* *sp-status* *mi-intr* *dpc-status*
        (mem-read 32 +dmem+) (mem-read 32 (+ +dmem+ 4)) (mem-read 32 (+ +dmem+ 8))
        (mem-read 32 #x200000) *rsp-idle-skips* *rsp-idle-insns* *idle-skips*))

(defun rsp-idle-case (name cpu-word r1 iters &rest args)
  (let ((on  (apply #'rsp-idle-run 1 cpu-word r1 iters args))
        (off (apply #'rsp-idle-run 0 cpu-word r1 iters args)))
    (let ((same (equal (subseq on 0 19) (subseq off 0 19))))
      (format t "rsp ~A: same=~D rsp-skips=~D/~D rsp-idle-insns=~D/~D bd=~D~%"
              name (if same 1 0)
              (if (> (nth 19 on) 0) 1 0) (if (> (nth 19 off) 0) 1 0)
              (if (> (nth 20 on) 0) 1 0) (if (> (nth 20 off) 0) 1 0)
              (ldb (byte 1 31) (nth 5 on)))
      (unless same
        (error "rsp ~A mismatch:~%  on =~S~%  off=~S" name on off)))))

;; 1. BREAK + SP IRQ landing on even vs odd CPU cycle (even sets Cause.BD=0, odd sets Cause.BD=1)
(rsp-idle-case "break-even"   #x1000FFFF 0 100 :limit 2000)
(rsp-idle-case "break-odd"    #x1000FFFF 0 100 :limit 2000 :odd-pad t)
;; 2. Silent BREAK (no SP_INTR_BREAK): RSP halts and CPU keeps idling to limit
(rsp-idle-case "silent-halt"  #x1000FFFF 0 120 :limit 5000 :sp-irq nil)
;; 3. Mid-task DP interrupt (SYNC_FULL) while RSP continues running
(rsp-idle-case "dp-mid-task"  #x1000FFFF 0 80  :limit 2000 :dp-sync t :dma-addr #x200000)
;; 4. RSP runs longer than budget/VI events without halting
(rsp-idle-case "long-rsp"     #x1000FFFF 0 5000 :limit 5000 :halt-break nil :cpu-ie nil)
;; 5. RSP DMA overwrites CPU's own idle branch at #x1000 with NOP (0) on even and odd cycles
(rsp-idle-case "dma-selfmod-even" #x1000FFFF 0 51 :limit 2000 :dma-addr #x1000 :dma-word 0 :cpu-ie nil)
(rsp-idle-case "dma-selfmod-odd"  #x1000FFFF 0 51 :limit 2000 :dma-addr #x1000 :dma-word 0 :cpu-ie nil :odd-pad t)
;; 6. Non-idle JALR R1, R1 while RSP is active must NOT skip
(rsp-idle-case "jalr-rsp"     #x00200809 #xFFFFFFFFA0001000 100 :limit 2000 :cpu-ie nil)
;; 7. Multi-PClock CPI (cpi = 2) with mid-task DP IRQ + BREAK
(rsp-idle-case "cpi2-dp"      #x1000FFFF 0 80  :cpi 2 :limit 2000 :dp-sync t :dma-addr #x200000)
;; 8. DPC_CLOCK read and clear by RSP after a loop (#4193)
(rsp-idle-case "dpc-clock"    #x1000FFFF 0 100 :limit 2000 :read-dpc-clock t)
;; 9. Watched HLE boot takes task after 158 RSP steps; Count at finish IRQ must match (#4193). The RSP asks
;; only in a build with the graphics HLE (src/sys/n64/sp.lisp)
(build-case (:n64-gfx (rsp-idle-case "hle-boot"     #x1000FFFF 0 100 :limit 2500 :hle-steps 158)))
;; 10. RSP DMA overwrites branch at #x1000 during the confirming branch (step 3) and delay slot (step 4, cpi=16, #4193)
(rsp-idle-case "dma-confirm"      #x1000FFFF 0 4 :cpi 16 :limit 500 :dma-addr #x1000 :dma-word 0 :cpu-ie nil)
(rsp-idle-case "dma-confirm-slot" #x1000FFFF 0 6 :cpi 16 :limit 500 :dma-addr #x1000 :dma-word 0 :cpu-ie nil)
;; 11. RSP in turns (*rsp-turns* 1, #4091): idling CPU must not double-credit PClocks to RSP
(dolist (cpi '(1 2))
  (let ((on  (rsp-idle-run 1 #x1000FFFF 0 5000 :cpi cpi :limit 20001 :halt-break nil :cpu-ie nil :rsp-turns 1))
        (off (rsp-idle-run 0 #x1000FFFF 0 5000 :cpi cpi :limit 20001 :halt-break nil :cpu-ie nil :rsp-turns 1)))
    (let ((same (equal (subseq on 0 19) (subseq off 0 19))))
      (format t "rsp turns cpi=~D: same=~D rsp-insns=~D/~D idle-skips=~D/~D rsp-skips=~D/~D~%"
              cpi (if same 1 0) (nth 10 on) (nth 10 off)
              (if (> (nth 21 on) 0) 1 0) (if (> (nth 21 off) 0) 1 0)
              (if (> (nth 19 on) 0) 1 0) (if (> (nth 19 off) 0) 1 0))
      (unless same
        (error "rsp turns cpi=~D mismatch:~%  on =~S~%  off=~S" cpi on off)))))
