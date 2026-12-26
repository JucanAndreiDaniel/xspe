;;;; guestprof.lisp - GameCube (Gekko) and Wii (Broadway) guest profiler tests (src/core/guestprof.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Small hand-assembled PowerPC programs in MEM1 (with the IPL's BATs via DOL-BOOT), no game and no IPL:
;;;;   - :ram-loop (stepped and wait-turn skipped, checking wait-turn credit, no double count, and exact
;;;;     total == *INSNS* on every run),
;;;;   - :ram-loop wrapped in an mfmsr/mtmsr critical section,
;;;;   - :timer-poll via MFTB (PPU-TIMEBASE) and via VI_VCT (0CC00202Ch),
;;;;   - :dev-poll quiet (PI_INTSR 0CC003000h) and non-quiet (DSP_MAIL_OUT_LO 0CC005006h, FIFO pop;
;;;;     DSP_CONTROL 0CC00500Ah while DSPInitCode bit 10 is set),
;;;;   - :timer-dev (MFTB + PI_INTSR),
;;;;   - :work (moving-address RAM checksum, MTSPR DEC write, and countdown delay loop),
;;;;   - Wii-only Hollywood cases when +GC-WII+ = 1 (HW_TIMER 0CD000010h, HW_IPC_PPCCTRL 0CD000004h,
;;;;     non-quiet HW_PPCIRQFLAG 0CD000030h with armed HW_ALARM),
;;;;   - :halted credit and recompiled-incomplete report notice.

(in-package :sys.gc)

(declaim (type u32 *gp-fails*))
(defparameter *gp-fails* 0)

(defun gp-expect (code ok)
  (declare (type u32 code) (type u8 ok))
  (when (= ok 0)
    (setq *gp-fails* (+ *gp-fails* 1))
    (host-write-string "FAIL code=") (host-write-udec code) (host-newline))
  nil)

(defun gc-prof-exec-total ()
  "sum of all non-halted instruction classes recorded for Gekko/Broadway"
  (+ (guest-prof-insns gekko :timer-poll)
     (guest-prof-insns gekko :timer-dev)
     (guest-prof-insns gekko :dev-poll)
     (guest-prof-insns gekko :ram-loop)
     (guest-prof-insns gekko :work)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *gp-asm-sizes* nil))

(defmacro def-gp-words (name program org)
  (let ((w (ppu-assemble program org)))
    (push (cons name (length w)) *gp-asm-sizes*)
    `(progn
       (declaim (type (simple-array (unsigned-byte 32) (,(length w))) ,name))
       (defparameter ,name (make-array ,(length w) :element-type '(unsigned-byte 32) :initial-contents ',w)))))

(defmacro load-gp-words (arr pa)
  (let ((n (cdr (assoc arr *gp-asm-sizes*))))
    `(dotimes (i ,n) (gc-write32 (+ ,pa (* 4 i)) (aref ,arr i)))))

;; Case 0: RAM-flag wait loop (MEM1 0x80002010)
(def-gp-words *gp-prog-ram*
  ((lis 4 #x8000) (ori 4 4 #x2010)
   poll (lwz 3 0 4) (cmpwi 3 0) (beq poll))
  #x80004000)

;; Case 1: RAM-flag wait loop wrapped in mfmsr / mtmsr (critical-section polling pattern)
(def-gp-words *gp-prog-msr-ram*
  ((lis 4 #x8000) (ori 4 4 #x2010)
   poll (mfmsr 5) (ori 6 5 #x0000) (mtmsr 6) (lwz 3 0 4) (mtmsr 5) (cmpwi 3 0) (beq poll))
  #x80004000)

;; Case 2: Time Base polling loop via mftb
(def-gp-words *gp-prog-mftb*
  (poll (mftb 3) (cmplwi 3 #x7FFF) (bne poll)
   (b poll))
  #x80004000)

;; Case 3: MMIO timer polling loop via VI_VCT (0xCC00202C)
(def-gp-words *gp-prog-vi-vct*
  ((lis 4 #xCC00) (ori 4 4 #x202C)
   poll (lhz 3 0 4) (cmpwi 3 #x7FFF) (bne poll)
   (b poll))
  #x80004000)

;; Case 4: Quiet MMIO status polling loop via PI_INTSR (0xCC003000)
(def-gp-words *gp-prog-pi-intsr*
  ((lis 4 #xCC00) (ori 4 4 #x3000)
   poll (lwz 3 0 4) (cmpwi 3 #x1234) (bne poll)
   (b poll))
  #x80004000)

;; Case 5: Non-quiet MMIO read loop via DSP_MAIL_OUT_LO (0xCC005006, pops FIFO on read)
(def-gp-words *gp-prog-dsp-mail*
  ((lis 4 #xCC00) (ori 4 4 #x5006)
   poll (lhz 3 0 4) (cmpwi 3 #x1234) (bne poll)
   (b poll))
  #x80004000)

;; Case 6: Combined timer + quiet device polling loop (mftb + PI_INTSR)
(def-gp-words *gp-prog-timer-dev*
  ((lis 4 #xCC00) (ori 4 4 #x3000)
   poll (mftb 5) (lwz 3 0 4) (cmpwi 3 #x1234) (bne poll)
   (b poll))
  #x80004000)

;; Case 7: Real work: moving-address RAM checksum, DEC write (mtspr 22), countdown delay, counter
(def-gp-words *gp-prog-work*
  ((lis 4 #x8000) (ori 4 4 #x2100)
   (lis 5 #x8000) (ori 5 5 #x2300)
   (li 6 0)
   chk (lwz 3 0 4) (add 6 6 3) (addi 4 4 4) (cmplw 4 5) (bne chk)
   (li 7 1000) (mtspr 22 7)
   (li 8 200)
   dly (addi 8 8 -1) (cmpwi 8 0) (bne dly)
   done (addi 9 9 1) (b done))
  #x80004000)

;; Case 8 (Wii): Hollywood HW_TIMER polling loop (0xCD000010)
(def-gp-words *gp-prog-hw-timer*
  ((lis 4 #xCD00) (ori 4 4 #x0010)
   poll (lwz 3 0 4) (cmpwi 3 #x7FFF) (bne poll)
   (b poll))
  #x80004000)

;; Case 9 (Wii): Hollywood HW_IPC_PPCCTRL quiet status polling loop (0xCD000004)
(def-gp-words *gp-prog-hw-ipc*
  ((lis 4 #xCD00) (ori 4 4 #x0004)
   poll (lwz 3 0 4) (cmpwi 3 #x1234) (bne poll)
   (b poll))
  #x80004000)

;; Case 10: Non-quiet MMIO read loop via DSP_CONTROL (0xCC00500A) while DSPInitCode (bit 10) is set
(def-gp-words *gp-prog-dspcr*
  ((lis 4 #xCC00) (ori 4 4 #x500A)
   poll (lhz 3 0 4) (cmpwi 3 #x1234) (bne poll)
   (b poll))
  #x80004000)

;; Case 11 (Wii): Non-quiet MMIO read loop via HW_PPCIRQFLAG (0xCD000030) with armed HW_ALARM
(def-gp-words *gp-prog-hw-irqflag*
  ((lis 4 #xCD00) (ori 4 4 #x0030)
   poll (lwz 3 0 4) (cmpwi 3 #x1234) (bne poll)
   (b poll))
  #x80004000)

(defun gp-run-case (which skip limit)
  (declare (type u8 which skip) (type u64 limit))
  (gc-reset)
  (gc-write32 #x2010 0)
  (dotimes (i 128) (gc-write32 (+ #x2100 (* 4 i)) (+ i 1)))
  (case which
    (0 (load-gp-words *gp-prog-ram* #x4000))
    (1 (load-gp-words *gp-prog-msr-ram* #x4000))
    (2 (load-gp-words *gp-prog-mftb* #x4000))
    (3 (load-gp-words *gp-prog-vi-vct* #x4000))
    (4 (load-gp-words *gp-prog-pi-intsr* #x4000))
    (5 (load-gp-words *gp-prog-dsp-mail* #x4000))
    (6 (load-gp-words *gp-prog-timer-dev* #x4000))
    (7 (load-gp-words *gp-prog-work* #x4000))
    (8 (load-gp-words *gp-prog-hw-timer* #x4000))
    (9 (load-gp-words *gp-prog-hw-ipc* #x4000))
    (10 (load-gp-words *gp-prog-dspcr* #x4000))
    (t (load-gp-words *gp-prog-hw-irqflag* #x4000)))
  (setq *dol-entry* #x80004000)
  (dol-boot)
  (when (= which 10) (gc-write16 #x0C00500A #x0005))
  (when (= which 11) (gc-write32 #x0D000014 10))
  (setq *fmt-verbose* 0 *cpi* 1 *frame-limit* 0 *insn-limit* limit *idle-skip* skip)
  (gc-run)
  (guest-prof-flush gekko)
  nil)

(defun say-gc-line ()
  (host-write-string "  tot=") (host-write-udec (gc-prof-exec-total))
  (host-write-string " insns=") (host-write-udec *insns*)
  (host-write-string " skip=") (host-write-udec *idle-insns*)
  (host-write-string " tmr=") (host-write-udec (guest-prof-insns gekko :timer-poll))
  (host-write-string " td=") (host-write-udec (guest-prof-insns gekko :timer-dev))
  (host-write-string " dev=") (host-write-udec (guest-prof-insns gekko :dev-poll))
  (host-write-string " ram=") (host-write-udec (guest-prof-insns gekko :ram-loop))
  (host-write-string " wrk=") (host-write-udec (guest-prof-insns gekko :work))
  (host-write-string " smax=") (host-write-udec (guest-prof-stretch-max gekko))
  (host-newline)
  nil)

(define-entry main "main" ()
  ;; 1: :ram-loop stepped (*idle-skip* = 0) and wait-turn skipped (*idle-skip* = 1)
  (let ((step-tot 0) (step-ram 0) (step-smax 0))
    (declare (type u64 step-tot step-ram step-smax))
    (gp-run-case 0 0 10000)
    (setq step-tot (gc-prof-exec-total)
          step-ram (guest-prof-insns gekko :ram-loop)
          step-smax (guest-prof-stretch-max gekko))
    (host-write-string "gc-ram-step:") (say-gc-line)
    (gp-expect 101 (if (= step-tot *insns*) 1 0))
    (gp-expect 102 (if (and (> step-ram 9900) (= *idle-insns* 0)) 1 0))
    (gp-expect 103 (if (= (+ (guest-prof-insns gekko :timer-poll) (guest-prof-insns gekko :timer-dev)
                             (guest-prof-insns gekko :dev-poll)) 0) 1 0))
    (gp-expect 104 (if (> step-smax 9900) 1 0))
    (gp-expect 105 (if (= (guest-prof-insns-quiet gekko :ram-loop) step-ram) 1 0))

    (gp-run-case 0 1 10000)
    (host-write-string "gc-ram-skip:") (say-gc-line)
    (gp-expect 111 (if (= (gc-prof-exec-total) *insns*) 1 0))
    (gp-expect 112 (if (= (gc-prof-exec-total) step-tot) 1 0))
    (gp-expect 113 (if (> *idle-insns* 5000) 1 0))
    (gp-expect 114 (if (= (guest-prof-insns gekko :ram-loop) step-ram) 1 0))
    (gp-expect 115 (if (= (guest-prof-stretch-max gekko) step-smax) 1 0))
    (guest-prof-report gekko))

  ;; 2: :ram-loop wrapped in mfmsr / mtmsr
  (gp-run-case 1 1 10000)
  (host-write-string "gc-msr-ram:") (say-gc-line)
  (gp-expect 121 (if (= (gc-prof-exec-total) *insns*) 1 0))
  (gp-expect 122 (if (> (guest-prof-insns gekko :ram-loop) 9900) 1 0))
  (gp-expect 123 (if (> (guest-prof-stretch-max gekko) 9900) 1 0))

  ;; 3: :timer-poll via mftb
  (gp-run-case 2 1 10000)
  (host-write-string "gc-mftb:") (say-gc-line)
  (gp-expect 131 (if (= (gc-prof-exec-total) *insns*) 1 0))
  (gp-expect 132 (if (and (> (guest-prof-insns gekko :timer-poll) 9900) (= *idle-insns* 0)) 1 0))
  (gp-expect 133 (if (> (guest-prof-stretch-max gekko) 9900) 1 0))

  ;; 4: :timer-poll via VI_VCT
  (gp-run-case 3 1 10000)
  (host-write-string "gc-vi-vct:") (say-gc-line)
  (gp-expect 141 (if (= (gc-prof-exec-total) *insns*) 1 0))
  (gp-expect 142 (if (and (> (guest-prof-insns gekko :timer-poll) 9900) (= *idle-insns* 0)) 1 0))
  (gp-expect 143 (if (> (guest-prof-stretch-max gekko) 9900) 1 0))

  ;; 5: :dev-poll quiet via PI_INTSR
  (gp-run-case 4 1 10000)
  (host-write-string "gc-pi-intsr:") (say-gc-line)
  (gp-expect 151 (if (= (gc-prof-exec-total) *insns*) 1 0))
  (gp-expect 152 (if (> (guest-prof-insns gekko :dev-poll) 9900) 1 0))
  (gp-expect 153 (if (> (guest-prof-stretch-max gekko) 9900) 1 0))

  ;; 6: :dev-poll non-quiet via DSP_MAIL_OUT_LO (FIFO pop; quiet stretch must stay 0)
  (gp-run-case 5 1 10000)
  (host-write-string "gc-dsp-mail-lo:") (say-gc-line)
  (gp-expect 161 (if (= (gc-prof-exec-total) *insns*) 1 0))
  (gp-expect 162 (if (> (guest-prof-insns gekko :dev-poll) 9900) 1 0))
  (gp-expect 163 (if (= (guest-prof-stretch-max gekko) 0) 1 0))

  ;; 6b: :dev-poll non-quiet via DSP_CONTROL while DSPInitCode (bit 10) is set
  (gp-run-case 10 1 1000)
  (host-write-string "gc-dspcr-init:") (say-gc-line)
  (gp-expect 164 (if (= (gc-prof-exec-total) *insns*) 1 0))
  (gp-expect 165 (if (> (guest-prof-insns gekko :dev-poll) 900) 1 0))
  (gp-expect 166 (if (= (guest-prof-stretch-max gekko) 0) 1 0))
  (gp-expect 167 (if (logbitp 10 *dspcr*) 1 0))

  ;; 7: :timer-dev via mftb + PI_INTSR
  (gp-run-case 6 1 10000)
  (host-write-string "gc-timer-dev:") (say-gc-line)
  (gp-expect 171 (if (= (gc-prof-exec-total) *insns*) 1 0))
  (gp-expect 172 (if (> (guest-prof-insns gekko :timer-dev) 9900) 1 0))
  (gp-expect 173 (if (> (guest-prof-stretch-max gekko) 9900) 1 0))

  ;; 8: :work (moving-address checksum + mtspr DEC + countdown delay)
  (gp-run-case 7 1 2000)
  (host-write-string "gc-work:") (say-gc-line)
  (gp-expect 181 (if (= (gc-prof-exec-total) *insns*) 1 0))
  (gp-expect 182 (if (= (guest-prof-insns gekko :work) *insns*) 1 0))
  (gp-expect 183 (if (= (guest-prof-stretch-max gekko) 0) 1 0))

  ;; 9: Wii Hollywood timer and quiet IPC control reads
  (when (= +gc-wii+ 1)
    (gp-run-case 8 1 10000)
    (host-write-string "wii-hw-timer:") (say-gc-line)
    (gp-expect 191 (if (= (gc-prof-exec-total) *insns*) 1 0))
    (gp-expect 192 (if (> (guest-prof-insns gekko :timer-poll) 9900) 1 0))
    (gp-expect 193 (if (> (guest-prof-stretch-max gekko) 9900) 1 0))

    (gp-run-case 9 1 10000)
    (host-write-string "wii-hw-ipc:") (say-gc-line)
    (gp-expect 194 (if (= (gc-prof-exec-total) *insns*) 1 0))
    (gp-expect 195 (if (> (guest-prof-insns gekko :dev-poll) 9900) 1 0))
    (gp-expect 196 (if (> (guest-prof-stretch-max gekko) 9900) 1 0))

    (gp-run-case 11 1 10000)
    (host-write-string "wii-hw-irqflag:") (say-gc-line)
    (gp-expect 197 (if (= (gc-prof-exec-total) *insns*) 1 0))
    (gp-expect 198 (if (> (guest-prof-insns gekko :dev-poll) 9900) 1 0))
    (gp-expect 199 (if (= (guest-prof-stretch-max gekko) 0) 1 0))
    (gp-expect 200 (if (/= (logand (gc-read32 #x0D000030) 1) 0) 1 0)))

  ;; 10: :halted accounting and stretch split across external change
  (guest-prof-reset gekko)
  (guest-prof-halt gekko 2500)
  (guest-prof-ext-change gekko)
  (guest-prof-halt gekko 1000)
  (guest-prof-flush gekko)
  (host-write-string "gc-halted: h=") (host-write-udec (guest-prof-insns gekko :halted))
  (host-write-string " q=") (host-write-udec (guest-prof-insns-quiet gekko :halted))
  (host-write-string " smax=") (host-write-udec (guest-prof-stretch-max gekko))
  (host-newline)
  (gp-expect 201 (if (= (guest-prof-insns gekko :halted) 3500) 1 0))
  (gp-expect 202 (if (= (guest-prof-insns-quiet gekko :halted) 3500) 1 0))
  (gp-expect 203 (if (= (guest-prof-stretch-max gekko) 2500) 1 0))

  ;; 11: Recompiled-incomplete report notice
  (guest-prof-reset gekko)
  (guest-prof-recompiled gekko 4321)
  (guest-prof-halt gekko 100)
  (gp-expect 211 (if (= (guest-prof-recompiled-insns gekko) 4321) 1 0))
  (guest-prof-report gekko)

  (host-write-string "fails ") (host-write-udec *gp-fails*) (host-newline)
  (if (= *gp-fails* 0) 0 1))
