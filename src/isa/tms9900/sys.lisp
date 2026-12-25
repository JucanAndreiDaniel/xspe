;;;; sys.lisp - TI TMS9900 / TMS9995 / TMS99000 system mode: 16-level IRQs, Decrementer, Macrostore, Traps.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [TMS9900DM] TMS9900 Microprocessor Data Manual (vectors 0000h..007Ch, CRU),
;;;; [TMS9995DM] TMS9995 16-Bit Microcomputer Data Manual (MID/Overflow Level-2,
;;;;   Decrementer Level-3, MPYS/DIVS/LST/LWP),
;;;; [TMS99000DM] TMS99105A/TMS99110A Data Manual (Supervisor/User mode ST.P,
;;;;   Map File ST.M, Macrostore ROM/RAM entry/exit, LDS/LDD/BIND, Privilege trap).

(in-package :isa.tms9900)

;;; ---- Full 16-Level Priority Interrupt Controller (Levels 0..15) ------------

(defun tms9900-raise-irq (cpu level)
  "Assert hardware interrupt at priority LEVEL (0..15) in 16-bit pending bitmap (0 = highest priority)."
  (declare (type tms9900 cpu) (type u8 level))
  (let ((lv (logand level #x0F)))
    (declare (type u8 lv))
    (setf (tms9900-irq-mask cpu) (logior (tms9900-irq-mask cpu) (ash 1 lv)))
    (tms9900-irq cpu lv))
  nil)

(defun tms9900-clear-irq (cpu level)
  "Clear pending hardware interrupt bit for priority LEVEL (0..15)."
  (declare (type tms9900 cpu) (type u8 level))
  (setf (tms9900-irq-mask cpu) (logand (tms9900-irq-mask cpu) (logxor (ash 1 (logand level #x0F)) #xFFFF)))
  nil)

(defun tms-highest-irq (mask max-lv)
  "Return lowest (highest-priority) set bit index in MASK <= MAX-LV, or 16 if none."
  (declare (type u16 mask) (type u8 max-lv))
  (let ((found 16))
    (declare (type u8 found))
    (dotimes (i 16)
      (when (and (<= i max-lv) (/= (logand mask (ash 1 i)) 0))
        (setq found i)
        (return)))
    found))

(defun tms-deliver-irq-level (cpu lv)
  "Deliver interrupt LV (0..15): context-switch via vector (4*LV), enter Supervisor Mode (ST.P=0, ST.M=0),
update ST.IM to LV-1 (0 for LV=0)."
  (declare (type tms9900 cpu) (type u8 lv))
  (let* ((vec (ash (the u32 lv) 2))
         ;; Interrupt vectors always fetched in Supervisor space (Map File 0)
         (old-st (tms9900-st cpu))
         (sup-st (logand old-st (logxor (logior +st-p+ +st-m+) #xFFFF))))
    (declare (type u32 vec) (type u16 old-st sup-st))
    (setf (tms9900-st cpu) sup-st
          (tms9900-idle cpu) 0
          (tms9900-lds-pend cpu) 0
          (tms9900-ldd-pend cpu) 0)
    (let ((nwp (tms-mem-read16 cpu vec 0))
          (npc (tms-mem-read16 cpu (+ vec 2) 0))
          (nmask (if (> lv 0) (- lv 1) 0)))
      (declare (type u16 nwp npc) (type u8 nmask))
      ;; Save R13/R14/R15 under Supervisor Map File 0 (sup-st) while writing original old-st into R15
      (tms-context-switch-with-st cpu nwp npc old-st)
      ;; Enter Supervisor Mode (ST.P=0, ST.M=0) with updated interrupt mask
      (setf (tms9900-st cpu)
            (logior (logand sup-st #xFFF0) nmask)
            (tms9900-cycles cpu) (wrap 64 (+ (tms9900-cycles cpu) 22)))))
  22)

(defun tms-check-irq-sys (cpu)
  "Poll full 16-level interrupt bitmap (plus Level 0 Reset/NMI and Level 2 traps). Returns cycles or 0."
  (declare (type tms9900 cpu))
  ;; Sync legacy irq-pend/irq-level into irq-mask
  (when (/= (tms9900-irq-pend cpu) 0)
    (setf (tms9900-irq-mask cpu)
          (logior (tms9900-irq-mask cpu) (ash 1 (logand (tms9900-irq-level cpu) #x0F)))
          (tms9900-irq-pend cpu) 0
          (tms9900-irq-level cpu) 15))
  (let* ((mask (tms9900-irq-mask cpu))
         (im (logand (tms9900-st cpu) +st-im-mask+))
         (lv (if (/= (logand mask 1) 0)
                 0
                 (tms-highest-irq mask im))))
    (declare (type u16 mask) (type u8 im lv))
    (if (< lv 16)
        (progn
          (setf (tms9900-irq-mask cpu) (logand mask (logxor (ash 1 lv) #xFFFF)))
          (tms-deliver-irq-level cpu lv))
        0)))

;;; ---- TMS9995 Decrementer Timer (Level 3 IRQ) -------------------------------

(defun tms9900-set-decrementer (cpu latch en)
  "Configure TMS9995 Decrementer latch value and enable (EN=1)."
  (declare (type tms9900 cpu) (type u16 latch) (type u8 en))
  (setf (tms9900-dec-latch cpu) latch
        (tms9900-dec-val cpu) latch
        (tms9900-dec-en cpu) (logand en 1))
  nil)

(defun tms-tick-decrementer (cpu)
  "Decrement TMS9995 timer by 1; reload from latch and assert Level 3 IRQ on underflow."
  (declare (type tms9900 cpu))
  (when (/= (tms9900-dec-en cpu) 0)
    (let ((v (tms9900-dec-val cpu)))
      (declare (type u16 v))
      (if (<= v 1)
          (setf (tms9900-dec-val cpu) (tms9900-dec-latch cpu)
                (tms9900-irq-mask cpu) (logior (tms9900-irq-mask cpu) (ash 1 3)))
          (setf (tms9900-dec-val cpu) (- v 1)))))
  nil)

;;; ---- TMS99000 Macrostore Entry (MID Opcode Trap -> Macrostore ROM) ---------

(defun tms-enter-macrostore (cpu opcode)
  "Enter TMS99000 Macrostore on MID opcode: context-switch to Macrostore entry vector (#x0800) with ms-active=1."
  (declare (type tms9900 cpu) (type u16 opcode))
  (let* ((old-wp (tms9900-wp cpu))
         (old-pc (tms9900-pc cpu))
         (old-st (tms9900-st cpu))
         ;; Macrostore entry table at #x0800: word 0 = WP, word 1 = PC
         (ms-wp (logand (logior (ash (the u16 (tms9900-ms-read8 #x0800)) 8)
                                (tms9900-ms-read8 #x0801)) #xFFFE))
         (ms-pc (logand (logior (ash (the u16 (tms9900-ms-read8 #x0802)) 8)
                                (tms9900-ms-read8 #x0803)) #xFFFE)))
    (declare (type u16 old-wp old-pc old-st ms-wp ms-pc))
    (setf (tms9900-ms-opcode cpu) opcode
          (tms9900-ms-active cpu) 1
          (tms9900-wp cpu) ms-wp
          (tms9900-pc cpu) ms-pc
          (tms9900-npc cpu) ms-pc
          (tms9900-st cpu) (logior (logand old-st (logxor (logior +st-p+ +st-m+) #xFFFF)) +st-w+))
    ;; Save caller context in Macrostore workspace R13..R15, opcode in R12
    (tms-mem-write16 cpu (logand (+ ms-wp 24) #xFFFE) opcode 0)
    (tms-mem-write16 cpu (logand (+ ms-wp 26) #xFFFE) old-wp 0)
    (tms-mem-write16 cpu (logand (+ ms-wp 28) #xFFFE) old-pc 0)
    (tms-mem-write16 cpu (logand (+ ms-wp 30) #xFFFE) old-st 0))
  nil)

;;; ---- System-Mode Reset, Step & Run (compile-time per-model specialization) -

(defun tms-reset-sys-common (cpu)
  "Reset TMS9900 family state into Supervisor system mode (loads Reset WP/PC from vector #x0000/#x0002)."
  (declare (type tms9900 cpu))
  (setf (tms9900-sys-mode cpu) 1
        (tms9900-mapper-en cpu) 0
        (tms9900-ms-en cpu) 0
        (tms9900-ms-active cpu) 0
        (tms9900-ms-opcode cpu) 0
        (tms9900-lds-pend cpu) 0
        (tms9900-ldd-pend cpu) 0
        (tms9900-irq-mask cpu) 0
        (tms9900-irq-pend cpu) 0
        (tms9900-irq-level cpu) 15
        (tms9900-trap-cause cpu) +trap-none+
        (tms9900-fault-addr cpu) 0
        (tms9900-dec-latch cpu) 0
        (tms9900-dec-val cpu) 0
        (tms9900-dec-en cpu) 0
        (tms9900-cru-flags cpu) 0
        (tms9900-idle cpu) 0
        (tms9900-cycles cpu) 0
        (tms9900-exc cpu) 0
        (tms9900-refused cpu) 0
        (tms9900-st cpu) 0)
  (dotimes (f 2)
    (dotimes (p 16)
      (tms9900-map-set cpu f p p 0 1)))
  (let ((wp (logand (tms-mem-read16 cpu 0 0) #xFFFE))
        (pc (logand (tms-mem-read16 cpu 2 0) #xFFFE)))
    (declare (type u16 wp pc))
    (setf (tms9900-wp cpu) wp
          (tms9900-pc cpu) pc
          (tms9900-npc cpu) pc))
  nil)

(defmacro define-tms9900-sys-model (m)
  (let* ((reset-fn (intern (format nil "~A-RESET-SYS" (symbol-name m)) :isa.tms9900))
         (step-fn  (intern (format nil "~A-STEP-SYS" (symbol-name m)) :isa.tms9900))
         (run-fn   (intern (format nil "~A-RUN-SYS" (symbol-name m)) :isa.tms9900))
         (has-9995  (model-prop m :has-9995))
         (has-99000 (model-prop m :has-99000))
         (has-dec   (model-prop m :has-dec)))
    `(progn
       (defun ,reset-fn (cpu)
         (declare (type tms9900 cpu))
         (tms-reset-sys-common cpu))
       (defun ,step-fn (cpu)
         "Execute one system-mode instruction specialized at compile time for model."
         (declare (type tms9900 cpu))
         ,@(when has-dec '((tms-tick-decrementer cpu)))
         (let ((ic (tms-check-irq-sys cpu)))
           (declare (type u32 ic))
           (when (> ic 0)
             (setf (tms9900-npc cpu) (tms9900-pc cpu))
             (return-from ,step-fn ic)))
         (when (/= (tms9900-idle cpu) 0)
           (setf (tms9900-cycles cpu) (wrap 64 (+ (tms9900-cycles cpu) 6)))
           (return-from ,step-fn 6))
         (let* ((start-pc (logand (tms9900-pc cpu) #xFFFE))
                (op (tms-mem-read16 cpu start-pc 0))
                (cyc 0)
                (xdepth 0))
           (declare (type u16 start-pc op) (type u32 cyc xdepth))
           (when (/= (tms9900-exc cpu) 0)
             (setf (tms9900-exc cpu) 0)
             (tms-deliver-irq-level cpu 2)
             (setf (tms9900-npc cpu) (tms9900-pc cpu))
             (return-from ,step-fn 22))
           (setf (tms9900-pc cpu) (logand (+ start-pc 2) #xFFFE))
           (loop while (and (= (tms9900-exc cpu) 0) (= (logand op #xFFC0) #x0480) (< xdepth 4)) do
             (let* ((ts (logand (ash op -4) 3))
                    (s (logand op #x0F))
                    (ea (tms-ea cpu ts s 2)))
               (declare (type u32 ts s ea))
               (when (/= (tms9900-exc cpu) 0) (return))
               (setq op (tms-mem-read16 cpu ea 0)
                     cyc (+ cyc 8)
                     xdepth (+ xdepth 1))))
           (when (= (tms9900-exc cpu) 0)
             (setq cyc (+ cyc (tms9900-execute cpu op))))
           (unless (or (= (logand op #xFFC0) #x0780) (= (logand op #xFFC0) #x07C0))
             (setf (tms9900-lds-pend cpu) 0
                   (tms9900-ldd-pend cpu) 0))
           (cond
             ,@(when has-9995
                 `(((or (= (tms9900-exc cpu) +exc-mid+) (= (tms9900-exc cpu) +exc-refused+))
                    (setf (tms9900-exc cpu) 0
                          (tms9900-refused cpu) 0)
                    ,(if has-99000
                         '(if (and (/= (tms9900-ms-en cpu) 0)
                                   (= (tms9900-ms-active cpu) 0))
                              (tms-enter-macrostore cpu op)
                              (progn
                                (setf (tms9900-trap-cause cpu) +trap-mid+
                                      (tms9900-fault-addr cpu) start-pc)
                                (tms-deliver-irq-level cpu 2)))
                         '(progn
                            (setf (tms9900-trap-cause cpu) +trap-mid+
                                  (tms9900-fault-addr cpu) start-pc)
                            (tms-deliver-irq-level cpu 2))))))
             ((or (= (tms9900-exc cpu) +exc-priv+) (= (tms9900-exc cpu) +exc-map+))
              (setf (tms9900-exc cpu) 0
                    (tms9900-pc cpu) start-pc)
              (tms-deliver-irq-level cpu 2))
             ,@(when has-9995
                 '(((and (/= (logand (tms9900-st cpu) +st-ovie+) 0)
                         (/= (logand (tms9900-st cpu) +st-ov+) 0))
                    (setf (tms9900-trap-cause cpu) +trap-ovf+
                          (tms9900-fault-addr cpu) start-pc)
                    (tms-deliver-irq-level cpu 2)))))
           (setf (tms9900-npc cpu) (tms9900-pc cpu)
                 (tms9900-cycles cpu) (wrap 64 (+ (tms9900-cycles cpu) cyc)))
           cyc))
       (define-isa-run-loop ,run-fn :state tms9900 :step ,step-fn :max-type u32
         :while (and (= (tms9900-exc cpu) 0) (= (tms9900-idle cpu) 0))))))

(define-tms9900-sys-model tms9900)
(define-tms9900-sys-model tms9995)
(define-tms9900-sys-model tms99000)
