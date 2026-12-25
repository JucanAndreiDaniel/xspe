;;;; sys.lisp - SPARC v8/v9 privileged state, ASR/PR/PSR/WIM/TBR accessors, and TBR/TBA trap delivery.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [SPARC8] ch. 4 & 7 (PSR, WIM, TBR, traps, RETT), [SPARC9] ch. 5 & 7
;;;; (PSTATE, TL, TPC, TNPC, TSTATE, TT, TBA, DONE, RETRY, global banks),
;;;; [QEMU] target/sparc/int32_helper.c & int64_helper.c (facts only).

(in-package :isa.sparc)

;;; ---- Privilege helpers -----------------------------------------------------

(defun sparc-priv-p (cpu)
  "Non-zero when CPU is in supervisor (v8 PSR.S=1) or privileged (v9 PSTATE.PRIV=1) mode."
  (declare (type sparc cpu))
  (if (sparc-v9-p)
      (bit-at (sparc-pstate cpu) 2)
      (bit-at (sparc-psr cpu) 7)))

(defmacro sparc-require-priv (&body body)
  "Execute BODY when privileged; otherwise raise :privileged."
  `(if (= (sparc-priv-p cpu) 0)
       (raise :privileged)
       (progn ,@body)))

;;; ---- Macro-driven ASR / PR / PSR register tables ---------------------------

(defmacro defsparc-pr-table (&rest entries)
  "Generate SPARC-READ-PR and SPARC-WRITE-PR from (num read-expr write-expr) descriptors."
  `(progn
     (defun sparc-read-pr (cpu pr)
       "Read SPARC v9 Privileged Register PR (0..31); TPC/TNPC/TSTATE/TT return 0 at TL=0."
       (declare (type sparc cpu) (type u8 pr))
       (let ((ti (if (> (sparc-tl cpu) 0) (- (sparc-tl cpu) 1) 0)))
         (declare (type u8 ti))
         (case pr
           ,@(mapcar (lambda (e) `(,(first e) ,(second e))) entries)
           (t 0))))
     (defun sparc-write-pr (cpu pr val)
       "Write VAL to SPARC v9 Privileged Register PR (0..31)."
       (declare (type sparc cpu) (type u8 pr) (type u64 val))
       (let ((ti (if (> (sparc-tl cpu) 0) (- (sparc-tl cpu) 1) 0)))
         (declare (type u8 ti) (ignorable ti))
         (case pr
           ,@(remove nil (mapcar (lambda (e) (when (third e) `(,(first e) ,(third e)))) entries))
           (t nil)))
       nil)))

