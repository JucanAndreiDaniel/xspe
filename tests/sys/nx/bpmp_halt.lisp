;;;; bpmp_halt.lisp - tests of the halted-BPMP fast path: skipped calls and single-step equivalence for all wake sources.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :test-nx-bpmp-halt
  (:use :cl :core :lib :dev :dev.irq.gic :isa.a32 :isa.a64 :sys.nx.soc :sys.nx.ccplex :sys.nx.adsp :sys.nx.bpmp))
(in-package :test-nx-bpmp-halt)

(defconstant +all+           #xFFFFFFFF)
(defconstant +iram-entry+    #x40010000)
(defconstant +iram-irq+      #x40010080)
(defconstant +iram-fiq+      #x400100C0)
(defconstant +iram-mbox+     #x40020000)
(defconstant +tzram+         #x7C010000)
(defconstant +gicd+          #x50041000)
(defconstant +gicc+          #x50042000)
(defconstant +lic0+          #x60004000)
(defconstant +tmr+           #x60005000)
(defconstant +car+           #x60006000)
(defconstant +flow+          #x60007000)
(defconstant +sb+            #x6000C000)
(defconstant +evp-cop-irq+   #x6000F218)
(defconstant +evp-cop-fiq+   #x6000F21C)
(defconstant +rtc+           #x7000E000)
(defconstant +pmc+           #x7000E400)
(defconstant +sysctr+        #x700F0000)

(defun w32 (pa v) (soc-write32 pa v +all+))
(defun r32 (pa) (soc-read32 pa))

(defun check (label got want)
  (if (equal got want)
      (progn (host-write-string "ok ") (host-write-string label) (host-newline))
      (error "FAIL ~A: got ~S, want ~S" label got want)))

;;; ---- call counters wrapping bpmp-sync-lines, ccplex-step and adsp-step ----------------------------

(defparameter *sync-calls* 0)
(defparameter *ccplex-calls* 0)
(defparameter *adsp-calls* 0)

(defun orig-bpmp-sync-lines () 0)
(defun orig-ccplex-step () nil)
(defun orig-adsp-step () nil)

(setf (fdefinition 'orig-bpmp-sync-lines) (fdefinition 'bpmp-sync-lines))
(setf (fdefinition 'bpmp-sync-lines)
      (lambda ()
        (setq *sync-calls* (+ *sync-calls* 1))
        (orig-bpmp-sync-lines)))

(setf (fdefinition 'orig-ccplex-step) (fdefinition 'ccplex-step))
(setf (fdefinition 'ccplex-step)
      (lambda ()
        (setq *ccplex-calls* (+ *ccplex-calls* 1))
        (orig-ccplex-step)))

(setf (fdefinition 'orig-adsp-step) (fdefinition 'adsp-step))
(setf (fdefinition 'adsp-step)
      (lambda ()
        (setq *adsp-calls* (+ *adsp-calls* 1))
        (orig-adsp-step)))

(defun reset-call-counts ()
  (setq *sync-calls* 0 *ccplex-calls* 0 *adsp-calls* 0))

;;; ---- state snapshot and side-by-side reference runner ---------------------------------------------

(defun snap-state ()
  (let ((c *bpmp*))
    (list (loop for i below 15 collect (aref (arm-r c) i))
          (arm-pc c) (arm-cpsr c) (arm-exc c) (arm-irq-line c) (arm-fiq-line c)
          *bpmp-insns* *bpmp-stop*
          *soc-us* *flow-cop-halted* *soc-pmc-reset-req*
          (lic-cop-irq-pending-p) (lic-cop-fiq-pending-p)
          (gic-irq-out *gic*) (gic-fiq-out *gic*)
          (r32 (+ +tmr+ #x04))
          (r32 (+ +pmc+ #x1B4))
          (r32 (+ +rtc+ #x2C))
          (r32 +iram-mbox+) (r32 (+ +iram-mbox+ 4))
          (loop for n below 4
                for a = (aref *ccplex* n)
                collect (list (a64-pc a) (a64-wait a) (aref *ccplex-insns* n) (aref (a64-x a) 0)))
          (list (arm-pc *adsp*) *adsp-insns* (aref (arm-r *adsp*) 0)))))

(defun ref-run-frame (limit)
  (loop while (and (= *bpmp-stop* 0) (< *soc-us* sys.nx.bpmp::*bpmp-next-frame*)) do
    (bpmp-step-one limit))
  (if (>= *soc-us* sys.nx.bpmp::*bpmp-next-frame*)
      (progn (setq sys.nx.bpmp::*bpmp-next-frame* (+ sys.nx.bpmp::*bpmp-next-frame* sys.nx.bpmp::+frame-us+)) 1)
      0))

(defun run-chunked (setup-fn limits fast-p)
  "run SETUP-FN then execute LIMITS in sequence (FAST-P t: bpmp-run-frame, nil: ref-run-frame),
   returning the list of snapshots after each limit"
  (funcall setup-fn)
  (reset-call-counts)
  (let ((out nil))
    (dolist (lim limits)
      (setq *bpmp-stop* 0)
      (if fast-p (bpmp-run-frame lim) (ref-run-frame lim))
      (push (snap-state) out))
    (nreverse out)))

(defun compare-runs (label setup-fn total-insns &key (step-us 1) (multi t))
  "compare fast bpmp-run-frame against single-stepping every STEP-US us, and optionally in one uninterrupted call"
  (let ((limits (loop for k from (* step-us 32) to total-insns by (* step-us 32) collect k)))
    (when (or (null limits) (< (car (last limits)) total-insns))
      (setq limits (append limits (list total-insns))))
    (let ((fast (run-chunked setup-fn limits t))
          (slow (run-chunked setup-fn limits nil)))
      (check (format nil "~A (per-~Dus)" label step-us) fast slow)))
  (when multi
    (let ((fast (run-chunked setup-fn (list total-insns) t))
          (slow (run-chunked setup-fn (list total-insns) nil)))
      (check (format nil "~A (one-call)" label) fast slow))))

;;; ---- A64 & A32 code helpers -----------------------------------------------------------------------

(defun a64-movz-x (rd imm16) (logior #xD2800000 (ash imm16 5) rd))
(defun a64-movk-x16 (rd imm16) (logior #xF2A00000 (ash imm16 5) rd))
(defun a64-movz-w (rd imm16) (logior #x52800000 (ash imm16 5) rd))
(defun a64-movk-w16 (rd imm16) (logior #x72A00000 (ash imm16 5) rd))
(defun a64-str-w (rt rn off) (logior #xB9000000 (ash (ash off -2) 10) (ash rn 5) rt))

(defun emit-a64-prog (words)
  (loop for w in words for i from 0 do (w32 (+ +tzram+ (* i 4)) w)))

(defun start-ccplex-core0 ()
  (dolist (p '(0 15 14)) (w32 (+ +pmc+ #x30) (logior #x100 p)))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (w32 (+ +car+ #x454) (logior 1 (ash 1 16) (ash 1 29))))

(defun setup-halted-base ()
  "BPMP at IRAM entry with increment loop, IRQ/FIQ handlers installed, halted by FLOW_CTLR"
  (soc-reset)
  (bpmp-reset +iram-entry+)
  (dotimes (i 15) (setf (aref (arm-r *bpmp*) i) 0 (aref (arm-r *adsp*) i) 0))
  (dotimes (n 4)
    (let ((x (a64-x (aref *ccplex* n))))
      (dotimes (i 31) (setf (aref x i) 0))))
  ;; IRAM entry: ADD R0, R0, #1; B .-4
  (w32 (+ +iram-entry+ 0) #xE2800001)
  (w32 (+ +iram-entry+ 4) #xEAFFFFFD)
  ;; IRQ handler at +iram-irq+: MOV R3, #0x33; B .
  (w32 (+ +iram-irq+ 0) #xE3A03033)
  (w32 (+ +iram-irq+ 4) #xEAFFFFFE)
  ;; FIQ handler at +iram-fiq+: MOV R4, #0x44; B .
  (w32 (+ +iram-fiq+ 0) #xE3A04044)
  (w32 (+ +iram-fiq+ 4) #xEAFFFFFE)
  (w32 +evp-cop-irq+ +iram-irq+)
  (w32 +evp-cop-fiq+ +iram-fiq+)
  ;; unmask IRQ & FIQ (SVC mode, I=0, F=0)
  (arm-write-cpsr *bpmp* #x13)
  ;; halt BPMP via FLOW_CTLR_HALT_COP_EVENTS (STOP_UNTIL_IRQ)
  (w32 (+ +flow+ #x04) #x40000000))

;;; ---- 1. prove steps really are skipped ------------------------------------------------------------

(defun test-halt-skips-really-happen ()
  ;; A: BPMP halted, CCPLEX all off, ADSP off -> multi-us skip
  (setup-halted-base)
  (reset-call-counts)
  (bpmp-run-frame 1600) ; 50 us
  (check "halted all-off: insns and us advance to 50 us" (list *bpmp-insns* *soc-us*) '(1600 50))
  (check "halted all-off: sync/ccplex/adsp calls skipped"
         (list (<= *sync-calls* 8) (<= *ccplex-calls* 8) (<= *adsp-calls* 8))
         '(t t t))

  ;; B: BPMP halted, CCPLEX core 0 active executing loop, ADSP off -> sync and adsp skipped per us
  (setup-halted-base)
  (emit-a64-prog '(#x91000400  ; add x0, x0, #1
                   #x17FFFFFF)); b -4
  (start-ccplex-core0)
  (reset-call-counts)
  (bpmp-run-frame 320) ; 10 us
  (check "halted active-ccplex: ccplex ran 320 steps, sync/adsp skipped"
         (list *bpmp-insns* *soc-us* (= *ccplex-calls* 320) (<= *sync-calls* 20) (<= *adsp-calls* 20))
         '(320 10 t t t))

  ;; C: BPMP halted, CCPLEX core 0 sleeping in WFI, ADSP off -> ccplex skipped per us
  (setup-halted-base)
  (emit-a64-prog '(#xD503207F  ; wfi
                   #x14000000)); b .
  (start-ccplex-core0)
  (bpmp-run-frame 4) ; let core 0 enter WFI and settle
  (setq *bpmp-stop* 0)
  (reset-call-counts)
  (bpmp-run-frame 324) ; 10 us while WFI
  (check "halted wfi-ccplex: ccplex/sync/adsp skipped per us"
         (list *bpmp-insns* (<= *ccplex-calls* 25) (<= *sync-calls* 25) (<= *adsp-calls* 25))
         '(324 t t t)))

;;; ---- 2. LIC COP IRQ mid-microsecond ---------------------------------------------------------------

(defun setup-ccplex-lic-irq ()
  (setup-halted-base)
  ;; Core 0: 7 NOPs then write LIC0 FIR_SET (#x60004018)=0x80 and COP_IER_SET (#x60004034)=0x80, then B .
  (emit-a64-prog (list #xD503201F #xD503201F #xD503201F #xD503201F
                       #xD503201F #xD503201F #xD503201F
                       (a64-movz-x 1 #x4000)
                       (a64-movk-x16 1 #x6000)
                       (a64-movz-w 2 #x0080)
                       (a64-str-w 2 1 #x18)
                       (a64-str-w 2 1 #x34)
                       #x14000000))
  (start-ccplex-core0))

(defun test-halt-wake-lic-irq ()
  (compare-runs "wake on mid-us LIC COP IRQ" #'setup-ccplex-lic-irq 96)
  (check "LIC COP IRQ handler ran R3=0x33" (aref (arm-r *bpmp*) 3) #x33))

;;; ---- 3. LIC COP FIQ mid-microsecond ---------------------------------------------------------------

(defun setup-ccplex-lic-fiq ()
  (setup-halted-base)
  ;; Core 0: 5 NOPs, set COP_IEP_CLASS (#x3C)=0x80, FIR_SET (#x18)=0x80, COP_IER_SET (#x34)=0x80
  (emit-a64-prog (list #xD503201F #xD503201F #xD503201F #xD503201F #xD503201F
                       (a64-movz-x 1 #x4000)
                       (a64-movk-x16 1 #x6000)
                       (a64-movz-w 2 #x0080)
                       (a64-str-w 2 1 #x3C)
                       (a64-str-w 2 1 #x18)
                       (a64-str-w 2 1 #x34)
                       #x14000000))
  (start-ccplex-core0))

(defun test-halt-wake-lic-fiq ()
  (compare-runs "wake on mid-us LIC COP FIQ" #'setup-ccplex-lic-fiq 96)
  (check "LIC COP FIQ handler ran R4=0x44" (aref (arm-r *bpmp*) 4) #x44))

;;; ---- 4. FLOW_CTLR_HALT_COP_EVENTS cleared mid-microsecond ----------------------------------------

(defun setup-ccplex-flow-clear ()
  (setup-halted-base)
  ;; Core 0: 8 NOPs then write 0 to FLOW_CTLR_HALT_COP_EVENTS (#x60007004)
  (emit-a64-prog (list #xD503201F #xD503201F #xD503201F #xD503201F
                       #xD503201F #xD503201F #xD503201F #xD503201F
                       (a64-movz-x 1 #x7000)
                       (a64-movk-x16 1 #x6000)
                       (a64-movz-w 2 0)
                       (a64-str-w 2 1 #x04)
                       #x14000000))
  (start-ccplex-core0))

(defun test-halt-wake-flow-clear ()
  (compare-runs "wake on mid-us FLOW clear" #'setup-ccplex-flow-clear 96)
  (check "FLOW clear resumed BPMP R0>0" (> (aref (arm-r *bpmp*) 0) 0) t))

;;; ---- 5. TMR0 expiry waking BPMP across multi-us skip ---------------------------------------------

(defun setup-tmr0-wake ()
  (setup-halted-base)
  ;; Enable LIC0 bit 0 (TMR1/index 0 -> IRQ 0) for COP
  (w32 (+ +lic0+ #x34) 1)
  ;; Arm TMR0 (offset #x00): one-shot, enable (bit 31), PTV=19 -> expires at us 20
  (w32 (+ +tmr+ #x00) (logior #x80000000 19)))

(defun test-halt-wake-tmr0 ()
  (compare-runs "wake on TMR0 IRQ across multi-us skip" #'setup-tmr0-wake 1280)
  (check "TMR0 IRQ woke BPMP and ran handler R3=0x33" (aref (arm-r *bpmp*) 3) #x33))

;;; ---- 6. RTC ms alarm waking BPMP across multi-us skip --------------------------------------------

(defun setup-rtc-wake ()
  (setup-halted-base)
  ;; Enable LIC0 bit 2 (RTC -> IRQ 2) for COP
  (w32 (+ +lic0+ #x34) 4)
  ;; RTC MSEC_ALARM0 = 2 ms (2000 us), mask bit 2 enabled
  (w32 (+ +rtc+ #x1C) 2)
  (w32 (+ +rtc+ #x28) 4))

(defun test-halt-wake-rtc ()
  (compare-runs "wake on RTC ms alarm across multi-us skip" #'setup-rtc-wake 70400 :step-us 500)
  (check "RTC alarm woke BPMP and ran handler R3=0x33" (aref (arm-r *bpmp*) 3) #x33))

;;; ---- 7. ADSP waking mid-microsecond via CAR writes -----------------------------------------------

(defun setup-adsp-wake ()
  (setup-halted-base)
  ;; Core 0: 6 NOPs then write CAR #x2A4 (bit 7=1, arm ADSP), #x298 (bit 7=1, clk on), #x2A4 (0, release reset)
  ;; Uses SET/CLR aliases #x29C (set #x298), #x2A8 (set #x2A4), #x2AC (clr #x2A4)
  (emit-a64-prog (list #xD503201F #xD503201F #xD503201F #xD503201F #xD503201F #xD503201F
                       (a64-movz-x 1 #x6000)
                       (a64-movk-x16 1 #x6000)
                       (a64-movz-w 2 #x0080)
                       (a64-str-w 2 1 #x2A8)  ; set CAR #x2A4 bit 7 (arm)
                       (a64-str-w 2 1 #x29C)  ; set CAR #x298 bit 7 (clk enable)
                       (a64-str-w 2 1 #x2AC)  ; clr CAR #x2A4 bit 7 (deassert reset)
                       #x14000000))
  (start-ccplex-core0))

(defun test-halt-wake-adsp ()
  (compare-runs "wake ADSP mid-us via CAR SET/CLR" #'setup-adsp-wake 128)
  (check "ADSP executed instructions after CAR wake" (> *adsp-insns* 0) t))

;;; ---- 8. PMC MAIN_RST mid-microsecond -------------------------------------------------------------

(defun setup-pmc-main-rst ()
  (setup-halted-base)
  ;; Core 0: 7 NOPs then write PMC_CNTRL (#x7000E400) bit 4 (MAIN_RST = #x10)
  (emit-a64-prog (list #xD503201F #xD503201F #xD503201F #xD503201F
                       #xD503201F #xD503201F #xD503201F
                       (a64-movz-x 1 #xE400)
                       (a64-movk-x16 1 #x7000)
                       (a64-movz-w 2 #x0010)
                       (a64-str-w 2 1 #x00)
                       #x14000000))
  (start-ccplex-core0))

(defun test-halt-pmc-main-rst ()
  ;; Note: reboot resets *bpmp-insns* to 0 mid-run, so run with a limit that stops after reboot
  (compare-runs "PMC MAIN_RST mid-us reboot" #'setup-pmc-main-rst 50 :multi t)
  (check "PMC MAIN_RST recorded RST_STATUS=3" (r32 (+ +pmc+ #x1B4)) 3))

;;; ---- 9. WDT expiry reboot across multi-us skip ---------------------------------------------------

(defun setup-wdt-reboot ()
  (setup-halted-base)
  ;; TMR9 (#x80, tmr-index 8, TMR_SRC=9): periodic, PTV=4 (period 5 us)
  (w32 (+ +tmr+ #x80) (logior (ash 3 30) 4))
  ;; WDT4 (#x180): TMR_SRC=9, PERIOD=1, INT_EN|FIQ_EN|SYS_RST_EN|PMC2CAR_RST_EN (#xF019)
  (w32 (+ +tmr+ #x180) #x0000F019)
  (w32 (+ +tmr+ #x188) 1))

(defun test-halt-wdt-reboot ()
  ;; Reboot occurs at 4th expiry (~20 us = 640 ticks), resetting *bpmp-insns* -> run to limit 100 after reboot?
  ;; Use limit 800 in one call: stops at 800 insns after reset (or compare per-chunk before and after reset!)
  (compare-runs "WDT4 expiry reboot across multi-us skip" #'setup-wdt-reboot 320 :step-us 2 :multi nil)
  ;; One uninterrupted call crossing the 20 us reboot boundary (limit 700 > 640 ticks triggers reboot, then runs 700 insns)
  (let ((fast (run-chunked #'setup-wdt-reboot '(700) t))
        (slow (run-chunked #'setup-wdt-reboot '(700) nil)))
    (check "WDT4 expiry reboot (one-call)" fast slow)
    (check "WDT4 reboot recorded RST_STATUS=1" (r32 (+ +pmc+ #x1B4)) 1)))

;;; ---- 10. CCPLEX core 0 sleeping in WFI woken by CNTP timer ---------------------------------------

(defun setup-ccplex-timer-wfi ()
  (setup-halted-base)
  (w32 +sysctr+ 1)
  (w32 (+ +gicd+ #x000) 1)
  (w32 (+ +gicc+ #x00) 1)
  (w32 (+ +gicc+ #x04) #xF0)
  (w32 (+ +gicd+ #x100) (ash 1 30))
  (emit-a64-prog '(#xD2800020   ; mov x0, #1
                   #xD2801901   ; mov x1, #200 (CNTP_TVAL -> ~10.4 us)
                   #xD51BE201   ; msr cntp_tval_el0, x1
                   #xD51BE220   ; msr cntp_ctl_el0, x0
                   #xD503207F   ; wfi
                   #x91000400   ; add x0, x0, #1
                   #x17FFFFFF)) ; b -4
  (start-ccplex-core0))

(defun test-halt-ccplex-timer-wfi ()
  (compare-runs "halted BPMP + CCPLEX WFI woken by CNTP timer" #'setup-ccplex-timer-wfi 640)
  (check "CCPLEX core 0 woke from WFI and looped ADD x0,x0,#1" (> (aref (a64-x (aref *ccplex* 0)) 0) 2) t))

;;; ---- 11. --insns limit falling mid-microsecond inside halted stretches ----------------------------

(defun test-halt-insns-limit ()
  ;; A: active CCPLEX, limit = 17 (mid-us)
  (let ((setup (lambda ()
                 (setup-halted-base)
                 (emit-a64-prog '(#x91000400 #x17FFFFFF))
                 (start-ccplex-core0))))
    (compare-runs "limit mid-us (active CCPLEX, 17)" setup 17 :step-us 1 :multi t))
  ;; B: WFI CCPLEX, limit = 53 (mid-us in 2nd us)
  (let ((setup (lambda ()
                 (setup-halted-base)
                 (emit-a64-prog '(#xD503207F #x14000000))
                 (start-ccplex-core0))))
    (compare-runs "limit mid-us (WFI CCPLEX, 53)" setup 53 :step-us 1 :multi t))
  ;; C: all-off multi-us, limit = 1000 (31*32 + 8)
  (compare-runs "limit mid-us (all-off multi-us, 1000)" #'setup-halted-base 1000 :step-us 10 :multi t))

;;; ---- 12. frame boundary inside multi-us halted stretch --------------------------------------------

(defun test-halt-frame-boundary ()
  (setup-halted-base)
  (reset-call-counts)
  (let ((ret (bpmp-run-frame 0)))
    (check "frame boundary: returns 1, us=16667, insns=533344, calls skipped"
           (list ret *soc-us* *bpmp-insns* (<= *sync-calls* 8) (<= *ccplex-calls* 8))
           '(1 16667 533344 t t))))

;;; ---- 13. a line that the display's frame raised, not told to the LIC yet ---------------------------

(defun setup-dc-vblank-wake ()
  (setup-halted-base)
  ;; the DC's (interrupt 73, LIC bank 2 bit 9) VBLANK to the COP: INT_MASK and INT_ENABLE bit 2, the display running
  (w32 (+ +lic0+ #x200 #x34) #x200)
  (w32 (+ #x54200000 (* 4 #x38)) 4)
  (w32 (+ #x54200000 (* 4 #x39)) 4)
  (w32 (+ #x54200000 (* 4 #x32)) #x20)
  ;; the display's frame ends inside the BPMP's
  (setq sys.nx.soc::*soc-next-frame* 40))

(defun test-halt-wake-dc-vblank ()
  (compare-runs "wake on the display's VBLANK at its frame" #'setup-dc-vblank-wake 3200)
  (check "VBLANK woke BPMP and ran handler R3=0x33" (aref (arm-r *bpmp*) 3) #x33))

(test-halt-skips-really-happen)
(test-halt-wake-lic-irq)
(test-halt-wake-lic-fiq)
(test-halt-wake-flow-clear)
(test-halt-wake-tmr0)
(test-halt-wake-rtc)
(test-halt-wake-adsp)
(test-halt-pmc-main-rst)
(test-halt-wdt-reboot)
(test-halt-ccplex-timer-wfi)
(test-halt-insns-limit)
(test-halt-frame-boundary)
(test-halt-wake-dc-vblank)
(setf (fdefinition 'bpmp-sync-lines) (fdefinition 'orig-bpmp-sync-lines)
      (fdefinition 'ccplex-step) (fdefinition 'orig-ccplex-step)
      (fdefinition 'adsp-step) (fdefinition 'orig-adsp-step))
(host-write-string "nx_bpmp_halt: all passed")
(host-newline)
