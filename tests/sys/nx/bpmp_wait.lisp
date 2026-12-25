;;;; bpmp_wait.lisp - tests of BPMP wait-turn skipping (DEFINE-WAIT-QUIET) and active stretches against single steps.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :test-nx-bpmp-wait
  (:use :cl :core :lib :dev :dev.irq.gic :isa.a32 :isa.a64 :sys.nx.soc :sys.nx.ccplex :sys.nx.adsp :sys.nx.bpmp))
(in-package :test-nx-bpmp-wait)

(defconstant +all+          #xFFFFFFFF)
(defconstant +iram-entry+   #x40010000)
(defconstant +iram-irq+     #x40010080)
(defconstant +iram-data+    #x40020000)
(defconstant +tzram+        #x7C010000)
(defconstant +lic0+         #x60004000)
(defconstant +tmr+          #x60005000)
(defconstant +tmrus+        #x60005010)
(defconstant +car+          #x60006000)
(defconstant +flow+         #x60007000)
(defconstant +sb+           #x6000C000)
(defconstant +evp-cop-swi+  #x6000F208)
(defconstant +evp-cop-irq+  #x6000F218)
(defconstant +uarta+        #x70006000)
(defconstant +rtc+          #x7000E000)
(defconstant +pmc+          #x7000E400)
(defconstant +sdmmc1+       #x700B0000)

(defun w32 (pa v) (soc-write32 pa v +all+))
(defun r32 (pa) (soc-read32 pa))

(defun check (label got want)
  (if (equal got want)
      (progn (host-write-string "ok ") (host-write-string label) (host-newline))
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun emit-t16 (addr halfs)
  "write a list of 16-bit Thumb instructions starting at word-aligned ADDR"
  (let ((a addr))
    (loop while halfs do
      (let ((lo (pop halfs))
            (hi (if halfs (pop halfs) #x46C0)))
        (w32 a (logior lo (ash hi 16)))
        (setq a (+ a 4))))))

(defun emit-a32 (addr words)
  (loop for w in words for i from 0 do (w32 (+ addr (* i 4)) w)))

(defun snap-state ()
  (let ((c *bpmp*))
    (list (loop for i below 15 collect (aref (arm-r c) i))
          (arm-pc c) (arm-cpsr c) (arm-exc c) (arm-irq-line c) (arm-fiq-line c)
          *bpmp-insns* *bpmp-stop*
          *soc-us* *flow-cop-halted* *soc-pmc-reset-req*
          (lic-cop-irq-pending-p) (lic-cop-fiq-pending-p)
          (gic-irq-out *gic*) (gic-fiq-out *gic*)
          (r32 (+ +tmr+ #x04))
          (r32 (+ +pmc+ #x050))
          (r32 (+ +rtc+ #x0C))
          (r32 +iram-data+) (r32 (+ +iram-data+ 4))
          (loop for n below 4
                for a = (aref *ccplex* n)
                collect (list (a64-pc a) (a64-wait a) (aref *ccplex-insns* n) (aref (a64-x a) 0)))
          (list (arm-pc *adsp*) *adsp-insns*))))

(defun ref-run-frame (limit)
  (loop while (and (= *bpmp-stop* 0) (< *soc-us* sys.nx.bpmp::*bpmp-next-frame*)) do
    (bpmp-step-one limit))
  (if (>= *soc-us* sys.nx.bpmp::*bpmp-next-frame*)
      (progn (setq sys.nx.bpmp::*bpmp-next-frame* (+ sys.nx.bpmp::*bpmp-next-frame* sys.nx.bpmp::+frame-us+)) 1)
      0))

(defun run-chunked (setup-fn limits fast-p)
  (funcall setup-fn)
  (let ((out nil))
    (dolist (lim limits)
      (when (= *bpmp-stop* 3) (return))
      (setq *bpmp-stop* 0)
      (if fast-p (bpmp-run-frame lim) (ref-run-frame lim))
      (push (snap-state) out))
    (nreverse out)))

(defun compare-runs (label setup-fn total-insns &key (step-us 1) (multi t))
  (let ((limits (loop for k from (* step-us 32) to total-insns by (* step-us 32) collect k)))
    (when (or (null limits) (< (car (last limits)) total-insns))
      (setq limits (append limits (list total-insns))))
    (let ((fast (run-chunked setup-fn limits t))
          (slow (run-chunked setup-fn limits nil)))
      (loop for f in fast for s in slow for lim in limits do
        (unless (equal f s)
          (error "FAIL ~A (per-~Dus at insn ~D): got ~S, want ~S" label step-us lim f s)))
      (check (format nil "~A (per-~Dus)" label step-us) t t)))
  (when multi
    (let ((fast (run-chunked setup-fn (list total-insns) t))
          (slow (run-chunked setup-fn (list total-insns) nil)))
      (check (format nil "~A (one-call)" label) fast slow))))

(defun base-reset (&key (thumb t))
  (soc-reset)
  (bpmp-reset +iram-entry+)
  (dotimes (i 15) (setf (aref (arm-r *bpmp*) i) 0 (aref (arm-r *adsp*) i) 0))
  (dotimes (n 4)
    (let* ((a (aref *ccplex* n))
           (x (a64-x a)))
      (setf (a64-pc a) 0 (a64-wait a) 0)
      (dotimes (i 31) (setf (aref x i) 0))))
  ;; SVC mode, IRQ/FIQ unmasked, Thumb if THUMB
  (arm-write-cpsr *bpmp* (if thumb #x33 #x13))
  ;; IRQ handler at +iram-irq+ (ARM mode): MOV R5, #0x55; B .
  (emit-a32 +iram-irq+ '(#xE3A05055 #xEAFFFFFE))
  (w32 +evp-cop-irq+ +iram-irq+)
  (w32 +iram-data+ 0)
  (w32 (+ +iram-data+ 4) 0))

;;; ---- 1. Thumb TIMERUS_CNTR_1US polling loop -------------------------------------------------------

(defun setup-t16-tmrus ()
  (base-reset :thumb t)
  ;; R0 = 0x60005010 (TIMERUS_CNTR_1US), R2 = 0 (start), R3 = 80 (80 us deadline)
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 2) 0
        (aref (arm-r *bpmp*) 3) 80)
  ;; loop: ldr r1,[r0]; sub r1,r1,r2; cmp r1,r3; blo loop; add r4,#1; b .
  (emit-t16 +iram-entry+ '(#x6801 #x1A89 #x4299 #xD3FB #x3401 #xE7FE)))

(defun test-t16-tmrus ()
  (compare-runs "Thumb TIMERUS_CNTR_1US wait loop" #'setup-t16-tmrus 2880 :step-us 1)
  (setup-t16-tmrus)
  (bpmp-run-frame 2880)
  (check "Thumb TIMERUS_CNTR_1US: loop exited (R4=1) and steps were skipped"
         (list (aref (arm-r *bpmp*) 4) (> *bpmp-wait-insns* 1500))
         '(1 t)))

;;; ---- 2. ARM TIMERUS_CNTR_1US polling loop ---------------------------------------------------------

(defun setup-a32-tmrus ()
  (base-reset :thumb nil)
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 2) 0
        (aref (arm-r *bpmp*) 3) 50)
  ;; loop: ldr r1,[r0]; sub r1,r1,r2; cmp r1,r3; blo loop; mov r4,#7; b .
  (emit-a32 +iram-entry+ '(#xE5901000 #xE0411002 #xE1510003 #x3AFFFFFB #xE3A04007 #xEAFFFFFE)))

(defun test-a32-tmrus ()
  (compare-runs "ARM TIMERUS_CNTR_1US wait loop" #'setup-a32-tmrus 1920 :step-us 1)
  (setup-a32-tmrus)
  (bpmp-run-frame 1920)
  (check "ARM TIMERUS_CNTR_1US: loop exited (R4=7) and steps were skipped"
         (list (aref (arm-r *bpmp*) 4) (> *bpmp-wait-insns* 900))
         '(7 t)))

;;; ---- 3. Thumb SDMMC1 INT_STATUS + TIMERUS_CNTR_1US polling loop -----------------------------------

(defun setup-t16-sdmmc-tmrus ()
  (base-reset :thumb t)
  ;; R0 = 0x60005010, R6 = 0x700B0030 (SDMMC1 INT_STATUS, reads 0), R2 = 0, R3 = 60, R7 = 1
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 6) (+ +sdmmc1+ #x30)
        (aref (arm-r *bpmp*) 2) 0
        (aref (arm-r *bpmp*) 3) 60
        (aref (arm-r *bpmp*) 7) 1)
  ;; loop: ldr r4,[r6]; tst r4,r7; bne done(+6); ldr r1,[r0]; sub r1,r1,r2; cmp r1,r3; blo loop(-12); done: add r5,#1; b .
  ;; BNE +2 halfwords (past 4 halfwords -> +4? target=pc0+14, at pc0+4 PC=pc0+8, disp=(14-8)/2=3 -> #xD103)
  ;; BLO at pc0+12: PC=pc0+16, target=pc0 -> disp=-8 -> #xD3F8
  (emit-t16 +iram-entry+ '(#x6834 #x423C #xD103 #x6801 #x1A89 #x4299 #xD3F8 #x3501 #xE7FE)))

(defun test-t16-sdmmc-tmrus ()
  (compare-runs "Thumb SDMMC1+TIMERUS_CNTR_1US timeout loop" #'setup-t16-sdmmc-tmrus 2240 :step-us 1)
  (setup-t16-sdmmc-tmrus)
  (bpmp-run-frame 2240)
  (check "Thumb SDMMC1+TIMERUS_CNTR_1US: exited (R5=1) and steps were skipped"
         (list (aref (arm-r *bpmp*) 5) (> *bpmp-wait-insns* 900))
         '(1 t)))

;;; ---- 4. Thumb RTC MILLI_SECONDS + SHADOW_SECONDS multi-us polling loop ----------------------------

(defun setup-t16-rtc-ms ()
  (base-reset :thumb t)
  ;; R6 = 0x7000E00C (RTC SHADOW_SECONDS at +0, MILLI_SECONDS at +4), R3 = 2 (wait for ms >= 2 = 2000 us)
  (setf (aref (arm-r *bpmp*) 6) (+ +rtc+ #x0C)
        (aref (arm-r *bpmp*) 3) 2)
  ;; loop: ldr r1,[r6,#4] (MILLI_SECONDS); ldr r2,[r6,#0] (SHADOW_SECONDS); cmp r1,r3; blo loop; add r4,#1; b .
  (emit-t16 +iram-entry+ '(#x6871 #x6832 #x4299 #xD3FB #x3401 #xE7FE)))

(defun setup-t16-rtc-ms-only ()
  (base-reset :thumb t)
  ;; Poll ONLY RTC MILLI_SECONDS (7000_E010h), no SHADOW_SECONDS
  (setf (aref (arm-r *bpmp*) 0) (+ +rtc+ #x10)
        (aref (arm-r *bpmp*) 3) 2)
  ;; loop: ldr r1,[r0]; cmp r1,r3; blo loop(-8 -> #xD3FC); add r4,#1; b .
  (emit-t16 +iram-entry+ '(#x6801 #x4299 #xD3FC #x3401 #xE7FE)))

(defun test-t16-rtc-ms ()
  ;; 2100 us = 67200 insns
  (compare-runs "Thumb RTC MILLI_SECONDS+SHADOW_SECONDS wait loop" #'setup-t16-rtc-ms 67200 :step-us 500)
  (setup-t16-rtc-ms)
  (bpmp-run-frame 67200)
  (check "Thumb RTC ms: exited (R4=1) and >60000 insns skipped across multi-us"
         (list (aref (arm-r *bpmp*) 4) (> *bpmp-wait-insns* 60000))
         '(1 t))
  (compare-runs "Thumb RTC MILLI_SECONDS-only wait loop" #'setup-t16-rtc-ms-only 67200 :step-us 500))

;;; ---- 5. Timer-polling loop that ALSO writes memory (MUST NOT skip) --------------------------------

(defun setup-t16-tmrus-memwrite ()
  (base-reset :thumb t)
  ;; R0 = 0x60005010, R5 = +iram-data+, R2 = 0 (counter), R3 = 10 (10 us)
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 5) +iram-data+
        (aref (arm-r *bpmp*) 2) 0
        (aref (arm-r *bpmp*) 3) 10)
  ;; loop: add r2,#1; str r2,[r5,#0]; ldr r1,[r0,#0]; cmp r1,r3; blo loop(-12 -> #xD3FA); b .
  (emit-t16 +iram-entry+ '(#x3201 #x602A #x6801 #x4299 #xD3FA #xE7FE)))

(defun setup-t16-tmrus-reginv-memwrite ()
  (base-reset :thumb t)
  ;; Register-invariant RAM-writing loop: R0..R14 & CPSR return identical at loop head,
  ;; only IRAM[R5] increments each turn! Must NEVER be skipped.
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 5) +iram-data+
        (aref (arm-r *bpmp*) 3) 10)
  ;; loop: ldr r4,[r5]; add r4,#1; str r4,[r5]; mov r4,#0; ldr r1,[r0]; cmp r1,r3; blo loop(-16 -> #xD3F8); b .
  (emit-t16 +iram-entry+ '(#x682C #x3401 #x602C #x2400 #x6801 #x4299 #xD3F8 #xE7FE)))

(defun test-t16-tmrus-memwrite ()
  (compare-runs "Thumb timer loop with RAM write" #'setup-t16-tmrus-memwrite 640 :step-us 1)
  (setup-t16-tmrus-memwrite)
  (bpmp-run-frame 640)
  (check "RAM-writing loop: zero wait-skips and exact counter stored"
         (list (= *bpmp-wait-insns* 0) (> (r32 +iram-data+) 50))
         '(t t))
  (compare-runs "Thumb register-invariant RAM-write loop" #'setup-t16-tmrus-reginv-memwrite 640 :step-us 1)
  (setup-t16-tmrus-reginv-memwrite)
  (bpmp-run-frame 640)
  (check "register-invariant RAM-write loop: zero wait-skips and RAM incremented"
         (list (= *bpmp-wait-insns* 0) (> (r32 +iram-data+) 30))
         '(t t)))

;;; ---- 6. Interrupt arriving inside a skipped multi-us stretch --------------------------------------

(defun setup-irq-in-rtc-stretch ()
  (setup-t16-rtc-ms)
  ;; Arm TMR0 to fire at us 15 (inside the 1000-us RTC ms skip!)
  (w32 (+ +lic0+ #x34) 1)
  (w32 (+ +tmr+ #x00) (logior #x80000000 14)))

(defun test-irq-in-stretch ()
  (compare-runs "TMR0 IRQ arriving inside multi-us RTC wait stretch" #'setup-irq-in-rtc-stretch 960 :step-us 1)
  (check "TMR0 IRQ delivered during RTC stretch (R5=0x55)" (aref (arm-r *bpmp*) 5) #x55))

;;; ---- 7. Core waking and ADSP waking during BPMP stretches -----------------------------------------

(defun setup-core-wake-in-stretch ()
  (base-reset :thumb nil)
  ;; A64 code in TZRAM: increment X0 and store low word to +iram-data+
  (w32 (+ +tzram+ 0) #xD2A80041) ; movz x1, #0x4002, lsl #16
  (w32 (+ +tzram+ 4) #x91000400) ; add x0, x0, #1
  (w32 (+ +tzram+ 8) #xB9000020) ; str w0, [x1]
  (w32 (+ +tzram+ 12) #x17FFFFFE) ; b -8
  ;; Power on PMC partitions and set SB reset vector before BPMP releases CAR
  (dolist (p '(0 15 14)) (w32 (+ +pmc+ #x30) (logior #x100 p)))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  ;; BPMP ARM code:
  ;;   R0 = 0x60005010, R2 = 0, R3 = 3 (poll 3 us)
  ;;   R6 = 0x60006454 (CAR RST_CPUG_CMPLX_CLR), R7 = 0x20010001 (release core 0)
  ;;   R8 = 10 (poll until 10 us while core 0 runs!)
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 2) 0
        (aref (arm-r *bpmp*) 3) 3
        (aref (arm-r *bpmp*) 6) (+ +car+ #x454)
        (aref (arm-r *bpmp*) 7) (logior 1 (ash 1 16) (ash 1 29))
        (aref (arm-r *bpmp*) 8) 10)
  (emit-a32 +iram-entry+
            '(#xE5901000   ; loop1: ldr r1, [r0]
              #xE1510003   ; cmp r1, r3
              #x3AFFFFFC   ; blo loop1
              #xE5867000   ; str r7, [r6]  (wake CCPLEX core 0!)
              #xE5901000   ; loop2: ldr r1, [r0]
              #xE1510008   ; cmp r1, r8
              #x3AFFFFFC   ; blo loop2
              #xEAFFFFFE))); b .

(defun setup-core-wake-nop-stretch ()
  (base-reset :thumb nil)
  (w32 (+ +tzram+ 0) #x91000400) ; add x0, x0, #1
  (w32 (+ +tzram+ 4) #x17FFFFFF) ; b -4
  (dolist (p '(0 15 14)) (w32 (+ +pmc+ #x30) (logior #x100 p)))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (setf (aref (arm-r *bpmp*) 6) (+ +car+ #x454)
        (aref (arm-r *bpmp*) 7) (logior 1 (ash 1 16) (ash 1 29)))
  ;; Wake core 0 at tick 4 (inside active stretch!), then 24 NOPs (no quiet read!)
  (emit-a32 +iram-entry+
            (append '(#xE1A00000 #xE1A00000 #xE1A00000 #xE5867000)
                    (loop repeat 28 collect #xE1A00000)
                    '(#xEAFFFFFE))))

(defun test-core-wake-in-stretch ()
  (compare-runs "CCPLEX core 0 waking from BPMP stretch" #'setup-core-wake-in-stretch 480 :step-us 1)
  (check "CCPLEX core 0 ran and wrote IRAM mailbox" (> (r32 +iram-data+) 10) t)
  (compare-runs "CCPLEX core 0 waking mid-stretch with trailing NOPs" #'setup-core-wake-nop-stretch 64 :step-us 1))

(defun setup-adsp-wake-in-stretch ()
  (base-reset :thumb nil)
  ;; BPMP writes CAR #x2A8 (arm ADSP), #x29C (clk), #x2AC (unreset) after 2 us poll
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 3) 2
        (aref (arm-r *bpmp*) 6) (+ +car+ #x298)
        (aref (arm-r *bpmp*) 7) #x80)
  (emit-a32 +iram-entry+
            '(#xE5901000   ; loop1: ldr r1, [r0]
              #xE1510003   ; cmp r1, r3
              #x3AFFFFFC   ; blo loop1
              #xE5867010   ; str r7, [r6, #0x10] (CAR #x2A8: set #x2A4)
              #xE5867004   ; str r7, [r6, #0x04] (CAR #x29C: set #x298)
              #xE5867014   ; str r7, [r6, #0x14] (CAR #x2AC: clr #x2A4)
              #xEAFFFFFE))); b .

(defun test-adsp-wake-in-stretch ()
  (compare-runs "ADSP waking from BPMP stretch" #'setup-adsp-wake-in-stretch 192 :step-us 1)
  (check "ADSP executed instructions after BPMP wake" (> *adsp-insns* 0) t))

;;; ---- 8. Device write in the middle + unquiet device read ------------------------------------------

(defun setup-device-write-middle ()
  (base-reset :thumb nil)
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 3) 3
        (aref (arm-r *bpmp*) 4) 6
        (aref (arm-r *bpmp*) 6) (+ +pmc+ #x50)
        (aref (arm-r *bpmp*) 7) #x1234)
  (emit-a32 +iram-entry+
            '(#xE5901000   ; loop1: ldr r1, [r0]
              #xE1510003   ; cmp r1, r3
              #x3AFFFFFC   ; blo loop1
              #xE5867000   ; str r7, [r6]  (PMC_SCRATCH0 = 0x1234)
              #xE5901000   ; loop2: ldr r1, [r0]
              #xE1510004   ; cmp r1, r4
              #x3AFFFFFC   ; blo loop2
              #xE2877001   ; add r7, r7, #1
              #xE5867000   ; str r7, [r6]  (PMC_SCRATCH0 = 0x1235)
              #xEAFFFFFE))); b .

(defun test-device-write-middle ()
  (compare-runs "device write between timer waits" #'setup-device-write-middle 256 :step-us 1)
  (check "PMC_SCRATCH0 holds 0x1235" (r32 (+ +pmc+ #x50)) #x1235))

(defun setup-unquiet-device-read ()
  (base-reset :thumb t)
  ;; Poll PMC_SCRATCH0 (#x7000E450, NOT in DEFINE-WAIT-QUIET) with TMRUS
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 6) (+ +pmc+ #x50)
        (aref (arm-r *bpmp*) 3) 10)
  (emit-t16 +iram-entry+ '(#x6834 #x6801 #x4299 #xD3FB #xE7FE)))

(defun test-unquiet-device-read ()
  (compare-runs "unquiet device read breaks wait-turn" #'setup-unquiet-device-read 400 :step-us 1)
  (setup-unquiet-device-read)
  (bpmp-run-frame 400)
  (check "unquiet device read: zero wait-skips" *bpmp-wait-insns* 0))

;;; ---- 9. --insns limit falling inside skipped wait-turn and active stretch -------------------------

(defun test-insns-limit-in-wait ()
  (compare-runs "limit inside Thumb TMRUS wait (103)" #'setup-t16-tmrus 103 :step-us 1 :multi t)
  (compare-runs "limit inside Thumb RTC multi-us wait (1500)" #'setup-t16-rtc-ms 1500 :step-us 10 :multi t)
  (compare-runs "limit inside active BPMP stretch (19)" #'setup-t16-tmrus-memwrite 19 :step-us 1 :multi t))

;;; ---- 10. Exception after timer wait ---------------------------------------------------------------

(defun setup-exc-after-wait ()
  (base-reset :thumb t)
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 3) 2)
  ;; loop: ldr r1,[r0]; cmp r1,r3; blo loop(-8 -> #xD3FC); swi #0
  (emit-t16 +iram-entry+ '(#x6801 #x4299 #xD3FC #xDF00)))

(defun setup-exc-in-active-stretch ()
  (base-reset :thumb t)
  ;; Active stretch (no wait-turn): NOP; NOP; SWI #0; ADD R4, #1; B .
  (emit-t16 +iram-entry+ '(#x46C0 #x46C0 #xDF00 #x3401 #xE7FE)))

(defun test-exc-after-wait ()
  (compare-runs "SWI exception after Thumb timer wait" #'setup-exc-after-wait 128 :step-us 1)
  (check "SWI stopped with *bpmp-stop*=3" *bpmp-stop* 3)
  (compare-runs "SWI exception mid active stretch" #'setup-exc-in-active-stretch 32 :step-us 1))

(defun setup-uart-thr-in-wait ()
  (setup-t16-rtc-ms)
  ;; UART-A (interrupt 36, LIC bank 1 bit 4) to the COP; IER's THR-empty while the FIFO is empty
  (w32 (+ +lic0+ #x100 #x34) #x10)
  (w32 (+ +uarta+ #x04) 2))

(defun test-uart-thr-in-wait ()
  (compare-runs "UART IRQ raised by a write before a multi-us RTC wait" #'setup-uart-thr-in-wait 3200 :step-us 10)
  (check "UART IRQ delivered at once (R5=0x55)" (aref (arm-r *bpmp*) 5) #x55))

(defun setup-core-self-reset ()
  (base-reset :thumb nil)
  ;; core 0 counts its starts in IRAM and puts itself back in reset (CAR RST_CPUG_CMPLX_SET)
  (emit-a32 +tzram+ '(#xD2A80041              ; movz x1, #0x4002, lsl #16
                      #xB9400022              ; ldr w2, [x1]
                      #x11000442              ; add w2, w2, #1
                      #xB9000022              ; str w2, [x1]
                      #xD28C0003              ; movz x3, #0x6000
                      #xF2AC0003              ; movk x3, #0x6000, lsl #16
                      #x52800024              ; movz w4, #1
                      #x72A40024              ; movk w4, #0x2001, lsl #16
                      #xB9045064              ; str w4, [x3, #0x450]
                      #x14000000))            ; b .
  (dolist (p '(0 15 14)) (w32 (+ +pmc+ #x30) (logior #x100 p)))
  (w32 (+ +flow+ #x040) 1)
  (w32 (+ +sb+ #x230) +tzram+)
  (w32 (+ +sb+ #x234) 0)
  (setf (aref (arm-r *bpmp*) 0) +tmrus+
        (aref (arm-r *bpmp*) 3) 10
        (aref (arm-r *bpmp*) 6) (+ +car+ #x454)
        (aref (arm-r *bpmp*) 7) (logior 1 (ash 1 16) (ash 1 29)))
  ;; the BPMP lets it go, waits 10 us and lets it go again
  (emit-a32 +iram-entry+ '(#xE5867000         ; str r7, [r6]
                           #xE5901000         ; loop: ldr r1, [r0]
                           #xE1510003         ; cmp r1, r3
                           #x3AFFFFFC         ; blo loop
                           #xE5867000         ; str r7, [r6]
                           #xEAFFFFFE)))      ; b .

(defun test-core-self-reset ()
  (compare-runs "a core that resets itself starts afresh when let go again" #'setup-core-self-reset 640 :step-us 1)
  (check "core 0 started twice" (r32 +iram-data+) 2))

(test-t16-tmrus)
(test-a32-tmrus)
(test-t16-sdmmc-tmrus)
(test-t16-rtc-ms)
(test-t16-tmrus-memwrite)
(test-irq-in-stretch)
(test-core-wake-in-stretch)
(test-adsp-wake-in-stretch)
(test-device-write-middle)
(test-unquiet-device-read)
(test-insns-limit-in-wait)
(test-exc-after-wait)
(test-uart-thr-in-wait)
(test-core-self-reset)
;;; a restart (SOC-PMC-REBOOT) sets the SoC's time back and not the BPMP's frame: the display's frame ends first
(defun test-display-frame-edge ()
  (base-reset :thumb t)
  (setf (aref (arm-r *bpmp*) 6) (+ +sdmmc1+ #x30))
  (emit-t16 +iram-entry+ '(#x6834 #xE7FD))         ; loop: ldr r4,[r6]; b loop
  (setq sys.nx.soc::*soc-next-frame* 40)
  (loop while (= sys.nx.soc::*soc-next-frame* 40) do
    (setq *soc-wait-hint* 1)
    (sys.nx.bpmp::bpmp-run-active 0))
  (check "a counted wait ends at the display's frame" (list *soc-us* (> *bpmp-wait-insns* 0)) '(40 t)))
(test-display-frame-edge)
(host-write-string "nx_bpmp_wait: all passed")
(host-newline)
