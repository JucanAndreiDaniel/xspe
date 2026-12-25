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

(defconstant +sleep-shared+ #x80200000)

(defun sleep-load-program (prog)
  "write PROG, a list of 32-bit A64 words, at TZRAM"
  (loop for insn in prog
        for i from 0
        do (w32 (+ +tzram+ (* i 4)) insn))
  nil)

(defun sleep-setup-multi (prog parts car)
  "reset, stage PROG at TZRAM, power PARTS and release CAR reset bits"
  (soc-reset)
  (ccplex-reset)
  (sleep-clear-events)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (sleep-load-program prog)
  (power-on-cores parts)
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior car (ash car 16) (ash 1 29))))

(defparameter *sleep-prog-loop*
  '(#xD53800A0 #x12000401 #x35000061 #x91000442 #x17FFFFFF #xD503207F #x14000000))

(defparameter *sleep-prog-sgi*
  '(#xD53800A0 #x12000401 #x35000161 #xD2800062 #xF1000442 #x54FFFFE1
    #xD2820001 #xF2AA0081 #xD28000A2 #xF2A00042 #xB90F0022 #x91000463
    #x17FFFFFF #xD503207F #x14000000))

(defparameter *sleep-prog-sev*
  '(#xD53800A0 #x12000401 #x350000E1 #xD2800062 #xF1000442 #x54FFFFE1
    #xD503209F #x91000463 #x17FFFFFF #xD503205F #x14000000))

(defparameter *sleep-prog-mem*
  '(#xD53800A0 #x12000401 #x35000121 #xD2800062 #xF1000442 #x54FFFFE1
    #xD2B00400 #x52800022 #xB9000002 #x91000463 #x17FFFFFF #x7100043F
    #x54000060 #xD503207F #x14000000 #xD2B00400 #x885F7C02 #xD503205F
    #x14000000))

(defparameter *sleep-prog-flow*
  '(#xD53800A0 #x12000401 #x35000121 #xD2800062 #xF1000442 #x54FFFFE1
    #xD28E0001 #xF2AC0001 #xB900143F #x91000463 #x17FFFFFF #xD503207F
    #x14000000))

(defparameter *sleep-prog-pmc*
  '(#xD53800A0 #x12000401 #x35000141 #xD2800062 #xF1000442 #x54FFFFE1
    #xD29C8001 #xF2AE0001 #xD2802122 #xB9003022 #x91000463 #x17FFFFFF
    #xD503207F #x14000000))

(defparameter *sleep-prog-timer*
  '(#xD53800A0 #x12000401 #x35000061 #x91000463 #x17FFFFFF #xD2800020
    #xD2800C81 #xD51BE201 #xD51BE220 #xD503207F #x14000000))

(defparameter *sleep-prog-split*
  '(#xD53800A0 #x12000401 #x35000061 #x91000442 #x17FFFFFF #xD503207F
    #x91000442 #xD503205F #x91000442 #x17FFFFFC))

(defun test-awake-skips-sleepers ()
  (sleep-setup-multi *sleep-prog-loop* '(0 15 14 9 10 11) #xF)
  ;; SPI 34 targets core 1 only
  (w32 (+ +gicd+ #x000) 1)
  (w32 (+ +gicd+ #x104) 4)
  (w32 (+ +gicd+ #x820) (ash 2 16))
  (setq *soc-cpu* 1)
  (w32 (+ +gicc+ #x04) #xF0)
  (w32 (+ +gicc+ #x00) 1)
  (setq *soc-cpu* 0)
  (dotimes (i 10) (ccplex-step))
  (let ((touch *soc-touch-gen*))
    (setq *sleep-a64-calls* 0)
    (dotimes (i 10) (ccplex-step))
    (check "awake core loop calls a64-step once per step while three sleepers skip"
           *sleep-a64-calls* 10)
    (check "awake core loop counts all four cores every step"
           (loop for n below 4 collect (aref *ccplex-insns* n))
           '(20 20 20 20))
    (check "three sleeping cores stay in WFI while core 0 runs"
           (loop for n below 4
                 collect (list (a64-wait (aref *ccplex* n))
                               (a64-pc (aref *ccplex* n))))
           (list (list 0 (+ +tzram+ #x10)) (list 1 (+ +tzram+ #x18))
                 (list 1 (+ +tzram+ #x18)) (list 1 (+ +tzram+ #x18))))
    (check "plain awake loop leaves the touch number unchanged"
           (if (= *soc-touch-gen* touch) 1 0) 1)
    (let ((t0 *soc-touch-gen*))
      (gic-spi *gic* 34 1)
      (setq *sleep-a64-calls* 0)
      (ccplex-step)
      (check "SPI to core 1 wakes only core 1 from the skipped sleepers"
             (list *sleep-a64-calls*
                   (a64-wait (aref *ccplex* 1)) (a64-pc (aref *ccplex* 1))
                   (a64-wait (aref *ccplex* 2)) (a64-pc (aref *ccplex* 2))
                   (a64-wait (aref *ccplex* 3)) (a64-pc (aref *ccplex* 3))
                   (if (= *soc-touch-gen* t0) 1 0))
             (list 2 0 (+ +tzram+ #x18) 1 (+ +tzram+ #x18)
                   1 (+ +tzram+ #x18) 1)))))

(defun test-sgi-wake-from-awake-core ()
  (sleep-setup-multi *sleep-prog-sgi* '(0 15 14 9 10 11) #xF)
  (w32 (+ +gicd+ #x000) 1)
  (setq *soc-cpu* 1)
  (w32 (+ +gicd+ #x100) (ash 1 5))
  (w32 (+ +gicc+ #x04) #xF0)
  (w32 (+ +gicc+ #x00) 1)
  (setq *soc-cpu* 0)
  (dotimes (i 8) (ccplex-step))
  (setq *sleep-a64-calls* 0)
  (dotimes (i 6) (ccplex-step))
  (check "SGI delay stretch skips the three sleeping cores"
         (list *sleep-a64-calls*
               (loop for n from 1 to 3 collect (aref *ccplex-insns* n)))
         (list 6 '(14 14 14)))
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "awake core wakes core 1 by SGI from the skipped stretch"
         (list *sleep-a64-calls* (a64-wait (aref *ccplex* 1))
               (a64-pc (aref *ccplex* 1)) (a64-wait (aref *ccplex* 2))
               (a64-pc (aref *ccplex* 2)) (gic-irq *gic* 1))
         (list 4 0 (+ +tzram+ #x38) 1 (+ +tzram+ #x38) 1)))

(defun test-sev-wake-from-awake-core ()
  (sleep-setup-multi *sleep-prog-sev* '(0 15 14 9 10 11) #xF)
  (dotimes (i 8) (ccplex-step))
  (setq *sleep-a64-calls* 0)
  (dotimes (i 2) (ccplex-step))
  (check "SEV delay stretch skips the three sleeping cores"
         (list *sleep-a64-calls* (loop for n from 1 to 3 collect (a64-wait (aref *ccplex* n))))
         (list 2 '(2 2 2)))
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "awake core wakes three WFE cores by SEV"
         (list *sleep-a64-calls*
               (loop for n from 1 to 3
                     collect (list (a64-wait (aref *ccplex* n))
                                   (a64-pc (aref *ccplex* n))
                                   (a64-event (aref *ccplex* n)))))
         (list 4 '((0 #x7C010028 0) (0 #x7C010028 0) (0 #x7C010028 0)))))

(defun test-memory-watch-wake-from-awake-core ()
  (sleep-setup-multi *sleep-prog-mem* '(0 15 14 9 10 11) #xF)
  (dotimes (i 10) (ccplex-step))
  (setq *sleep-a64-calls* 0)
  (dotimes (i 2) (ccplex-step))
  (check "memory-watch stretch skips sleeping cores with core 1 armed"
         (list *sleep-a64-calls* (a64-wait (aref *ccplex* 1))
               (a64-excl-on (aref *ccplex* 1))
               (a64-wait (aref *ccplex* 2)))
         (list 2 2 1 1))
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "awake core store wakes the watching WFE core and clears its exclusive"
         (list *sleep-a64-calls* (r32 +sleep-shared+)
               (a64-wait (aref *ccplex* 1)) (a64-pc (aref *ccplex* 1))
               (a64-excl-on (aref *ccplex* 1)) (a64-event (aref *ccplex* 1))
               (a64-wait (aref *ccplex* 2)))
         (list 4 1 0 (+ +tzram+ #x48) 0 0 1)))

(defun test-flow-write-wake-from-awake-core ()
  (sleep-setup-multi *sleep-prog-flow* '(0 15 14 9) #x3)
  (w32 (+ +flow+ #x014) #x80000000)
  (dotimes (i 8) (ccplex-step))
  (setq *sleep-a64-calls* 0)
  (dotimes (i 4) (ccplex-step))
  (check "flow-halted core 1 skips during the awake core delay"
         (list *sleep-a64-calls* (flow-cpu-halted-p 1) (aref *ccplex-insns* 1))
         (list 4 1 0))
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "awake core flow-controller write releases core 1"
         (list *sleep-a64-calls* (flow-cpu-halted-p 1)
               (a64-wait (aref *ccplex* 1)) (a64-pc (aref *ccplex* 1))
               (aref *ccplex-insns* 1))
         (list 2 0 0 (+ +tzram+ 4) 1)))

(defun test-pmc-write-wake-from-awake-core ()
  (sleep-setup-multi *sleep-prog-pmc* '(0 15 14) #x3)
  (check "PMC CE1 is off before the awake core writes" (ldb (byte 1 9) (r32 (+ +pmc+ #x38))) 0)
  (dotimes (i 8) (ccplex-step))
  (setq *sleep-a64-calls* 0)
  (dotimes (i 5) (ccplex-step))
  (check "power-gated core 1 skips during the awake core delay"
         (list *sleep-a64-calls* (aref *ccplex-insns* 1))
         (list 5 0))
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "awake core PMC write powers on and starts core 1"
         (list *sleep-a64-calls* (ldb (byte 1 9) (r32 (+ +pmc+ #x38)))
               (a64-wait (aref *ccplex* 1)) (a64-pc (aref *ccplex* 1))
               (aref *ccplex-insns* 1))
         (list 2 1 0 (+ +tzram+ 4) 1)))

(defun test-sleeping-core-timer-while-awake-core-works ()
  (sleep-setup-multi *sleep-prog-timer* '(0 15 14 9) #x3)
  (w32 +sysctr+ 1)
  (w32 (+ +gicd+ #x000) 1)
  (setq *soc-cpu* 1)
  (w32 (+ +gicd+ #x100) (ash 1 30))
  (w32 (+ +gicc+ #x04) #xF0)
  (w32 (+ +gicc+ #x00) 1)
  (setq *soc-cpu* 0)
  (dotimes (i 14) (ccplex-step))
  (setq *sleep-a64-calls* 0)
  (dotimes (i 3) (ccplex-step))
  (check "armed sleeping core skips while core 0 runs plain code"
         (list *sleep-a64-calls* (a64-wait (aref *ccplex* 1))
               (aref *ccplex-insns* 1) (gic-irq *gic* 1))
         (list 3 1 17 0))
  (soc-advance 6)
  (setq *sleep-a64-calls* 0)
  (ccplex-step)
  (check "sleeping core timer expiry wakes core 1 while core 0 works"
         (list *sleep-a64-calls* (a64-wait (aref *ccplex* 1))
               (a64-pc (aref *ccplex* 1)) (aref *ccplex-insns* 1)
               (gic-irq *gic* 1))
         (list 2 0 (+ +tzram+ #x28) 18 1)))

(defun test-cache-only-while-quiet ()
  (setup-one-wait #xD503207F)
  (check "quiet core cache is valid after a full quiet turn"
         (logand *ccplex-core-valid* 1) 1)
  (setf (a64-wait (aref *ccplex* 0)) 0)
  (setq *ccplex-cache-valid* 0 *sleep-a64-calls* 0)
  (ccplex-step)
  (check "core that is no longer quiet is not skipped"
         (list *sleep-a64-calls* (a64-pc (aref *ccplex* 0)))
         (list 1 (+ +tzram+ 8)))
  (soc-reset)
  (ccplex-reset)
  (sleep-clear-events)
  (setq *soc-cpu* 0 *soc-ns* 0)
  (w32 +tzram+ #xD503207F)
  (w32 (+ +tzram+ 4) #xD503201F)
  (power-on-cores '(0 15 14))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior 1 (ash 1 16) (ash 1 29)))
  (ccplex-step)
  (check "awake core entering WFI is not cached"
         (list (logand *ccplex-core-valid* 1) (a64-wait (aref *ccplex* 0)))
         (list 0 1))
  (setup-spi-wait 0)
  (gic-spi *gic* 34 1)
  (ccplex-step)
  (check "quiet core woken in a full turn is not cached"
         (list (logand *ccplex-core-valid* 1) (a64-wait (aref *ccplex* 0)))
         (list 0 0)))

(defun masked-wfe-run (force)
  "core 0 with interrupt 34 pending and PSTATE.I set: each WFE ends at once, and the next is met in the same turn"
  (setup-spi-wait 0)
  (loop for insn in '(#xD503205F              ; wfe
                      #xD503205F              ; wfe
                      #xD503205F              ; wfe
                      #x91000400              ; add x0, x0, #1
                      #x17FFFFFC)             ; b the first
        for i from 0 do (w32 (+ +tzram+ (* i 4)) insn))
  (let ((c (aref *ccplex* 0)))
    (setf (a64-pc c) +tzram+ (a64-wait c) 0 (a64-event c) 0 (aref (a64-x c) 0) 0
          (isa.a64::a64-pstate c) (logior (isa.a64::a64-pstate c) #x80))
    (gic-spi *gic* 34 1)
    (loop repeat 24 do (sleep-step force)
          collect (list (a64-pc c) (a64-wait c) (aref (a64-x c) 0) (aref *ccplex-insns* 0) (gic-irq *gic* 0)))))

(defun test-masked-wfe-goes-on ()
  (let ((nt (masked-wfe-run 0)))
    (check "WFE after WFE with a masked interrupt pending: as full steps" nt (masked-wfe-run 1))
    (check "the masked interrupt pends and the core goes round" (list (nth 4 (nth 23 nt)) (> (nth 2 (nth 23 nt)) 3)) '(1 t))))

(defconstant +sleep-step3-steps+ 2000)

(defun sleep-step3-snapshot ()
  (list
    (loop for n below 4
          collect (let ((c (aref *ccplex* n)))
                    (list (a64-pc c) (a64-wait c) (aref *ccplex-insns* n)
                          (aref (a64-x c) 0) (aref (a64-x c) 1) (aref (a64-x c) 2)
                          (a64-event c) (a64-irq c) (a64-fiq c) (a64-excl-on c))))
    (gic-irq-out *gic*)
    (gic-fiq-out *gic*)
    *flow-cpu-halted*
    *flow-cpu-pwrgated*
    (sleep-reg-hash *flow*)
    (sleep-reg-hash *pmc*)
    *soc-us*))

(defun sleep-step3-setup ()
  (sleep-setup-multi *sleep-prog-split* '(0 15 14 9 10 11) #xF)
  (dotimes (n 4)
    (dotimes (i 32) (setf (aref (a64-x (aref *ccplex* n)) i) 0)))
  (w32 (+ +gicd+ #x000) 1)
  (w32 (+ +gicd+ #x104) 4)
  (w32 (+ +gicd+ #x820) (ash #xFF 16))
  (dotimes (n 4)
    (setq *soc-cpu* n)
    (w32 (+ +gicc+ #x04) #xF0)
    (w32 (+ +gicc+ #x00) 1))
  (setq *soc-cpu* 0))

(defun sleep-step3-stimulus (i)
  (let ((m (logand i 63)))
    (cond ((= m 0) (soc-advance 1))
          ((= m 8) (gic-spi *gic* 34 1))
          ((= m 12) (gic-spi *gic* 34 0))
          ((= m 20) (a64-send-event (aref *ccplex* 0)))
          ((= m 28) (w32 (+ +lic+ #x018) 1))
          ((= m 36) (setq *soc-us* (+ *soc-us* 1)))
          ((= m 44) (w32 (+ +flow+ #x040) 1))))
  nil)

(defun sleep-step3-run (force)
  (sleep-step3-setup)
  (setq *sleep-a64-calls* 0)
  (let ((trace (loop for i below +sleep-step3-steps+
                     do (sleep-step3-stimulus i)
                        (sleep-step force)
                     collect (sleep-step3-snapshot))))
    (list trace *sleep-a64-calls*)))

(defun test-step3-side-by-side ()
  (let* ((nr (sleep-step3-run 0))
         (fr (sleep-step3-run 1))
         (nt (nth 0 nr))
         (ft (nth 0 fr))
         (nc (nth 1 nr))
         (fc (nth 1 fr)))
    (check "step 3 normal and forced traces both run 2000 steps"
           (list (length nt) (length ft))
           (list +sleep-step3-steps+ +sleep-step3-steps+))
    (check "step 3 2000-step all-core side-by-side state matches forced full steps"
           (sleep-trace-mismatch nt ft) 1000000)
    (check "step 3 normal trace with an awake core skips sleeping turns"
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
(test-awake-skips-sleepers)
(test-sgi-wake-from-awake-core)
(test-sev-wake-from-awake-core)
(test-memory-watch-wake-from-awake-core)
(test-flow-write-wake-from-awake-core)
(test-pmc-write-wake-from-awake-core)
(test-sleeping-core-timer-while-awake-core-works)
(test-cache-only-while-quiet)
(test-masked-wfe-goes-on)
(test-step3-side-by-side)
(setf (fdefinition 'a64-step) (fdefinition 'sleep-orig-a64-step))
(format t "nx_ccplex_sleep: all passed~%")
