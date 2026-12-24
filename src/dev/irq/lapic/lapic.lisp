;;;; lapic.lisp - a local APIC in xAPIC mode: ID, TPR, PPR, EOI, SVR, IRR, ISR, TMR, the LVT, the timer, the ICR.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [SDM3] (Intel SDM Vol. 3, 325384-093US) chapter 13, "Advanced
;;;; Programmable Interrupt Controller (APIC)": the register map of Table
;;;; 13-1 (4 KiB, a register each 16 bytes), the priorities of 13.8.3 (a
;;;; vector is given to the processor when its class, bits 7:4, is above
;;;; PPR's; PPR is TPR or ISR's highest class, the larger), the timer of
;;;; 13.5.4 (one-shot and periodic, the divide configuration of Figure
;;;; 13-10; TSC-deadline is refused), the end of interrupt of 13.8.5 (the
;;;; highest ISR bit cleared; a level-triggered vector's EOI goes on to the
;;;; I/O APICs, LAPIC-TAKE-EOI).
;;;;
;;;; One processor: an IPI (the ICR, 13.6.1) with the shorthand "self", or
;;;; a fixed one to this APIC's ID, is taken here; INIT and SIPI to others
;;;; and the rest are counted for the machine (LAPIC-TAKE-IPI) and go
;;;; nowhere. The timer counts the machine's bus ticks (LAPIC-ADVANCE
;;;; takes NOW). LINT0 in ExtINT delivery is the 8259's INTR
;;;; (LAPIC-EXTINT-P, the machine's to route); with the APIC software
;;;; disabled (SVR bit 8 clear) every LVT entry is masked and LINT0 passes
;;;; the 8259 through (13.4.7.2 *unverified*).

(in-package :dev.irq.lapic)

(defconstant +rf-deadline+ 0)
(defconstant +rf-ipi+ 1)
(defconstant +version+ #x00050014)   ; version 14h, 6 LVT entries (max LVT 5): a P6-family xAPIC *unverified*

(defstruct (lapic (:include dev) (:conc-name lapic-))
  (id 0 :type u32)
  (tpr 0 :type u32) (ldr 0 :type u32) (dfr #xFFFFFFFF :type u32) (svr #xFF :type u32) (esr 0 :type u32)
  (icrlo 0 :type u32) (icrhi 0 :type u32)
  (lvt (make-array 7 :element-type 'u32 :initial-element #x10000) :type (simple-array u32 (7)))  ; CMCI, timer, thermal, perf, LINT0, LINT1, error
  (irr (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (isr (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (tmr (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (initial 0 :type u32) (divide 0 :type u32)
  (tstart 0 :type u64)       ; the tick the count began
  (tfired 0 :type u64)       ; periods fired since TSTART
  (now 0 :type u64)
  (eoi 0 :type u32)          ; a level-triggered vector + 256 whose EOI the I/O APICs are told, 0 none
  (ipi 0 :type u32))         ; the last ICR low word sent nowhere + 1

(defmacro lvt-ref (l n) `(aref (lapic-lvt ,l) ,n))   ; 0 CMCI, 1 timer, 2 thermal, 3 perf, 4 LINT0, 5 LINT1, 6 error

(defun lapic-reset (l id)
  "the APIC at power-on, its ID ID ([SDM3] 13.4.7.1)"
  (declare (type lapic l) (type u32 id))
  (setf (lapic-id l) id (lapic-tpr l) 0 (lapic-ldr l) 0 (lapic-dfr l) #xFFFFFFFF (lapic-svr l) #xFF (lapic-esr l) 0
        (lapic-icrlo l) 0 (lapic-icrhi l) 0 (lapic-initial l) 0 (lapic-divide l) 0 (lapic-tstart l) 0 (lapic-tfired l) 0
        (lapic-eoi l) 0 (lapic-ipi l) 0)
  (dotimes (k 7) (setf (lvt-ref l k) #x10000))
  (dotimes (k 8) (setf (aref (lapic-irr l) k) 0 (aref (lapic-isr l) k) 0 (aref (lapic-tmr l) k) 0))
  nil)

(defun lapic-enabled-p (l) (declare (type lapic l)) (logbitp 8 (lapic-svr l)))

(defun lapic-extint-p (l)
  "the 8259's INTR reaches the processor through LINT0: the APIC software disabled, or LINT0 unmasked in ExtINT mode"
  (declare (type lapic l))
  (or (not (lapic-enabled-p l))
      (and (not (logbitp 16 (lvt-ref l 4))) (= (ldb (byte 3 8) (lvt-ref l 4)) 7))))

(defun highest-bit (a)
  "the highest vector set in the 256-bit array A, or -1"
  (declare (type (simple-array u32 (8)) a))
  (let ((r -1))
    (declare (type (signed-byte 32) r))
    (loop for k from 7 downto 0
          do (when (and (< r 0) (/= (aref a k) 0))
               (setq r (+ (* 32 k) (- (integer-length (aref a k)) 1)))))
    r))

(defun ppr (l)
  (declare (type lapic l))
  (let ((isrv (highest-bit (lapic-isr l))))
    (declare (type (signed-byte 32) isrv))
    (if (>= (logand (lapic-tpr l) #xF0) (logand (max isrv 0) #xF0)) (logand (lapic-tpr l) #xFF) (logand isrv #xF0))))

(defun lapic-accept (l v level)
  "vector V arrives (a fixed delivery), LEVEL 1 when level triggered"
  (declare (type lapic l) (type u32 v level))
  (when (>= v 16)
    (let ((k (ash v -5)) (b (ash 1 (logand v 31))))
      (declare (type u32 k b))
      (setf (aref (lapic-irr l) k) (logior (aref (lapic-irr l) k) b))
      (setf (aref (lapic-tmr l) k) (if (= level 1) (logior (aref (lapic-tmr l) k) b)
                                       (logand (aref (lapic-tmr l) k) (wrap 32 (lognot b)))))))
  nil)

(defun lapic-pending (l)
  "the vector the APIC gives the processor now, or -1"
  (declare (type lapic l))
  (let ((v (highest-bit (lapic-irr l))))
    (declare (type (signed-byte 32) v))
    (if (and (>= v 0) (lapic-enabled-p l) (> (logand v #xF0) (logand (ppr l) #xF0))) v -1)))

(defun lapic-ack (l v)
  "the processor takes vector V (from LAPIC-PENDING): IRR to ISR"
  (declare (type lapic l) (type u32 v))
  (let ((k (ash v -5)) (b (ash 1 (logand v 31))))
    (declare (type u32 k b))
    (setf (aref (lapic-irr l) k) (logand (aref (lapic-irr l) k) (wrap 32 (lognot b)))
          (aref (lapic-isr l) k) (logior (aref (lapic-isr l) k) b)))
  nil)

(defun lapic-take-eoi (l)
  "a level-triggered vector + 256 whose EOI the I/O APICs are to be told, or 0"
  (declare (type lapic l))
  (prog1 (lapic-eoi l) (setf (lapic-eoi l) 0)))

(defun lapic-take-ipi (l)
  "the last ICR low word sent to no processor + 1, or 0"
  (declare (type lapic l))
  (prog1 (lapic-ipi l) (setf (lapic-ipi l) 0)))

(defun eoi (l)
  (declare (type lapic l))
  (let ((v (highest-bit (lapic-isr l))))
    (declare (type (signed-byte 32) v))
    (when (>= v 0)
      (let ((k (ash v -5)) (b (ash 1 (logand v 31))))
        (declare (type u32 k b))
        (setf (aref (lapic-isr l) k) (logand (aref (lapic-isr l) k) (wrap 32 (lognot b))))
        (when (/= (logand (aref (lapic-tmr l) k) b) 0) (setf (lapic-eoi l) (+ v 256))))))
  nil)

;;; ---- the timer ([SDM3] 13.5.4) ----------------------------------------------------------------

(defun shift (l)
  "the divide configuration as a shift: 0 (divide by 1) to 7 (by 128)"
  (declare (type lapic l))
  (let ((d (logior (logand (lapic-divide l) 3) (ash (logand (lapic-divide l) 8) -1))))
    (declare (type u32 d))
    (if (= d 7) 0 (+ d 1))))

(defun timer-mode (l) (declare (type lapic l)) (ldb (byte 2 17) (lvt-ref l 1)))

(defun counted (l now)
  "the timer's counts since its start"
  (declare (type lapic l) (type u64 now))
  (ash (if (> now (lapic-tstart l)) (- now (lapic-tstart l)) 0) (- (shift l))))

(defun current (l now)
  (declare (type lapic l) (type u64 now))
  (let ((n (lapic-initial l)) (c (counted l now)))
    (declare (type u32 n) (type u64 c))
    (cond ((= n 0) 0)
          ((= (timer-mode l) 1) (- n (mod c n)))
          ((>= c n) 0)
          (t (- n c)))))

(defun lapic-advance (l now)
  "the timer at NOW (bus ticks): its vector into IRR for each period ended, unless masked"
  (declare (type lapic l) (type u64 now))
  (setf (lapic-now l) now)
  (let ((n (lapic-initial l)))
    (declare (type u32 n))
    (when (> n 0)
      (let* ((c (counted l now)) (k (if (= (timer-mode l) 1) (floor c n) (if (>= c n) 1 0))))
        (declare (type u64 c k))
        (when (> k (lapic-tfired l))
          (setf (lapic-tfired l) k)
          (unless (or (logbitp 16 (lvt-ref l 1)) (not (lapic-enabled-p l)))
            (lapic-accept l (logand (lvt-ref l 1) #xFF) 0))))))
  nil)

(defun lapic-next-event (l)
  "bus ticks from the last NOW to the timer's next expiry, or #xFFFFFFFF"
  (declare (type lapic l))
  (let ((n (lapic-initial l)))
    (declare (type u32 n))
    (if (or (= n 0) (logbitp 16 (lvt-ref l 1)) (and (/= (timer-mode l) 1) (> (lapic-tfired l) 0)))
        #xFFFFFFFF
        (let* ((c (counted l (lapic-now l))) (left (- n (mod c n))))
          (declare (type u64 c left))
          (min #xFFFFFFFF (ash left (shift l)))))))

;;; ---- the registers (Table 13-1) ------------------------------------------------------------------

(defun send-ipi (l lo)
  "the ICR written: its low word LO starts the IPI ([SDM3] 13.6.1)"
  (declare (type lapic l) (type u32 lo))
  (let ((mode (ldb (byte 3 8) lo)) (short (ldb (byte 2 18) lo)) (dest (ldb (byte 8 24) (lapic-icrhi l))))
    (declare (type u32 mode short dest))
    (if (and (= mode 0) (or (= short 1) (= short 2) (and (= short 0) (= dest (lapic-id l)))))
        (lapic-accept l (logand lo #xFF) 0)
        (setf (lapic-ipi l) (+ lo 1))))
  nil)

;; a register every 16 bytes
(defdevice xapic :size #x1000 :state (lapic l :declared t))
(defdevreg xapic id #x20 :keep 0 :read (ash (lapic-id l) 24) :write ((setf (lapic-id l) (ldb (byte 8 24) v))))
(defdevreg xapic version #x30 :access :ro :read +version+)
(defdevreg xapic tpr #x80 :place (lapic-tpr l) :keep #xFF)
(defdevreg xapic ppr #xA0 :access :ro :read (ppr l))
(defdevreg xapic eoi #xB0 :access :wo :keep 0 :write ((eoi l)))
(defdevreg xapic ldr #xD0 :place (lapic-ldr l) :keep #xFF000000)
(defdevreg xapic dfr #xE0 :place (lapic-dfr l) :write ((setf (lapic-dfr l) (logior v #x0FFFFFFF))))
(defdevreg xapic svr #xF0 :place (lapic-svr l) :keep #x13FF
  :write ((unless (logbitp 8 v) (dotimes (k 7) (setf (lvt-ref l k) (logior (lvt-ref l k) #x10000))))))
(defdevreg xapic isr (#x100 :count 8 :stride #x10) :access :ro :place (aref (lapic-isr l) i))
(defdevreg xapic tmr (#x180 :count 8 :stride #x10) :access :ro :place (aref (lapic-tmr l) i))
(defdevreg xapic irr (#x200 :count 8 :stride #x10) :access :ro :place (aref (lapic-irr l) i))
(defdevreg xapic esr #x280 :place (lapic-esr l) :keep 0)
(defdevreg xapic lvt-cmci #x2F0 :place (lvt-ref l 0))
(defdevreg xapic icr-low #x300 :place (lapic-icrlo l) :keep #xFFFFEFFF :write ((send-ipi l v)))
(defdevreg xapic icr-high #x310 :place (lapic-icrhi l))
;; the timer, thermal, performance, LINT0, LINT1 and error entries: masked while the APIC is software disabled
(defdevreg xapic lvt (#x320 :count 6 :stride #x10) :place (lvt-ref l (+ 1 i))
  :write ((when (and (= i 0) (= (ldb (byte 2 17) v) 2))
            (dev-refuse l +rf-deadline+ "lapic: the TSC-deadline timer mode is not described"))
          (unless (lapic-enabled-p l) (setf (lvt-ref l (+ 1 i)) (logior v #x10000)))))
(defdevreg xapic initial-count #x380 :place (lapic-initial l)
  :write ((setf (lapic-tstart l) (lapic-now l) (lapic-tfired l) 0)))
(defdevreg xapic current-count #x390 :access :ro :read (current l (lapic-now l)))
(defdevreg xapic divide #x3E0 :place (lapic-divide l) :keep #xB)
(define-device-access xapic :read xapic-read :write xapic-write)

(defun lapic-read (l off)
  "the register at byte offset OFF (0-FFFh) of the APIC's window"
  (declare (type lapic l) (type u32 off))
  (xapic-read l (logand off #xFF0)))

(defun lapic-write (l off v)
  "the register at byte offset OFF written V"
  (declare (type lapic l) (type u32 off v))
  (xapic-write l (logand off #xFF0) v))
