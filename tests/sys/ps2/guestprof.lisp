;;;; guestprof.lisp - PS2 EE and IOP guest profiler tests (src/core/guestprof.lisp, src/sys/ps2/waits.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Small hand-assembled R5900 (EE) and R3000A (IOP) programs, no game and no BIOS:
;;;;   - EE: :ram-loop (stepped and wait-turn skipped, checking wait-turn credit and no double count),
;;;;         :timer-poll (T0_COUNT stepped and T0_MODE wait-turn skipped), :dev-poll (I_STAT and GS CSR),
;;;;         :timer-dev (T0_COUNT + I_STAT), :work (moving-address checksum + plain delay), :halted,
;;;;         and exact total == *EE-INSNS* - *KERN-SYSCALLS* on every run.
;;;;   - IOP: :ram-loop, :timer-poll (root counter 0), :dev-poll (quiet I_STAT and non-quiet unmodelled),
;;;;          :timer-dev (root counter 0 + I_STAT), :work (checksum + delay), :halted (with EE idle vs busy),
;;;;          and exact total == *IOP-INSNS* on every run.
;;;;   - Recompiled-incomplete report: when recompiled instructions ran, GUEST-PROF-REPORT says so plainly
;;;;     instead of printing misleading shares.

(in-package :sys.ps2)

(declaim (type (unsigned-byte 32) *gp-fails*))
(defparameter *gp-fails* 0)

(defun gp-expect (code ok)
  (declare (type (unsigned-byte 32) code) (type (unsigned-byte 8) ok))
  (when (= ok 0)
    (setq *gp-fails* (+ *gp-fails* 1))
    (host-write-string "FAIL code=") (host-write-udec code) (host-newline))
  nil)

(defun ee-prof-exec-total ()
  "sum of all non-halted instruction classes recorded for EE"
  (+ (guest-prof-insns ee :timer-poll)
     (guest-prof-insns ee :timer-dev)
     (guest-prof-insns ee :dev-poll)
     (guest-prof-insns ee :ram-loop)
     (guest-prof-insns ee :work)))

(defun iop-prof-exec-total ()
  "sum of all non-halted instruction classes recorded for IOP"
  (+ (guest-prof-insns iop :timer-poll)
     (guest-prof-insns iop :timer-dev)
     (guest-prof-insns iop :dev-poll)
     (guest-prof-insns iop :ram-loop)
     (guest-prof-insns iop :work)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *ee-cases*
    '(("ee-ram"
       (poll (lw 8 #x300 16) (beq 8 0 poll) (sll 0 0 0)))
      ("ee-t0-count"
       ((sw 0 0 17) (ori 8 0 #x81) (sw 8 #x10 17)
        poll (lw 8 0 17) (sltiu 8 8 400) (bne 8 0 poll) (sll 0 0 0)
        (sw 0 #x10 17)))
      ("ee-t0-mode"
       ((sw 0 0 17) (ori 8 0 1000) (sw 8 #x20 17) (ori 8 0 #xD81) (sw 8 #x10 17)
        poll (lw 8 #x10 17) (andi 8 8 #x400) (beq 8 0 poll) (sll 0 0 0)
        (sw 0 #x10 17)))
      ("ee-istat"
       ((ori 18 17 #xF000)
        poll (lw 8 0 18) (andi 8 8 4) (beq 8 0 poll) (sll 0 0 0)))
      ("ee-gs-csr"
       ((lui 18 #x1200) (ori 8 0 8) (sd 8 #x1000 18)
        poll (lw 8 #x1000 18) (andi 8 8 8) (beq 8 0 poll) (sll 0 0 0)))
      ("ee-timer-dev"
       ((sw 0 0 17) (ori 8 0 #x81) (sw 8 #x10 17) (ori 18 17 #xF000)
        poll (lw 9 0 17) (lw 8 0 18) (andi 8 8 4) (beq 8 0 poll) (sll 0 0 0)
        (sw 0 #x10 17)))
      ("ee-work"
       ((ori 9 16 #x400) (ori 10 16 #x600) (addiu 11 0 0)
        chk (lw 8 0 9) (addu 11 11 8) (addiu 9 9 4) (bne 9 10 chk) (sll 0 0 0)
        (ori 12 0 500)
        dly (addiu 12 12 -1) (bne 12 0 dly) (sll 0 0 0)))))

  (defparameter *iop-cases*
    '(("iop-ram"
       ((lui 8 #x8003)
        poll (lw 10 #x20 8) (sll 0 0 0) (beq 10 0 poll) (sll 0 0 0)))
      ("iop-timer"
       ((lui 9 #x1F80)
        poll (lw 10 #x1100 9) (sll 0 0 0) (sltiu 10 10 300) (bne 10 0 poll) (sll 0 0 0)
        (jr 31) (addiu 2 0 1)))
      ("iop-dev-quiet"
       ((lui 9 #x1F80)
        poll (lw 10 #x1070 9) (sll 0 0 0) (andi 10 10 8) (beq 10 0 poll) (sll 0 0 0)))
      ("iop-dev-nonquiet"
       ((lui 9 #x1F80)
        poll (lw 10 #x1450 9) (sll 0 0 0) (beq 10 0 poll) (sll 0 0 0)))
      ("iop-timer-dev"
       ((lui 9 #x1F80)
        poll (lw 11 #x1100 9) (lw 10 #x1070 9) (sll 0 0 0) (andi 10 10 8) (beq 10 0 poll) (sll 0 0 0)))
      ("iop-work"
       ((lui 8 #x8003) (ori 9 8 #x100) (ori 10 8 #x200) (addiu 11 0 0)
        chk (lw 12 0 9) (sll 0 0 0) (addu 11 11 12) (addiu 9 9 4) (bne 9 10 chk) (sll 0 0 0)
        (ori 13 0 80)
        dly (addiu 13 13 -1) (bne 13 0 dly) (sll 0 0 0)
        (jr 31) (addiu 2 0 2))))))

(defmacro put-ee-words (words org)
  `(progn ,@(loop for w in words for a from org by 4 collect `(ram-write32 ,a ,w))))

(defmacro put-ee-cases ()
  `(progn ,@(loop for (nil prog) in *ee-cases* for k from 0
                  for org = (+ #x110000 (* k #x1000))
                  collect `(put-ee-words
                             ,(isa.mips:mips-assemble
                               :r5900 (append '((lui 16 #x20) (lui 17 #x1000)) prog '((addiu 3 0 4) (syscall 0)))
                               org)
                             ,org))))

(defmacro put-iop-words (words org)
  `(progn ,@(loop for w in words for a from org by 4 collect `(ram-write32 (+ +iop-flat+ ,a) ,w))))

(defmacro put-iop-cases ()
  `(progn ,@(loop for (nil prog) in *iop-cases* for k from 0
                  for off = (+ #x20000 (* k #x1000))
                  for va = (+ #x80000000 off)
                  collect `(put-iop-words ,(isa.mips:mips-assemble :r3000a prog va) ,off))))

(defun ee-start (org skip)
  (declare (type (unsigned-byte 32) org) (type (unsigned-byte 8) skip))
  (stage-reset)
  (kern-boot org 0)
  (dotimes (i 32) (setf (aref (mips-gpr *ee*) i) 0 (aref (mips-gprhi *ee*) i) 0))
  (setf (mips-hi *ee*) 0 (mips-lo *ee*) 0 (mips-hi1 *ee*) 0 (mips-lo1 *ee*) 0 (mips-sa *ee*) 0
        (mips-retired *ee*) 0 (aref (mips-cop0 *ee*) 9) 0)
  (dotimes (i 256) (ram-write32 (+ #x200300 (* 4 i)) (+ i 1)))
  (ram-write32 #x200300 0)
  (isa.gs:gs-reset *gsm*)
  (dotimes (i 4) (setf (aref *tm-mode* i) 0 (aref *tm-comp* i) 0 (aref *tm-hold* i) 0
                       (aref *tm-base-cycle* i) 0 (aref *tm-base-count* i) 0))
  (setq *ee-cycles* 0 *ee-insns* 0 *ee-retired-mark* 0 *cop0-synced* 0
        *iop-lle-on* 0 *iop-idle* 1 *iop-cycles* 0 *iop-ee-mark* 0 *iop-insns* 0
        *intc-stat* 0 *intc-mask* 0 *run-stop* 0 *kern-exit* 0 *kern-syscalls* 0
        *vblanks* 0 *vblank-cycles* 150001 *vblank-len* 5000 *next-vblank* 40001
        *next-vblank-end* #xFFFFFFFFFFFFFFFF *vsync-flag* #x200300
        *idle-skip* skip *idle-skips* 0 *idle-insns* 0 *ee-waits* 0 *ee-whole* 0)
  (dotimes (k core::+wait-places+) (setf (aref core::*wait-place-pc* k) #xFFFFFFFF))
  (guest-prof-reset ee)
  (guest-prof-reset iop)
  nil)

(defun iop-start (va)
  (declare (type (unsigned-byte 32) va))
  (iop-cpu-reset)
  (dotimes (i 128) (ram-write32 (+ +iop-flat+ #x30000 (* 4 i)) (+ i 1)))
  (ram-write32 (+ +iop-flat+ #x30020) 0)
  (setq *iop-halt* 0 *iop-idle* 0 *iop-cycles* 0 *iop-insns* 0 *iop-io-unknown* 0
        *cur* 0 *in-irq* 0 *icnt-next* +rcnt-never+)
  ;; the clock starts again at 0, so the root counters' last cycle does too
  (dotimes (i 6)
    (setf (aref *icnt-event* i) +rcnt-never+ (aref (rcnt-last *icnt*) i) 0 (aref (rcnt-frac *icnt*) i) 0
          (aref (rcnt-count *icnt*) i) 0))
  (guest-prof-reset iop)
  (iop-call-guest va 0 0 #x80040000 +iop-cont-test+)
  nil)

(defun say-ee-line (tag)
  (declare (ignore tag))
  (guest-prof-flush ee)
  (host-write-string "  tot=") (host-write-udec (ee-prof-exec-total))
  (host-write-string " ee_insns=") (host-write-udec (- *ee-insns* *kern-syscalls*))
  (host-write-string " skip=") (host-write-udec *idle-insns*)
  (host-write-string " tmr=") (host-write-udec (guest-prof-insns ee :timer-poll))
  (host-write-string " td=") (host-write-udec (guest-prof-insns ee :timer-dev))
  (host-write-string " dev=") (host-write-udec (guest-prof-insns ee :dev-poll))
  (host-write-string " ram=") (host-write-udec (guest-prof-insns ee :ram-loop))
  (host-write-string " wrk=") (host-write-udec (guest-prof-insns ee :work))
  (host-write-string " smax=") (host-write-udec (guest-prof-stretch-max ee))
  (host-newline)
  nil)

(defun say-iop-line ()
  (guest-prof-flush iop)
  (host-write-string "  tot=") (host-write-udec (iop-prof-exec-total))
  (host-write-string " iop_insns=") (host-write-udec *iop-insns*)
  (host-write-string " tmr=") (host-write-udec (guest-prof-insns iop :timer-poll))
  (host-write-string " td=") (host-write-udec (guest-prof-insns iop :timer-dev))
  (host-write-string " dev=") (host-write-udec (guest-prof-insns iop :dev-poll))
  (host-write-string " ram=") (host-write-udec (guest-prof-insns iop :ram-loop))
  (host-write-string " wrk=") (host-write-udec (guest-prof-insns iop :work))
  (host-write-string " smax=") (host-write-udec (guest-prof-stretch-max iop))
  (host-newline)
  nil)

(define-entry main "main" ()
  (setq *kern-log* 0 *fmt-verbose* 0)
  (put-ee-cases)
  (put-iop-cases)

  ;; EE 1: :ram-loop stepped (*idle-skip* = 0)
  (let ((step-tot 0) (step-ram 0))
    (declare (type (unsigned-byte 64) step-tot step-ram))
    (ee-start #x110000 0)
    (ps2-run 30000 0 #xFFFFFFFFFFFFFFFF)
    (guest-prof-flush ee)
    (setq step-tot (ee-prof-exec-total) step-ram (guest-prof-insns ee :ram-loop))
    (host-write-string "ee-ram-step:") (say-ee-line 0)
    (gp-expect 101 (if (= step-tot (- *ee-insns* *kern-syscalls*)) 1 0))
    (gp-expect 102 (if (and (> step-ram 19000) (= *idle-insns* 0)) 1 0))
    (gp-expect 103 (if (= (+ (guest-prof-insns ee :timer-poll) (guest-prof-insns ee :timer-dev)
                             (guest-prof-insns ee :dev-poll)) 0) 1 0))
    (gp-expect 104 (if (> (guest-prof-stretch-max ee) 19000) 1 0))
    (gp-expect 105 (if (= (guest-prof-insns-quiet ee :ram-loop) step-ram) 1 0))

    ;; EE 2: :ram-loop wait-turn skipped (*idle-skip* = 1) — skipped turns counted, proving turn not doubled
    (ee-start #x110000 1)
    (ps2-run 30000 0 #xFFFFFFFFFFFFFFFF)
    (guest-prof-flush ee)
    (host-write-string "ee-ram-skip:") (say-ee-line 0)
    (gp-expect 111 (if (= (ee-prof-exec-total) (- *ee-insns* *kern-syscalls*)) 1 0))
    (gp-expect 112 (if (= (ee-prof-exec-total) step-tot) 1 0))
    (gp-expect 113 (if (> *idle-insns* 10000) 1 0))
    (gp-expect 114 (if (= (guest-prof-insns ee :ram-loop) step-ram) 1 0))
    (gp-expect 115 (if (> (guest-prof-stretch-max ee) 19000) 1 0))
    (guest-prof-report ee))

  ;; EE 3: :timer-poll via T0_COUNT (stepped; :until 0 breaks wait-turn)
  (ee-start #x111000 1)
  (ps2-run 30000 0 #xFFFFFFFFFFFFFFFF)
  (guest-prof-flush ee)
  (host-write-string "ee-t0-count:") (say-ee-line 0)
  (gp-expect 121 (if (= (ee-prof-exec-total) (- *ee-insns* *kern-syscalls*)) 1 0))
  (gp-expect 122 (if (and (> (guest-prof-insns ee :timer-poll) 6000) (= *idle-insns* 0)) 1 0))
  (gp-expect 123 (if (= (+ (guest-prof-insns ee :timer-dev) (guest-prof-insns ee :dev-poll)
                           (guest-prof-insns ee :ram-loop)) 0) 1 0))
  (gp-expect 124 (if (> (guest-prof-stretch-max ee) 6000) 1 0))

  ;; EE 4: :timer-poll via T0_MODE (wait-turn skipped!)
  (ee-start #x112000 1)
  (ps2-run 30000 0 #xFFFFFFFFFFFFFFFF)
  (guest-prof-flush ee)
  (host-write-string "ee-t0-mode:") (say-ee-line 0)
  (gp-expect 131 (if (= (ee-prof-exec-total) (- *ee-insns* *kern-syscalls*)) 1 0))
  (gp-expect 132 (if (and (> *idle-insns* 10000) (>= (guest-prof-insns ee :timer-poll) *idle-insns*)) 1 0))
  (gp-expect 133 (if (= (+ (guest-prof-insns ee :timer-dev) (guest-prof-insns ee :dev-poll)
                           (guest-prof-insns ee :ram-loop)) 0) 1 0))

  ;; EE 5: :dev-poll via I_STAT (quiet, wait-turn skipped!)
  (ee-start #x113000 1)
  (ps2-run 30000 0 #xFFFFFFFFFFFFFFFF)
  (guest-prof-flush ee)
  (host-write-string "ee-istat:") (say-ee-line 0)
  (gp-expect 141 (if (= (ee-prof-exec-total) (- *ee-insns* *kern-syscalls*)) 1 0))
  (gp-expect 142 (if (and (> *idle-insns* 15000) (>= (guest-prof-insns ee :dev-poll) *idle-insns*)) 1 0))
  (gp-expect 143 (if (= (+ (guest-prof-insns ee :timer-poll) (guest-prof-insns ee :timer-dev)
                           (guest-prof-insns ee :ram-loop)) 0) 1 0))
  (gp-expect 144 (if (> (guest-prof-stretch-max ee) 19000) 1 0))

  ;; EE 6: :dev-poll via GS CSR (quiet, wait-turn skipped!)
  (ee-start #x114000 1)
  (ps2-run 30000 0 #xFFFFFFFFFFFFFFFF)
  (guest-prof-flush ee)
  (host-write-string "ee-gs-csr:") (say-ee-line 0)
  (gp-expect 151 (if (= (ee-prof-exec-total) (- *ee-insns* *kern-syscalls*)) 1 0))
  (gp-expect 152 (if (and (> *idle-insns* 15000) (>= (guest-prof-insns ee :dev-poll) *idle-insns*)) 1 0))
  (gp-expect 153 (if (= (+ (guest-prof-insns ee :timer-poll) (guest-prof-insns ee :timer-dev)
                           (guest-prof-insns ee :ram-loop)) 0) 1 0))
  (gp-expect 154 (if (> (guest-prof-stretch-max ee) 19000) 1 0))

  ;; EE 7: :timer-dev via T0_COUNT + I_STAT
  (ee-start #x115000 1)
  (ps2-run 30000 0 #xFFFFFFFFFFFFFFFF)
  (guest-prof-flush ee)
  (host-write-string "ee-timer-dev:") (say-ee-line 0)
  (gp-expect 161 (if (= (ee-prof-exec-total) (- *ee-insns* *kern-syscalls*)) 1 0))
  (gp-expect 162 (if (> (guest-prof-insns ee :timer-dev) 19000) 1 0))
  (gp-expect 163 (if (= (+ (guest-prof-insns ee :timer-poll) (guest-prof-insns ee :dev-poll)
                           (guest-prof-insns ee :ram-loop)) 0) 1 0))
  (gp-expect 164 (if (> (guest-prof-stretch-max ee) 19000) 1 0))

  ;; EE 8: :work (moving-address checksum + plain delay loop; fetches must not trigger :ram-loop)
  (ee-start #x116000 1)
  (ps2-run 30000 0 #xFFFFFFFFFFFFFFFF)
  (guest-prof-flush ee)
  (host-write-string "ee-work:") (say-ee-line 0)
  (gp-expect 171 (if (= (ee-prof-exec-total) (- *ee-insns* *kern-syscalls*)) 1 0))
  (gp-expect 172 (if (= (guest-prof-insns ee :work) (- *ee-insns* *kern-syscalls*)) 1 0))
  (gp-expect 173 (if (= (guest-prof-stretch-max ee) 0) 1 0))

  ;; EE 9: :halted (idle EE with IOP quiet vs LLE-IOP busy)
  (ee-start #x110000 0)
  (setq *cur* 0 *in-irq* 0 *next-vblank* 2000 *iop-lle-on* 0)
  (ps2-run 0 1 #xFFFFFFFFFFFFFFFF)
  (guest-prof-flush ee)
  (host-write-string "ee-halted: h=") (host-write-udec (guest-prof-insns ee :halted))
  (host-write-string " q=") (host-write-udec (guest-prof-insns-quiet ee :halted))
  (host-write-string " smax=") (host-write-udec (guest-prof-stretch-max ee)) (host-newline)
  ;; 2000 cycles to the vertical blank and 5000 to its end, 2 cycles an instruction; the blank ends the first stretch
  (gp-expect 181 (if (= (guest-prof-insns ee :halted) 3500) 1 0))
  (gp-expect 182 (if (= (guest-prof-insns-quiet ee :halted) 3500) 1 0))
  (gp-expect 183 (if (= (guest-prof-stretch-max ee) 2500) 1 0))

  ;; IOP 1: :ram-loop
  (iop-start #x80020000)
  (iop-run 400)
  (guest-prof-flush iop)
  (host-write-string "iop-ram:") (say-iop-line)
  (gp-expect 201 (if (= (iop-prof-exec-total) *iop-insns*) 1 0))
  (gp-expect 202 (if (> (guest-prof-insns iop :ram-loop) 350) 1 0))
  (gp-expect 203 (if (= (+ (guest-prof-insns iop :timer-poll) (guest-prof-insns iop :timer-dev)
                           (guest-prof-insns iop :dev-poll)) 0) 1 0))
  (gp-expect 204 (if (> (guest-prof-stretch-max iop) 350) 1 0))

  ;; IOP 2: :timer-poll (root counter 0 at 1F801100h)
  (iop-start #x80021000)
  (iop-run 600)
  (guest-prof-flush iop)
  (host-write-string "iop-timer:") (say-iop-line)
  (gp-expect 211 (if (= (iop-prof-exec-total) *iop-insns*) 1 0))
  (gp-expect 212 (if (> (guest-prof-insns iop :timer-poll) 250) 1 0))
  (gp-expect 213 (if (= (+ (guest-prof-insns iop :timer-dev) (guest-prof-insns iop :dev-poll)
                           (guest-prof-insns iop :ram-loop)) 0) 1 0))
  (gp-expect 214 (if (> (guest-prof-stretch-max iop) 250) 1 0))
  (guest-prof-report iop)

  ;; IOP 3: :dev-poll (quiet I_STAT at 1F801070h)
  (iop-start #x80022000)
  (iop-run 400)
  (guest-prof-flush iop)
  (host-write-string "iop-dev-quiet:") (say-iop-line)
  (gp-expect 221 (if (= (iop-prof-exec-total) *iop-insns*) 1 0))
  (gp-expect 222 (if (> (guest-prof-insns iop :dev-poll) 350) 1 0))
  (gp-expect 223 (if (> (guest-prof-stretch-max iop) 350) 1 0))

  ;; IOP 4: :dev-poll (non-quiet unmodelled register at 1F801450h)
  (iop-start #x80023000)
  (iop-run 400)
  (guest-prof-flush iop)
  (host-write-string "iop-dev-nonquiet:") (say-iop-line)
  (gp-expect 231 (if (= (iop-prof-exec-total) *iop-insns*) 1 0))
  (gp-expect 232 (if (> (guest-prof-insns iop :dev-poll) 350) 1 0))
  (gp-expect 233 (if (= (guest-prof-stretch-max iop) 0) 1 0))

  ;; IOP 5: :timer-dev (root counter 0 + I_STAT)
  (iop-start #x80024000)
  (iop-run 400)
  (guest-prof-flush iop)
  (host-write-string "iop-timer-dev:") (say-iop-line)
  (gp-expect 241 (if (= (iop-prof-exec-total) *iop-insns*) 1 0))
  (gp-expect 242 (if (> (guest-prof-insns iop :timer-dev) 350) 1 0))
  (gp-expect 243 (if (= (+ (guest-prof-insns iop :timer-poll) (guest-prof-insns iop :dev-poll)
                           (guest-prof-insns iop :ram-loop)) 0) 1 0))
  (gp-expect 244 (if (> (guest-prof-stretch-max iop) 350) 1 0))

  ;; IOP 6: :work (moving-address checksum + plain delay loop)
  (iop-start #x80025000)
  (iop-run 1000)
  (guest-prof-flush iop)
  (host-write-string "iop-work:") (say-iop-line)
  (gp-expect 251 (if (= (iop-prof-exec-total) *iop-insns*) 1 0))
  (gp-expect 252 (if (= (guest-prof-insns iop :work) *iop-insns*) 1 0))
  (gp-expect 253 (if (= (guest-prof-stretch-max iop) 0) 1 0))

  ;; IOP 7: :halted (EE idle -> others_quiet; EE busy -> not quiet)
  (iop-start #x80020000)
  (setq *iop-idle* 1 *cur* 0 *in-irq* 0)
  (iop-run 250)
  (setq *cur* 1)
  (iop-run 100)
  (guest-prof-flush iop)
  (host-write-string "iop-halted: h=") (host-write-udec (guest-prof-insns iop :halted))
  (host-write-string " q=") (host-write-udec (guest-prof-insns-quiet iop :halted))
  (host-write-string " smax=") (host-write-udec (guest-prof-stretch-max iop)) (host-newline)
  (gp-expect 261 (if (= (guest-prof-insns iop :halted) 350) 1 0))
  (gp-expect 262 (if (= (guest-prof-insns-quiet iop :halted) 250) 1 0))
  (gp-expect 263 (if (= (guest-prof-stretch-max iop) 350) 1 0))

  ;; Recompiled-incomplete report notice
  (ee-start #x110000 0)
  (ps2-run 100 0 #xFFFFFFFFFFFFFFFF)
  (guest-prof-recompiled ee 4321)
  (gp-expect 301 (if (= (guest-prof-recompiled-insns ee) 4321) 1 0))
  (guest-prof-report ee)

  (host-write-string "fails ") (host-write-udec *gp-fails*) (host-newline)
  *gp-fails*)

#-ctil (main)
