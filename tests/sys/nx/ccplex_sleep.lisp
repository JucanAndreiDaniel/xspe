;;;; ccplex_sleep.lisp - tests of the CCPLEX quiet-step cache: skipped WFI steps, timer wake and instruction counts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.nx.ccplex)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defconstant +all+ #xFFFFFFFF)
(defconstant +gicd+ #x50041000)
(defconstant +gicc+ #x50042000)
(defconstant +sysctr+ #x700F0000)
(defconstant +tzram+ #x7C010000)
(defconstant +car+ #x60006000)
(defconstant +sb+ #x6000C000)
(defconstant +flow+ #x60007000)
(defconstant +pmc+ #x7000E400)

(defun r32 (pa) (soc-read32 pa))
(defun w32 (pa v) (soc-write32 pa v +all+))

(defun power-on-cores (parts)
  (dolist (p parts) (w32 (+ +pmc+ #x30) (logior #x100 p))))

(defun sleep-step (force)
  "one ccplex step; FORCE 1 bumps the SoC touch number to take the full path"
  (when (= force 1)
    (setq *soc-touch-gen* (wrap 64 (+ *soc-touch-gen* 1))))
  (ccplex-step)
  nil)

(defparameter *sleep-a64-calls* 0)

(defun sleep-orig-a64-step (cpu)
  (declare (type a64 cpu) (ignore cpu))
  nil)

(setf (fdefinition 'sleep-orig-a64-step) (fdefinition 'a64-step))
(setf (fdefinition 'a64-step)
      (lambda (cpu)
        (setq *sleep-a64-calls* (+ *sleep-a64-calls* 1))
        (sleep-orig-a64-step cpu)))

(defun setup-all-wfi ()
  "four cores released at a single WFI instruction in TZRAM"
  (soc-reset)
  (ccplex-reset)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (w32 +tzram+ #xD503207F)                    ; wfi
  (power-on-cores '(0 15 14 9 10 11))
  (w32 (+ +flow+ #x040) 1)                    ; FLOW_CTLR_RAM_REPAIR
  (w32 (+ +sb+ #x230) +tzram+)                ; SB_AA64_RESET_LOW
  (w32 (+ +sb+ #x234) 0)                      ; SB_AA64_RESET_HIGH
  (w32 (+ +car+ #x454) (logior #xF (ash #xF 16) (ash 1 29))))

(defun setup-timer-wfi ()
  "core 0 armed with CNTP tval 100, waiting in WFI; cores 1..3 held in reset"
  (soc-reset)
  (ccplex-reset)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (w32 +sysctr+ 1)
  (w32 (+ +gicd+ #x000) 1)
  (w32 (+ +gicc+ #x00) 1)
  (w32 (+ +gicc+ #x04) #xF0)
  (w32 (+ +gicd+ #x100) (ash 1 30))
  (let ((prog '(#xD2800020                    ; mov x0, #1   (ENABLE=1, IMASK=0)
                #xD2800C81                    ; mov x1, #100 (CNTP_TVAL)
                #xD51BE201                    ; msr cntp_tval_el0, x1
                #xD51BE220                    ; msr cntp_ctl_el0, x0
                #xD503207F                    ; wfi
                #xD503201F)))                 ; nop
    (loop for insn in prog
          for i from 0
          do (w32 (+ +tzram+ (* i 4)) insn)))
  (power-on-cores '(0 15 14))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior 1 (ash 1 16) (ash 1 29))))

(defun test-skip-wfi ()
  (setup-all-wfi)
  (ccplex-step)                               ; start all four and execute WFI
  (sleep-step 1)                              ; full WFI step stores the quiet cache
  (check "all four cores wait in WFI after setup"
         (loop for n below 4
               collect (list (a64-pc (aref *ccplex* n)) (a64-wait (aref *ccplex* n))
                             (aref *ccplex-insns* n)))
         '((#x7C010004 1 2) (#x7C010004 1 2) (#x7C010004 1 2) (#x7C010004 1 2)))
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "skipped WFI step calls no a64-step" *sleep-a64-calls* 0)
  (check "skipped WFI step raises the four waiting counts"
         (loop for n below 4 collect (aref *ccplex-insns* n))
         '(3 3 3 3))
  (setq *sleep-a64-calls* 0)
  (sleep-step 1)
  (check "forced full WFI step calls a64-step for all four cores"
         (list *sleep-a64-calls*
               (loop for n below 4 collect (aref *ccplex-insns* n)))
         (list 4 '(4 4 4 4))))

(defun timer-wake-run (force)
  "run the timer schedule with FORCE 0 (cache) or 1 (full steps); return observations plus stretch calls"
  (setup-timer-wfi)
  (dotimes (i 6) (sleep-step force))         ; arm the timer, enter WFI, store the cache
  (let ((step 6)
        (stretch1 0)
        (stretch2 0))
    (declare (type u32 step stretch1 stretch2))
    (setq *sleep-a64-calls* 0)
    (dotimes (i 3) (sleep-step force) (setq step (+ step 1)))
    (setq stretch1 *sleep-a64-calls*)
    (let ((w1 (a64-wait (aref *ccplex* 0))))
      (soc-advance 5)                         ; 96 ticks, below 100
      (sleep-step force)
      (setq step (+ step 1))
      (let ((w2 (a64-wait (aref *ccplex* 0)))
            (l2 (a64-timer-lines (aref *ccplex* 0))))
        (setq *sleep-a64-calls* 0)
        (dotimes (i 3) (sleep-step force) (setq step (+ step 1)))
        (setq stretch2 *sleep-a64-calls*)
        (let ((w3 (a64-wait (aref *ccplex* 0))))
          (soc-advance 5)                     ; 192 ticks, past 100
          (sleep-step force)
          (setq step (+ step 1))
          (list step (a64-wait (aref *ccplex* 0)) (a64-pc (aref *ccplex* 0))
                (gic-irq *gic* 0) (r32 (+ +gicc+ #x0C))
                w1 w2 w3 l2 stretch1 stretch2))))))

(defun test-timer-wake-after-skip ()
  (let ((nr (timer-wake-run 0))
        (fr (timer-wake-run 1)))
    (let ((nwake (list (nth 0 nr) (nth 1 nr) (nth 2 nr) (nth 3 nr) (nth 4 nr)
                       (nth 5 nr) (nth 6 nr) (nth 7 nr) (nth 8 nr)))
          (fwake (list (nth 0 fr) (nth 1 fr) (nth 2 fr) (nth 3 fr) (nth 4 fr)
                       (nth 5 fr) (nth 6 fr) (nth 7 fr) (nth 8 fr))))
      (check "timer deadline wakes core 0 at the same step as full steps" nwake fwake)
      (check "timer wake is core 0 CNTP PPI 30 at step 14"
             (list (nth 0 nr) (nth 1 nr) (nth 3 nr) (nth 4 nr) (nth 8 nr))
             '(14 0 1 30 0))
      (check "skipped no-write timer stretches call no a64-step"
             (list (nth 9 nr) (nth 10 nr)) '(0 0))
      (check "forced no-write timer stretches call a64-step each step"
             (list (nth 9 fr) (nth 10 fr)) '(3 3)))))

(defun sleep-insns-run (force)
  (setup-all-wfi)
  (dotimes (i 2) (sleep-step force))         ; start all four, execute WFI, store cache
  (setq *sleep-a64-calls* 0)
  (dotimes (i 5) (sleep-step force))
  (let ((mid (loop for n below 4 collect (aref *ccplex-insns* n)))
        (calls1 *sleep-a64-calls*))
    (setq *sleep-a64-calls* 0)
    (dotimes (i 5) (sleep-step force))
    (list mid (loop for n below 4 collect (aref *ccplex-insns* n))
          calls1 *sleep-a64-calls*)))

(defun test-insns-match-full-steps ()
  (let ((nr (sleep-insns-run 0))
        (fr (sleep-insns-run 1)))
    (check "instruction counts mid and after skipped stretch equal full steps"
           (list (nth 0 nr) (nth 1 nr))
           (list (nth 0 fr) (nth 1 fr)))
    (check "instruction counts are 7 mid-stretch and 12 after"
           (list (nth 0 nr) (nth 1 nr))
           '((7 7 7 7) (12 12 12 12)))
    (check "normal instruction stretch calls no a64-step"
           (list (nth 2 nr) (nth 3 nr)) '(0 0))
    (check "forced instruction stretch calls a64-step every core every step"
           (list (nth 2 fr) (nth 3 fr)) '(20 20))))

(defconstant +lic+ #x60004000)

(defun sleep-clear-events ()
  (dotimes (n 4)
    (setf (a64-event (aref *ccplex* n)) 0
          (a64-excl-on (aref *ccplex* n)) 0))
  nil)

(defun setup-one-wait (insn)
  "core 0 runs INSN then NOP from TZRAM and waits; cores 1..3 are held in reset"
  (soc-reset)
  (ccplex-reset)
  (sleep-clear-events)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (w32 +tzram+ insn)
  (w32 (+ +tzram+ 4) #xD503201F)
  (power-on-cores '(0 15 14))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior 1 (ash 1 16) (ash 1 29)))
  (ccplex-step)
  (ccplex-step))

(defun sleep-skip-check (label)
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check label *sleep-a64-calls* 0))

(defun setup-spi-wait (fiq)
  (soc-reset)
  (ccplex-reset)
  (sleep-clear-events)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (w32 +tzram+ #xD503207F)
  (w32 (+ +tzram+ 4) #xD503201F)
  (w32 (+ +gicd+ #x000) 1)
  (w32 (+ +gicc+ #x00) (if (= fiq 1) 9 1))
  (w32 (+ +gicc+ #x04) #xF0)
  (w32 (+ +gicd+ #x104) 4)                    ; enable SPI 34
  (w32 (+ +gicd+ #x820) (ash 1 16))           ; target CPU 0
  (power-on-cores '(0 15 14))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior 1 (ash 1 16) (ash 1 29)))
  (ccplex-step)
  (ccplex-step))

(defun spi-wake-run (fiq)
  (setup-spi-wait fiq)
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (let ((skip *sleep-a64-calls*)
        (c (aref *ccplex* 0)))
    (gic-spi *gic* 34 1)
    (let ((line (list (gic-irq-out *gic*) (gic-fiq-out *gic*))))
      (setq *sleep-a64-calls* 0)
      (ccplex-step)
      (list skip line *sleep-a64-calls* (a64-wait c) (a64-pc c)))))

(defun test-wake-spi-line ()
  (let ((irq (spi-wake-run 0))
        (fiq (spi-wake-run 1)))
    (check "SPI IRQ line wakes from skipped stretch in one full step"
           irq (list 0 (list 1 0) 1 0 (+ +tzram+ 8)))
    (check "SPI FIQ line wakes from skipped stretch in one full step"
           fiq (list 0 (list 0 1) 1 0 (+ +tzram+ 8)))))

(defun test-flow-write-release ()
  (soc-reset)
  (ccplex-reset)
  (sleep-clear-events)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (w32 +tzram+ #xD503207F)
  (w32 (+ +tzram+ 4) #xD503201F)
  (w32 (+ +flow+ #x014) #x80000000)           ; halt core 1, STOP_UNTIL_IRQ
  (power-on-cores '(0 15 14 9))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior 3 (ash 3 16) (ash 1 29))) ; release cores 0 and 1
  (ccplex-step)
  (ccplex-step)
  (sleep-skip-check "flow halted core: cache hit breaks on flow-controller write")
  (check "flow halted core 1 before release"
         (list (flow-cpu-halted-p 1) (aref *ccplex-insns* 1)) '(1 0))
  (w32 (+ +flow+ #x014) 0)                    ; clear halt mode
  (check "flow-controller write clears core 1 halt" (flow-cpu-halted-p 1) 0)
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (let ((c (aref *ccplex* 1)))
    (check "flow-controller write releases halted core in a full step"
           (list *sleep-a64-calls* (a64-wait c) (a64-pc c) (aref *ccplex-insns* 1))
           (list 2 1 (+ +tzram+ 4) 1))))

(defun test-flow-sync-touch ()
  (setup-one-wait #xD503207F)
  (w32 (+ +flow+ #x008) #x103)                ; CPU0 CSR: ENABLE, EVENT_ENABLE, WFI bitmap bit 0
  (let ((t0 *soc-touch-gen*))
    (ccplex-step)
    (check "flow-cpu-sync powergate raises the touch number"
           (if (> *soc-touch-gen* t0) 1 0) 1))
  (check "core 0 is powergated by flow-cpu-sync"
         (list (if (logbitp 0 *flow-cpu-pwrgated*) 1 0)
               (if (logbitp 0 *flow-cpu-halted*) 1 0))
         '(1 1))
  (let ((t0 *soc-touch-gen*))
    (let ((woken (flow-cpu-sync 0 1 0 0 1)))
      (check "flow-cpu-sync wake raises the touch number"
             (list woken (if (> *soc-touch-gen* t0) 1 0))
             '(1 1)))))

(defun setup-pmc-power-on ()
  (soc-reset)
  (ccplex-reset)
  (sleep-clear-events)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (w32 +tzram+ #xD503207F)
  (w32 (+ +tzram+ 4) #xD503201F)
  (power-on-cores '(0 15 14))                 ; core 1 partition CE1 stays off
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior 3 (ash 3 16) (ash 1 29)))
  (ccplex-step)
  (ccplex-step))

(defun test-pmc-power-on ()
  (setup-pmc-power-on)
  (sleep-skip-check "PMC power-on: core 1 partition is off in skipped stretch")
  (check "PMC_PWRGATE_STATUS has CE1 off"
         (ldb (byte 1 9) (r32 (+ +pmc+ #x38))) 0)
  (w32 (+ +pmc+ #x30) (logior #x100 9))       ; PWRGATE_TOGGLE START, CE1
  (check "PMC_PWRGATE_STATUS has CE1 on"
         (ldb (byte 1 9) (r32 (+ +pmc+ #x38))) 1)
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (let ((c (aref *ccplex* 1)))
    (check "PMC power-on starts core 1 in a full step"
           (list *sleep-a64-calls* (a64-wait c) (a64-pc c) (aref *ccplex-insns* 1))
           (list 2 1 (+ +tzram+ 4) 1))))

(defun test-lic-write ()
  (setup-one-wait #xD503207F)
  (sleep-skip-check "LIC write: skipped WFI stretch starts quiet")
  (check "LIC FIR is clear before the write" (r32 (+ +lic+ #x10)) 0)
  (w32 (+ +lic+ #x018) 1)                     ; LIC0 FIR_SET bit 0
  (check "LIC write sets FIR bit 0" (r32 (+ +lic+ #x10)) 1)
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (let ((c (aref *ccplex* 0)))
    (check "LIC write breaks the skipped stretch with a full step"
           (list *sleep-a64-calls* (a64-wait c) (a64-pc c))
           (list 1 1 (+ +tzram+ 4)))))

(defun test-wfe-events ()
  (setup-one-wait #xD503205F)
  (sleep-skip-check "WFE SEV: skipped WFE stretch starts quiet")
  (let ((c (aref *ccplex* 0)))
    (let ((t0 *soc-touch-gen*))
      (a64-send-event c)
      (check "SEV raises the touch number"
             (if (/= *soc-touch-gen* t0) 1 0) 1))
    (setq *sleep-a64-calls* 0)
    (ccplex-step)
    (check "SEV wakes WFE from skipped stretch"
           (list *sleep-a64-calls* (a64-wait c) (a64-pc c))
           (list 1 0 (+ +tzram+ 8))))
  (setup-one-wait #xD503205F)
  (sleep-skip-check "WFE memory event: skipped WFE stretch starts quiet")
  (let ((c (aref *ccplex* 0)))
    (setf (a64-excl-on c) 1 (a64-excl-addr c) #x40000000)
    (let ((t0 *soc-touch-gen*))
      (let ((old *soc-cpu*))
        (setq *soc-cpu* 1)
        (ccplex-snoop #x40000000)
        (setq *soc-cpu* old))
      (check "memory event raises the touch number"
             (if (/= *soc-touch-gen* t0) 1 0) 1))
    (check "memory event clears exclusive and sets event"
           (list (a64-excl-on c) (a64-event c)) '(0 1))
    (setq *sleep-a64-calls* 0)
    (ccplex-step)
    (check "memory event wakes WFE from skipped stretch"
           (list *sleep-a64-calls* (a64-wait c) (a64-pc c))
           (list 1 0 (+ +tzram+ 8))))
  (setup-one-wait #xD503205F)
  (sleep-skip-check "WFE event register: skipped WFE stretch starts quiet")
  (let ((c (aref *ccplex* 0)))
    (setf (a64-event c) 1)
    (setq *sleep-a64-calls* 0)
    (ccplex-step)
    (check "event register set wakes WFE from skipped stretch"
           (list *sleep-a64-calls* (a64-wait c) (a64-pc c))
           (list 1 0 (+ +tzram+ 8)))))

(defun test-direct-soc-us ()
  (setup-timer-wfi)
  (dotimes (i 6) (ccplex-step))
  (sleep-skip-check "direct *soc-us*: skipped timer WFI stretch starts quiet")
  (setq *soc-us* 10)                          ; 192 ticks, past CNTP tval 100
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (let ((c (aref *ccplex* 0)))
    (check "direct *soc-us* set wakes timer WFI from skipped stretch"
           (list *sleep-a64-calls* (gic-irq *gic* 0) (a64-wait c) (a64-pc c))
           (list 1 1 0 (+ +tzram+ 24)))))

(defun test-timer-gen-cache ()
  (setup-one-wait #xD503207F)
  (sleep-skip-check "timer generation: skipped WFI stretch starts quiet")
  (isa.a64::a64-timer-changed)
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "timer generation change breaks skipped stretch"
         (list *sleep-a64-calls* (a64-wait (aref *ccplex* 0)))
         (list 1 1)))

(defun test-ccplex-reset-forgets-cache ()
  (setup-one-wait #xD503207F)
  (sleep-skip-check "ccplex reset: skipped WFI stretch starts quiet")
  (ccplex-reset)
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "ccplex-reset forgets the cache"
         (list *sleep-a64-calls* (a64-wait (aref *ccplex* 0)))
         (list 1 1))
  (let ((t0 *soc-touch-gen*))
    (soc-reset)
    (check "soc-reset raises the touch number"
           (if (/= *soc-touch-gen* t0) 1 0) 1)))

(defun sleep-reg-hash (d)
  "FNV-1a digest of all DEV register words of device D"
  (let ((h #xCBF29CE484222325)
        (regs (dev-regs d)))
    (declare (type u64 h))
    (dotimes (i +dev-words+ h)
      (setq h (wrap 64 (* (logxor h (aref regs i)) #x100000001B3))))))

(defun sleep-trace-snapshot ()
  (list
    (loop for n below 4
          collect (let ((c (aref *ccplex* n)))
                    (list (a64-pc c) (a64-wait c) (aref *ccplex-insns* n))))
    (gic-irq-out *gic*)
    (gic-fiq-out *gic*)
    *flow-cpu-halted*
    *flow-cpu-pwrgated*
    (sleep-reg-hash *flow*)
    (sleep-reg-hash *pmc*)))

(defconstant +sleep-trace-steps+ 3000)

(defun setup-sleep-loop ()
  (soc-reset)
  (ccplex-reset)
  (sleep-clear-events)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (w32 (+ +tzram+ 0) #xD503207F)              ; wfi
  (w32 (+ +tzram+ 4) #x91000400)              ; add x0, x0, #1
  (w32 (+ +tzram+ 8) #xD503205F)              ; wfe
  (w32 (+ +tzram+ 12) #x91000400)             ; add x0, x0, #1
  (w32 (+ +tzram+ 16) #x17FFFFFC)             ; b -16
  (w32 (+ +gicd+ #x000) 1)
  (w32 (+ +gicd+ #x104) 4)                    ; enable SPI 34
  (w32 (+ +gicd+ #x820) (ash #xFF 16))        ; target all CPUs
  (dotimes (n 4)
    (setq *soc-cpu* n)
    (w32 (+ +gicc+ #x00) 1)
    (w32 (+ +gicc+ #x04) #xF0))
  (setq *soc-cpu* 0)
  (w32 (+ +flow+ #x008) #x103)                ; CPU0 WFI powergate and event enable
  (power-on-cores '(0 15 14 9 10 11))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior #xF (ash #xF 16) (ash 1 29)))
  (dotimes (i 4) (ccplex-step)))

(defun sleep-trace-stimulus (i)
  (let ((m (logand i 31)))
    (cond ((= m 0) (soc-advance 1))
          ((= m 4) (gic-spi *gic* 34 1))
          ((= m 6) (gic-spi *gic* 34 0))
          ((= m 10) (a64-send-event (aref *ccplex* 0)))
          ((= m 14) (w32 (+ +lic+ #x018) 1))
          ((= m 18) (setq *soc-us* (+ *soc-us* 1)))
          ((= m 22) (w32 (+ +flow+ #x040) 1))))
  nil)

(defun sleep-trace-run (force)
  (setup-sleep-loop)
  (setq *sleep-a64-calls* 0)
  (let ((trace (loop for i below +sleep-trace-steps+
                     do (sleep-trace-stimulus i)
                        (sleep-step force)
                     collect (sleep-trace-snapshot))))
    (list trace *sleep-a64-calls*)))

(defun sleep-trace-mismatch (a b)
  "index of the first differing snapshot, or 1000000 when both traces match"
  (let ((i 0))
    (declare (type u32 i))
    (loop
      (cond ((and (null a) (null b)) (return 1000000))
            ((or (null a) (null b)) (return i))
            ((not (equal (car a) (car b))) (return i))
            (t (setq a (cdr a) b (cdr b) i (+ i 1)))))))

(defun test-side-by-side ()
  (let* ((nr (sleep-trace-run 0))
         (fr (sleep-trace-run 1))
         (nt (nth 0 nr))
         (ft (nth 0 fr))
         (nc (nth 1 nr))
         (fc (nth 1 fr)))
    (check "normal and forced traces both run 3000 steps"
           (list (length nt) (length ft)) (list +sleep-trace-steps+ +sleep-trace-steps+))
    (check "3000-step side-by-side state matches forced full steps"
           (sleep-trace-mismatch nt ft) 1000000)
    (check "normal trace skips work that forced full steps do"
           (list (if (< nc fc) 1 0) (if (> nc 0) 1 0) (if (> fc 0) 1 0))
           '(1 1 1))))

(test-skip-wfi)
(test-timer-wake-after-skip)
(test-insns-match-full-steps)
(test-wake-spi-line)
(test-flow-write-release)
(test-flow-sync-touch)
(test-pmc-power-on)
(test-lic-write)
(test-wfe-events)
(test-direct-soc-us)
(test-timer-gen-cache)
(test-ccplex-reset-forgets-cache)
(test-side-by-side)
(setf (fdefinition 'a64-step) (fdefinition 'sleep-orig-a64-step))
(format t "nx_ccplex_sleep: all passed~%")