(defsparc-pr-table
  (0  (if (> (sparc-tl cpu) 0) (aref (sparc-tpc cpu) ti) 0)
      (when (> (sparc-tl cpu) 0) (setf (aref (sparc-tpc cpu) ti) (wrap 64 val))))
  (1  (if (> (sparc-tl cpu) 0) (aref (sparc-tnpc cpu) ti) 0)
      (when (> (sparc-tl cpu) 0) (setf (aref (sparc-tnpc cpu) ti) (wrap 64 val))))
  (2  (if (> (sparc-tl cpu) 0) (aref (sparc-tstate cpu) ti) 0)
      (when (> (sparc-tl cpu) 0) (setf (aref (sparc-tstate cpu) ti) (wrap 64 val))))
  (3  (if (> (sparc-tl cpu) 0) (aref (sparc-tt cpu) ti) 0)
      (when (> (sparc-tl cpu) 0) (setf (aref (sparc-tt cpu) ti) (logand val #x1FF))))
  (4  (sparc-tick cpu)       (setf (sparc-tick cpu) (wrap 64 val)))
  (5  (sparc-tba cpu)        (setf (sparc-tba cpu) (logand val #xFFFFFFFFFFFF8000)))
  (6  (sparc-pstate cpu)     (setf (sparc-pstate cpu) (logand val #xFFF)))
  (7  (sparc-tl cpu)         (setf (sparc-tl cpu) (min (logand val 7) +sparc-maxtl+)))
  (8  (sparc-pil cpu)        (setf (sparc-pil cpu) (logand val 15)))
  (9  (sparc-cwp cpu)        (setf (sparc-cwp cpu) (logand val 7)))
  (10 (sparc-cansave cpu)    (setf (sparc-cansave cpu) (logand val 7)))
  (11 (sparc-canrestore cpu) (setf (sparc-canrestore cpu) (logand val 7)))
  (12 (sparc-cleanwin cpu)   (setf (sparc-cleanwin cpu) (logand val 7)))
  (13 (sparc-otherwin cpu)   (setf (sparc-otherwin cpu) (logand val 7)))
  (14 (sparc-wstate cpu)     (setf (sparc-wstate cpu) (logand val #x3F)))
  (16 (sparc-gl cpu)         (setf (sparc-gl cpu) (logand val 3)))
  (31 (sparc-ver cpu)        nil))

(defsemantics sparc sparc-read-asr ((asr (unsigned-byte 5)))
  "Read Ancillary State Register ASR: 0=Y, 2=CCR, 3=ASI, 4=TICK, 5=PC, 6=FPRS, 19=GSR, 22=SOFTINT, 23=TICK_CMPR, 24=STICK, 25=STICK_CMPR."
  (cond
    ;; Privileged v9 ASRs (22, 23, 25) and TICK/STICK when NPT (bit 63) is set
    ((and (sparc-v9-p)
          (= (sparc-priv-p cpu) 0)
          (or (= asr 22) (= asr 23) (= asr 25)
              (and (= asr 4) (/= (bit-at (sparc-tick cpu) 63) 0))
              (and (= asr 24) (/= (bit-at (sparc-stick cpu) 63) 0))))
     (raise :privileged) 0)
    (t (case asr
         (0  (sparc-y cpu))
         (2  (if (sparc-v9-p) (sparc-ccr cpu) 0))
         (3  (if (sparc-v9-p) (sparc-asi cpu) 0))
         (4  (if (sparc-v9-p) (sparc-tick cpu) 0))
         (5  (if (sparc-v9-p) (sparc-pc cpu) 0))
         (6  (if (sparc-v9-p) (sparc-fprs cpu) 0))
         (19 (if (sparc-v9-p) (sparc-gsr cpu) 0))
         (22 (if (sparc-v9-p) (sparc-softint cpu) 0))
         (23 (if (sparc-v9-p) (sparc-tick-cmpr cpu) 0))
         (24 (if (sparc-v9-p) (sparc-stick cpu) 0))
         (25 (if (sparc-v9-p) (sparc-stick-cmpr cpu) 0))
         (t  0)))))

(defsemantics sparc sparc-write-asr ((asr (unsigned-byte 5)) (val (unsigned-byte 64)))
  "Write Ancillary State Register ASR (enforcing PRIV on v9 privileged ASRs 20..25)."
  (if (and (sparc-v9-p) (= (sparc-priv-p cpu) 0) (>= asr 20) (<= asr 25))
      (raise :privileged)
      (case asr
        (0  (setf (sparc-y cpu) (wrap 32 val)))
        (2  (when (sparc-v9-p) (setf (sparc-ccr cpu) (wrap 8 val))))
        (3  (when (sparc-v9-p) (setf (sparc-asi cpu) (wrap 8 val))))
        (6  (when (sparc-v9-p) (setf (sparc-fprs cpu) (logand val 7))))
        (19 (when (sparc-v9-p) (setf (sparc-gsr cpu) (wrap 64 val))))
        (20 (when (sparc-v9-p) (setf (sparc-softint cpu) (logior (sparc-softint cpu) (logand (wrap 32 val) #x1FFFF)))))
        (21 (when (sparc-v9-p) (setf (sparc-softint cpu) (logandc2 (sparc-softint cpu) (logand (wrap 32 val) #x1FFFF)))))
        (22 (when (sparc-v9-p) (setf (sparc-softint cpu) (logand (wrap 32 val) #x1FFFF))))
        (23 (when (sparc-v9-p) (setf (sparc-tick-cmpr cpu) (wrap 64 val))))
        (24 (when (sparc-v9-p) (setf (sparc-stick cpu) (wrap 64 val))))
        (25 (when (sparc-v9-p) (setf (sparc-stick-cmpr cpu) (wrap 64 val))))
        (t  nil)))
  nil)

(defsemantics sparc sparc-write-psr ((val (unsigned-byte 32)))
  "Write SPARC v8 PSR (keeping CWP and ICC synchronised)."
  (let ((cwp (logand val 7)))
    (setf (sparc-psr cpu) (logior (logand val #xFFFFFFE0) cwp)
          (sparc-cwp cpu) cwp
          (sparc-ccr cpu) (bit-field val 20 4)))
  nil)

;;; ---- Trap Type (TT) mapping & TBR (v8) / TBA (v9) Trap Delivery ------------

(defmacro defsparc-trap-map (fn-name v9-p &rest pairs)
  `(defun ,fn-name (cpu exc)
     (declare (type sparc cpu) (type u8 exc))
     (case exc
       ,@(mapcar (lambda (p)
                   `(,(if (symbolp (first p)) (symbol-value (first p)) (first p)) ,(second p)))
                 pairs)
       (t ,(if v9-p #x010 #x02)))))

(defsparc-trap-map sparc-v8-tt nil
  (+exc-insn-access+      #x01)
  (+exc-illegal+          #x02)
  (+exc-privileged+       #x03)
  (+exc-fp-disabled+      #x04)
  (+exc-window-overflow+  #x05)
  (+exc-window-underflow+ #x06)
  (+exc-mem-not-aligned+  #x07)
  (+exc-fp-exception+     #x08)
  (+exc-data-access+      #x09)
  (+exc-tag-overflow+     #x0A)
  (+exc-divide-zero+      #x2A)
  (+exc-interrupt+        (logior #x10 (logand (sparc-irq-level cpu) #xF)))
  (+exc-trap+             (logior #x80 (logand (sparc-trap-num cpu) #x7F))))

(defsparc-trap-map sparc-v9-tt t
  (+exc-insn-access+      #x008)
  (+exc-illegal+          #x010)
  (+exc-privileged+       #x011)
  (+exc-fp-disabled+      #x020)
  (+exc-fp-exception+     #x021)
  (+exc-clean-window+     #x024)
  (+exc-divide-zero+      #x028)
  (+exc-data-access+      #x030)
  (+exc-mem-not-aligned+  #x034)
  (+exc-priv-action+      #x037)
  (+exc-interrupt+        (logior #x040 (logand (sparc-irq-level cpu) #xF)))
  (+exc-insn-mmu-miss+    #x064)
  (+exc-data-mmu-miss+    #x068)
  (+exc-data-prot+        #x06C)
  (+exc-window-overflow+  (logior #x080 (ash (logand (sparc-wstate cpu) 7) 2)))
  (+exc-window-underflow+ (logior #x0C0 (ash (logand (sparc-wstate cpu) 7) 2)))
  (+exc-trap+             (logior #x100 (logand (sparc-trap-num cpu) #x7F))))

(defun sparc-deliver-trap (cpu)
  "Deliver the pending exception in (SPARC-EXC CPU) through v8 TBR or v9 TBA + trap stack.
Returns 1 when a trap was delivered, 0 if no exception was pending or error-mode/RED_state entered."
  (declare (type sparc cpu))
  (let ((exc (sparc-exc cpu)))
    (when (= exc 0) (return-from sparc-deliver-trap 0))
    (if (sparc-v9-p)
        ;; SPARC v9 trap delivery ([SPARC9] 7.5): push TPC/TNPC/TSTATE/TT, update PSTATE, vector via TBA
        (let ((tl (sparc-tl cpu)))
          (if (>= tl +sparc-maxtl+)
              (progn
                (setf (sparc-error-mode cpu) 1
                      (sparc-pstate cpu) (logior (sparc-pstate cpu) #x24) ; RED(5)=1, PRIV(2)=1
                      (sparc-exc cpu) +exc-red-state+)
                0)
              (let* ((tt (sparc-v9-tt cpu exc))
                     (ps (sparc-pstate cpu))
                     (gl64 (logand (sparc-gl cpu) 3))
                     (ccr64 (sparc-ccr cpu))
                     (asi64 (sparc-asi cpu))
                     (ps64 (logand ps #xFFF))
                     (tstate (logior (ash gl64 40)
                                     (ash ccr64 32)
                                     (ash asi64 24)
                                     (ash ps64 8)
                                     (logand (sparc-cwp cpu) 7)))
                     ;; Select global bank: IG for interrupts, MG for MMU traps, AG otherwise
                     (gbank (cond ((= exc +exc-interrupt+) #x800)
                                  ((or (= exc +exc-data-mmu-miss+) (= exc +exc-insn-mmu-miss+)
                                       (= exc +exc-data-prot+))
                                   #x400)
                                  (t #x001)))
                     (tle (bit-at ps 8))
                     (nps (logior (logand ps #x010) ; keep PEF(4)
                                  (ash tle 9)       ; CLE <- TLE
                                  (ash tle 8)       ; keep TLE
                                  #x004             ; PRIV=1 (IE=0, AM=0)
                                  gbank))
                     (vec (wrap 64 (+ (logand (sparc-tba cpu) #xFFFFFFFFFFFF8000)
                                      (if (> tl 0) #x4000 0)
                                      (ash tt 5)))))
                (declare (type u64 gl64 ccr64 asi64 ps64 tstate vec))
                (setf (aref (sparc-tpc cpu) tl) (sparc-pc cpu)
                      (aref (sparc-tnpc cpu) tl) (sparc-npc cpu)
                      (aref (sparc-tstate cpu) tl) tstate
                      (aref (sparc-tt cpu) tl) tt
                      (sparc-tl cpu) (+ tl 1)
                      (sparc-pstate cpu) nps
                      (sparc-pc cpu) vec
                      (sparc-npc cpu) (wrap 64 (+ vec 4))
                      (sparc-nnpc cpu) (wrap 64 (+ vec 8))
                      (sparc-jmp cpu) 0
                      (sparc-exc cpu) 0)
                1)))
        ;; SPARC v8 trap delivery ([SPARC8] 7.2): PSR.ET=0 -> error_mode; else push %l1/%l2, vector via TBR
        (let ((psr (sparc-psr cpu)))
          (if (= (bit-at psr 5) 0) ; PSR.ET = 0 -> error_mode
              (progn
                (setf (sparc-error-mode cpu) 1
                      (sparc-exc cpu) +exc-red-state+)
                0)
              (let* ((tt (logand (sparc-v8-tt cpu exc) #xFF))
                     (old-s (bit-at psr 7))
                     (ncwp (logand (- (sparc-cwp cpu) 1) 7))
                     (old-pc (wrap 32 (sparc-pc cpu)))
                     (old-npc (wrap 32 (sparc-npc cpu)))
                     (npsr (logior (logand psr #xFFFFFF00)
                                   #x80             ; S = 1
                                   (ash old-s 6)    ; PS = old S (ET = 0)
                                   ncwp))
                     (ntbr (logior (logand (sparc-tbr cpu) #xFFFFF000) (ash tt 4))))
                (setf (sparc-cwp cpu) ncwp
                      (sparc-psr cpu) npsr
                      (sparc-tbr cpu) ntbr)
                ;; Save PC -> %l1 (reg 17) and NPC -> %l2 (reg 18) in the new trap window
                (sparc-rset cpu 17 old-pc)
                (sparc-rset cpu 18 old-npc)
                (setf (sparc-pc cpu) ntbr
                      (sparc-npc cpu) (wrap 32 (+ ntbr 4))
                      (sparc-nnpc cpu) (wrap 32 (+ ntbr 8))
                      (sparc-jmp cpu) 0
                      (sparc-exc cpu) 0)
                1))))))

(defun sparc-check-interrupts (cpu)
  "Check pending external interrupts against PIL and IE/ET; deliver if enabled -> 1, else 0."
  (declare (type sparc cpu))
  (let ((lvl (sparc-irq-level cpu)))
    (if (= lvl 0)
        0
        (if (sparc-v9-p)
            (if (and (/= (bit-at (sparc-pstate cpu) 1) 0) ; PSTATE.IE = 1
                     (or (= lvl 15) (> lvl (sparc-pil cpu))))
                (progn (setf (sparc-exc cpu) +exc-interrupt+)
                       (sparc-deliver-trap cpu))
                0)
            (let ((psr (sparc-psr cpu)))
              (if (and (/= (bit-at psr 5) 0) ; PSR.ET = 1
                       (or (= lvl 15) (> lvl (bit-field psr 8 4))))
                  (progn (setf (sparc-exc cpu) +exc-interrupt+)
                         (sparc-deliver-trap cpu))
                  0))))))

(defun sparc-reset-sys (cpu pc)
  "Reset SPARC CPU for system-mode execution at PC (MMU off, privileged, TL=0, error-mode=0)."
  (declare (type sparc cpu) (type u64 pc))
  (let ((a (sparc-mask-addr pc)))
    (setf (sparc-pc cpu) a
          (sparc-npc cpu) (sparc-mask-addr (+ a 4))
          (sparc-nnpc cpu) (sparc-mask-addr (+ a 8))
          (sparc-jmp cpu) 0
          (sparc-exc cpu) 0
          (sparc-trap-num cpu) 0
          (sparc-error-mode cpu) 0
          (sparc-irq-level cpu) 0
          (sparc-sys-mode cpu) 1
          (sparc-tl cpu) 0
          (sparc-gl cpu) 0
          (sparc-srmmu-ctrl cpu) 0
          (sparc-srmmu-fsr cpu) 0
          (sparc-lsucr cpu) 0
          (sparc-psr cpu) #x000000A0
          (sparc-pstate cpu) #x0014))
  nil)
