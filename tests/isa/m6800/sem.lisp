;;;; sem.lisp - Motorola MC6800/MC6801/MC6803 instruction, addressing mode and interrupt tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.m6800)

(defparameter *fails* 0)
(defvar *cpu* (make-m6800))

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~4,'0X want ~4,'0X~%" name got want)))

(defun load-bytes (addr bytes)
  (let ((a addr))
    (dolist (b bytes)
      (mem-write 8 a b)
      (setq a (logand (+ a 1) #xFFFF)))))

(defun set-vec (vec addr)
  (mem-write 8 vec (ash addr -8))
  (mem-write 8 (+ vec 1) (logand addr #xFF)))

(defun clear-ram ()
  (dotimes (i #x2000) (mem-write 8 i 0)))

(defun run-tests ()
  (clear-ram)
  ;; 1. 8-bit ALU, ABA/SBA/CBA, DAA, TAB/TBA, TAP/TPA, shifts, 6801/6803 16-bit D/MUL/ABX
  (set-vec +vec-reset+ #x0400)
  (load-bytes #x0400
    (m6800-assemble
      '((lds :imm16 #x02FF)
        (ldaa :imm8 #x19)
        (ldab :imm8 #x28)
        (aba :inh)               ; 19h + 28h = 41h (H=1) -> DAA = 47h
        (daa :inh)
        (staa :dir #x10)         ; [0010] = 47h
        (tab :inh)               ; B = 47h
        (ldaa :imm8 #x50)
        (sba :inh)               ; A = 50h - 47h = 09h
        (staa :dir #x11)         ; [0011] = 09h
        (ldaa :imm8 #x0D)
        (ldab :imm8 #x07)
        (mul :inh)               ; D = 13 * 7 = 91 = 005Bh (C=0)
        (std :ext #x0100)        ; [0100..0101] = 005Bh
        (addd :imm16 #x00A5)     ; D = 0100h
        (asld :inh)              ; D = 0200h
        (lsrd :inh)              ; D = 0100h
        (subd :imm16 #x0001)     ; D = 00FFh
        (std :ext #x0102)        ; [0102..0103] = 00FFh
        ;; Unsigned indexed addressing (X + u8) and ABX
        (ldx :imm16 #x0100)
        (ldab :imm8 #x02)
        (abx :inh)               ; X = 0102h
        (ldaa :idx #x01)         ; A = [0103] = FFh
        (staa :idx #x02)         ; [0104] = FFh
        (inc :idx #x02)          ; [0104] = 00h (Z=1)
        (dec :idx #x02)          ; [0104] = FFh (N=1)
        (com :idx #x02)          ; [0104] = 00h (C=1)
        (ldaa :imm8 #x81)
        (asra :inh)              ; A = C0h, C = 1
        (rola :inh)              ; A = 81h, C = 1
        (staa :ext #x0105)
        ;; TSX / TXS / PSHA / PSHB / PSHX / PULX / PULB / PULA
        (ldaa :imm8 #xAA)
        (ldab :imm8 #x55)
        (psha :inh)              ; [02FF]=AA, SP=02FE
        (pshb :inh)              ; [02FE]=55, SP=02FD
        (tsx :inh)               ; X = SP + 1 = 02FEh
        (stx :ext #x0106)
        (pshx :inh)              ; [02FD]=FE, [02FC]=02, SP=02FB
        (ldx :imm16 #x0000)
        (pulx :inh)              ; X = 02FEh
        (pulb :inh)              ; B = 55h
        (pula :inh)              ; A = AAh
        (std :ext #x0108)        ; [0108..0109] = AA55h
        ;; BSR / JSR dir / JSR ext / RTS + CPX + branches
        (bsr :rel8 sub1)
        (jsr :ext sub2)
        (cpx :imm16 #x02FE)
        (beq :rel8 ok1)
        (ldaa :imm8 #xEE)
        (staa :ext #x010A)
        ok1
        (brn :rel8 fail1)        ; 6801/6803 BRN never branches
        (ldaa :imm8 #x77)
        (staa :ext #x010B)
        (bra :rel8 done1)
        fail1
        (ldaa :imm8 #x99)
        (staa :ext #x010B)
        sub1
        (ldaa :imm8 #x33)
        (staa :ext #x010C)
        (rts :inh)
        sub2
        (ldaa :imm8 #x44)
        (staa :ext #x010D)
        (rts :inh)
        done1
        (bra :rel8 done1))
      #x0400))

  (m6800-reset *cpu*)
  (m6800-run *cpu* 80)
  (chk "daa"   (mem-read 8 #x0010) #x47)
  (chk "sba"   (mem-read 8 #x0011) #x09)
  (chk "mul"   (m6800-rd16 #x0100) #x005B)
  (chk "d16"   (m6800-rd16 #x0102) #x00FF)
  (chk "com"   (mem-read 8 #x0104) #x00)
  (chk "asrrol" (mem-read 8 #x0105) #x81)
  (chk "tsx"   (m6800-rd16 #x0106) #x02FE)
  (chk "stack" (m6800-rd16 #x0108) #xAA55)
  (chk "cpx"   (mem-read 8 #x010A) #x00)
  (chk "brn"   (mem-read 8 #x010B) #x77)
  (chk "bsr"   (mem-read 8 #x010C) #x33)
  (chk "jsr"   (mem-read 8 #x010D) #x44)
  (chk "exc1"  (m6800-exc *cpu*)   0)

  ;; 2. SWI, WAI, IRQ, OCF (6803 timer vector) and NMI
  (clear-ram)
  (set-vec +vec-reset+ #x0600)
  (set-vec +vec-swi+   #x0700)
  (set-vec +vec-irq+   #x0720)
  (set-vec +vec-ocf+   #x0740)
  (set-vec +vec-nmi+   #x0760)
  (load-bytes #x0600
    (m6800-assemble
      '((lds :imm16 #x03FF)
        (cli :inh)
        (swi :inh)
        (wai :inh)
        (ldaa :imm8 #x5A)
        (staa :ext #x0120)
        loop2
        (bra :rel8 loop2))
      #x0600))
  (load-bytes #x0700 (m6800-assemble '((inc :ext #x0110) (rti :inh)) #x0700))
  (load-bytes #x0720 (m6800-assemble '((inc :ext #x0111) (rti :inh)) #x0720))
  (load-bytes #x0740 (m6800-assemble '((inc :ext #x0112) (rti :inh)) #x0740))
  (load-bytes #x0760 (m6800-assemble '((inc :ext #x0113) (rti :inh)) #x0760))

  (m6800-reset *cpu*)
  (m6800-run *cpu* 6) ; LDS, CLI, SWI -> handler -> RTI -> WAI
  (chk "swi" (mem-read 8 #x0110) 1)
  (chk "wai" (m6800-wai *cpu*) 1)
  ;; Wake from WAI with IRQ
  (setf (m6800-irq *cpu*) 1)
  (m6800-step *cpu*)
  (setf (m6800-irq *cpu*) 0)
  (m6800-run *cpu* 6) ; IRQ handler + RTI + LDAA #$5A + STAA $0120 + BRA
  (chk "irq" (mem-read 8 #x0111) 1)
  (chk "after-wai" (mem-read 8 #x0120) #x5A)
  ;; 6803 OCF interrupt
  (setf (m6800-ocf *cpu*) 1)
  (m6800-step *cpu*)
  (setf (m6800-ocf *cpu*) 0)
  (m6800-run *cpu* 2)
  (chk "ocf" (mem-read 8 #x0112) 1)
  ;; Edge-triggered NMI (fires even with SEI)
  (setf (m6800-cc *cpu*) (logior (m6800-cc *cpu*) +cc-i+))
  (setf (m6800-nmi *cpu*) 1)
  (m6800-step *cpu*)
  (m6800-run *cpu* 2)
  (chk "nmi1" (mem-read 8 #x0113) 1)
  ;; Still high -> should NOT re-trigger
  (m6800-run *cpu* 4)
  (chk "nmi2" (mem-read 8 #x0113) 1)
  (chk "exc2" (m6800-exc *cpu*) 0)

  ;; 3. TST indexed (6D) and extended (7D) take 6 cycles on MC6801/MC6803
  (clear-ram)
  (set-vec +vec-reset+ #x0800)
  (load-bytes #x0800 (list #x6D #x00 #x7D #x01 #x00)) ; TST 0,X; TST $0100
  (m6800-reset *cpu*)
  (let ((c0 (m6800-cycles *cpu*)))
    (m6800-step *cpu*)
    (chk "tst-idx-cyc" (- (m6800-cycles *cpu*) c0) 6))
  (let ((c1 (m6800-cycles *cpu*)))
    (m6800-step *cpu*)
    (chk "tst-ext-cyc" (- (m6800-cycles *cpu*) c1) 6))

  (format t "m6800-sem: ~D failures~%" *fails*)
  (if (= *fails* 0) (format t "PASS~%") (format t "FAIL~%")))

(run-tests)
