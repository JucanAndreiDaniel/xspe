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

(test-skip-wfi)
(test-timer-wake-after-skip)
(test-insns-match-full-steps)
(setf (fdefinition 'a64-step) (fdefinition 'sleep-orig-a64-step))
(format t "nx_ccplex_sleep: all passed~%")
