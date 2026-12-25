;;;; mpic.lisp - OpenPIC 1.2 / Freescale PowerPC MPIC interrupt controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [OPENPIC] (OpenPIC Register Interface Specification 1.2) and [MPIC]
;;;; (Freescale MPC85xx / QorIQ MPIC Reference Manual):
;;;;   01000h          FRR       Feature Reporting Register (RO: sources, CPUs, version 2)
;;;;   01020h          GCR       Global Configuration (bit 31 RST self-clearing, bit 29 M mode)
;;;;   01080h          VIR       Vendor Identification Register (RO)
;;;;   01090h          PIR       Processor Initialization Register
;;;;   010A0h..010D0h  IPIVPR0-3 IPI Vector/Priority (MSK 31, ACT 30 RO, PRI 19:16, VEC 7:0)
;;;;   010E0h          SVR       Spurious Vector Register (default FFh)
;;;;   010F0h          TFRR      Timer Frequency Reporting Register
;;;;   01100h + T*40h  GTCCR, GTBCR (+10h), GTVPR (+20h), GTDR (+30h) for global timers 0..3
;;;;   10000h + S*20h  IVPR[S], IDR[S] (+10h) for interrupt sources 0..63
;;;;   20000h + C*1000h Per-CPU C (0..3):
;;;;                     +40h..+70h IPIDR0-3 (WO), +80h CTPR, +90h WHOAMI (RO),
;;;;                     +A0h IACK (RO, read-acts), +B0h EOI (WO)
;;;;
;;;; Priority 0 disables an interrupt; priorities 1..15 are valid (higher number
;;;; is higher priority). An interrupt is deliverable to CPU C when unmasked,
;;;; targeting C, pending, not active, and its priority strictly exceeds both
;;;; CTPR[C] and the highest in-service priority on CPU C. Ties break by lowest
;;;; internal ID (sources 0..63, timers 64..67, IPIs 68..71).
;;;;
;;;; Register byte order is little-endian per OpenPIC 1.2; Freescale big-endian
;;;; MPIC boards byte-swap on the bus bridge *(unverified)*.

(in-package :dev.irq.mpic)

(defconstant +mpic-cpus+ 4)
(defconstant +mpic-sources+ 64)
(defconstant +mpic-timers+ 4)
(defconstant +mpic-ipis+ 4)
(defconstant +mpic-depth+ 16)
(defconstant +mpic-tmr-base+ 64)
(defconstant +mpic-ipi-base+ 68)
(defconstant +mpic-none+ #xFFFFFFFF)

(defstruct (mpic (:include dev) (:conc-name mpic-))
  (gcr 0 :type u32)
  (pir 0 :type u32)
  (svr #xFF :type u32)
  (tfrr 0 :type u32)
  ;; Interrupt sources 0..63
  (src-vpr (make-array +mpic-sources+ :element-type 'u32 :initial-element #x80000000)
   :type (simple-array u32 (64)))
  (src-dr (make-array +mpic-sources+ :element-type 'u32 :initial-element 1)
   :type (simple-array u32 (64)))
  (src-line (make-array +mpic-sources+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (64)))
  (src-pend (make-array +mpic-sources+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (64)))
  (src-act (make-array +mpic-sources+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (64)))
  ;; Global timers 0..3
  (tmr-ccr (make-array +mpic-timers+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (4)))
  (tmr-bcr (make-array +mpic-timers+ :element-type 'u32 :initial-element #x80000000)
   :type (simple-array u32 (4)))
  (tmr-vpr (make-array +mpic-timers+ :element-type 'u32 :initial-element #x80000000)
   :type (simple-array u32 (4)))
  (tmr-dr (make-array +mpic-timers+ :element-type 'u32 :initial-element 1)
   :type (simple-array u32 (4)))
  (tmr-pend (make-array +mpic-timers+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (4)))
  (tmr-act (make-array +mpic-timers+ :element-type 'u8 :initial-element 0)
   :type (simple-array u8 (4)))
  ;; IPIs 0..3 (per-CPU 4-bit masks for pending & active)
  (ipi-vpr (make-array +mpic-ipis+ :element-type 'u32 :initial-element #x80000000)
   :type (simple-array u32 (4)))
  (ipi-pend (make-array +mpic-cpus+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (4)))
  (ipi-act (make-array +mpic-cpus+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (4)))
  ;; Per-CPU task priority & in-service stack
  (ctpr (make-array +mpic-cpus+ :element-type 'u32 :initial-element #xF)
   :type (simple-array u32 (4)))
  (stack-id (make-array 64 :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (64)))         ; cpu * 16 + d
  (stack-pri (make-array 64 :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (64)))
  (depth (make-array +mpic-cpus+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (4)))
  (cpu-out 0 :type u32))

(defun mpic-src-asserted-p (m s)
  "Whether source S's physical input is asserted according to polarity bit P (23)."
  (declare (type mpic m) (type u32 s))
  (let ((lvl (/= (aref (mpic-src-line m) s) 0))
        (pol (logbitp 23 (aref (mpic-src-vpr m) s))))
    (if pol lvl (not lvl))))

(defun mpic-src-pending-p (m s)
  (declare (type mpic m) (type u32 s))
  (if (logbitp 22 (aref (mpic-src-vpr m) s))
      (or (/= (aref (mpic-src-pend m) s) 0) (mpic-src-asserted-p m s))
      (/= (aref (mpic-src-pend m) s) 0)))

(defun mpic-cpu-running-pri (m cpu)
  (declare (type mpic m) (type u32 cpu))
  (let ((d (aref (mpic-depth m) cpu)))
    (declare (type u32 d))
    (if (= d 0) 0 (aref (mpic-stack-pri m) (+ (ash cpu 4) (- d 1))))))

(defun mpic-cpu-best (m cpu)
  "Best deliverable internal ID for CPU (0..63 src, 64..67 timer, 68..71 IPI), or +MPIC-NONE+."
  (declare (type mpic m) (type u32 cpu))
  (let* ((ctpr (aref (mpic-ctpr m) cpu))
         (rpri (mpic-cpu-running-pri m cpu))
         (min-pri (if (> ctpr rpri) ctpr rpri))
         (best-id +mpic-none+)
         (best-pri min-pri))
    (declare (type u32 ctpr rpri min-pri best-id best-pri))
    ;; Sources 0..63
    (dotimes (s +mpic-sources+)
      (let ((vpr (aref (mpic-src-vpr m) s)))
        (declare (type u32 vpr))
        (when (and (not (logbitp 31 vpr))
                   (logbitp cpu (aref (mpic-src-dr m) s))
                   (= (aref (mpic-src-act m) s) 0)
                   (mpic-src-pending-p m s))
          (let ((pri (ldb (byte 4 16) vpr)))
            (declare (type u32 pri))
            (when (> pri best-pri)
              (setq best-id s best-pri pri))))))
    ;; Global timers 0..3
    (dotimes (k +mpic-timers+)
      (let ((vpr (aref (mpic-tmr-vpr m) k)))
        (declare (type u32 vpr))
        (when (and (not (logbitp 31 vpr))
                   (logbitp cpu (aref (mpic-tmr-dr m) k))
                   (= (aref (mpic-tmr-act m) k) 0)
                   (/= (aref (mpic-tmr-pend m) k) 0))
          (let ((pri (ldb (byte 4 16) vpr)))
            (declare (type u32 pri))
            (when (> pri best-pri)
              (setq best-id (+ +mpic-tmr-base+ k) best-pri pri))))))
    ;; IPIs 0..3
    (let ((ipend (aref (mpic-ipi-pend m) cpu))
          (iact (aref (mpic-ipi-act m) cpu)))
      (declare (type u32 ipend iact))
      (dotimes (k +mpic-ipis+)
        (let ((vpr (aref (mpic-ipi-vpr m) k)))
          (declare (type u32 vpr))
          (when (and (not (logbitp 31 vpr))
                     (logbitp k ipend)
                     (not (logbitp k iact)))
            (let ((pri (ldb (byte 4 16) vpr)))
              (declare (type u32 pri))
              (when (> pri best-pri)
                (setq best-id (+ +mpic-ipi-base+ k) best-pri pri)))))))
    best-id))

(defun mpic-update (m)
  (declare (type mpic m))
  (let ((out 0))
    (declare (type u32 out))
    (dotimes (c +mpic-cpus+)
      (when (/= (mpic-cpu-best m c) +mpic-none+)
        (setq out (logior out (wrap 32 (ash 1 c))))))
    (setf (mpic-cpu-out m) out
          (dev-irq m) out))
  nil)

(defun mpic-iack (m cpu)
  "Acknowledge highest-priority deliverable interrupt on CPU; returns vector or SVR."
  (declare (type mpic m) (type u32 cpu))
  (let ((id (mpic-cpu-best m cpu)))
    (declare (type u32 id))
    (if (= id +mpic-none+)
        (mpic-svr m)
        (let ((vec 0) (pri 0))
          (declare (type u32 vec pri))
          (cond ((< id +mpic-tmr-base+)
                 (let ((vpr (aref (mpic-src-vpr m) id)))
                   (declare (type u32 vpr))
                   (setq vec (logand vpr #xFF) pri (ldb (byte 4 16) vpr))
                   (setf (aref (mpic-src-pend m) id) 0
                         (aref (mpic-src-act m) id) 1)))
                ((< id +mpic-ipi-base+)
                 (let* ((k (- id +mpic-tmr-base+))
                        (vpr (aref (mpic-tmr-vpr m) k)))
                   (declare (type u32 k vpr))
                   (setq vec (logand vpr #xFF) pri (ldb (byte 4 16) vpr))
                   (setf (aref (mpic-tmr-pend m) k) 0
                         (aref (mpic-tmr-act m) k) 1)))
                (t
                 (let* ((k (- id +mpic-ipi-base+))
                        (vpr (aref (mpic-ipi-vpr m) k))
                        (bit (wrap 32 (ash 1 k))))
                   (declare (type u32 k vpr bit))
                   (setq vec (logand vpr #xFF) pri (ldb (byte 4 16) vpr))
                   (setf (aref (mpic-ipi-pend m) cpu) (logand (aref (mpic-ipi-pend m) cpu) (wrap 32 (lognot bit)))
                         (aref (mpic-ipi-act m) cpu) (logior (aref (mpic-ipi-act m) cpu) bit)))))
          (let ((d (aref (mpic-depth m) cpu)))
            (declare (type u32 d))
            (when (< d +mpic-depth+)
              (setf (aref (mpic-stack-id m) (+ (ash cpu 4) d)) id
                    (aref (mpic-stack-pri m) (+ (ash cpu 4) d)) pri
                    (aref (mpic-depth m) cpu) (+ d 1))))
          (mpic-update m)
          vec))))

(defun mpic-eoi (m cpu)
  "End of interrupt for CPU: pop highest-priority in-service interrupt and clear ACT."
  (declare (type mpic m) (type u32 cpu))
  (let ((d (aref (mpic-depth m) cpu)))
    (declare (type u32 d))
    (when (> d 0)
      (let* ((nd (- d 1))
             (id (aref (mpic-stack-id m) (+ (ash cpu 4) nd))))
        (declare (type u32 nd id))
        (setf (aref (mpic-depth m) cpu) nd)
        (cond ((< id +mpic-tmr-base+)
               (setf (aref (mpic-src-act m) id) 0))
              ((< id +mpic-ipi-base+)
               (setf (aref (mpic-tmr-act m) (- id +mpic-tmr-base+)) 0))
              (t
               (let ((bit (wrap 32 (ash 1 (- id +mpic-ipi-base+)))))
                 (declare (type u32 bit))
                 (setf (aref (mpic-ipi-act m) cpu)
                       (logand (aref (mpic-ipi-act m) cpu) (wrap 32 (lognot bit)))))))
        (mpic-update m))))
  nil)

(defun mpic-reset (m)
  (declare (type mpic m))
  (dev-reset m)
  (setf (mpic-gcr m) 0
        (mpic-pir m) 0
        (mpic-svr m) #xFF
        (mpic-tfrr m) 0
        (mpic-cpu-out m) 0)
  (dotimes (s +mpic-sources+)
    (setf (aref (mpic-src-vpr m) s) #x80000000
          (aref (mpic-src-dr m) s) 1
          (aref (mpic-src-line m) s) 0
          (aref (mpic-src-pend m) s) 0
          (aref (mpic-src-act m) s) 0))
  (dotimes (k +mpic-timers+)
    (setf (aref (mpic-tmr-ccr m) k) 0
          (aref (mpic-tmr-bcr m) k) #x80000000
          (aref (mpic-tmr-vpr m) k) #x80000000
          (aref (mpic-tmr-dr m) k) 1
          (aref (mpic-tmr-pend m) k) 0
          (aref (mpic-tmr-act m) k) 0))
  (dotimes (k +mpic-ipis+)
    (setf (aref (mpic-ipi-vpr m) k) #x80000000))
  (dotimes (c +mpic-cpus+)
    (setf (aref (mpic-ipi-pend m) c) 0
          (aref (mpic-ipi-act m) c) 0
          (aref (mpic-ctpr m) c) #xF
          (aref (mpic-depth m) c) 0))
  nil)

(defun mpic-read-src-vpr (m s)
  (declare (type mpic m) (type u32 s))
  (let ((v (aref (mpic-src-vpr m) s)))
    (declare (type u32 v))
    (if (or (/= (aref (mpic-src-act m) s) 0) (mpic-src-pending-p m s))
        (logior v #x40000000)
        (logand v #xBFFFFFFF))))

(defun mpic-read-tmr-vpr (m k)
  (declare (type mpic m) (type u32 k))
  (let ((v (aref (mpic-tmr-vpr m) k)))
    (declare (type u32 v))
    (if (or (/= (aref (mpic-tmr-act m) k) 0) (/= (aref (mpic-tmr-pend m) k) 0))
        (logior v #x40000000)
        (logand v #xBFFFFFFF))))

(defun mpic-read-ipi-vpr (m k)
  (declare (type mpic m) (type u32 k))
  (let ((v (aref (mpic-ipi-vpr m) k))
        (busy nil))
    (declare (type u32 v))
    (dotimes (c +mpic-cpus+)
      (when (or (logbitp k (aref (mpic-ipi-pend m) c))
                (logbitp k (aref (mpic-ipi-act m) c)))
        (setq busy t)))
    (if busy (logior v #x40000000) (logand v #xBFFFFFFF))))

(defun mpic-write-gcr (m written mask)
  (declare (type mpic m) (type u32 written mask))
  (let ((val (dev-merge (mpic-gcr m) written mask)))
    (declare (type u32 val))
    (if (logbitp 31 val)
        (mpic-reset m)
        (setf (mpic-gcr m) (logand val #x20000000))))
  nil)

(defun mpic-write-gtbcr (m k written mask)
  (declare (type mpic m) (type u32 k written mask))
  (let* ((old (aref (mpic-tmr-bcr m) k))
         (val (dev-merge old written mask)))
    (declare (type u32 old val))
    (setf (aref (mpic-tmr-bcr m) k) val)
    ;; Reload current count when transitioning CI 1->0 or writing base count while inhibited
    (when (or (logbitp 31 old) (not (logbitp 31 val)))
      (setf (aref (mpic-tmr-ccr m) k)
            (logior (logand (aref (mpic-tmr-ccr m) k) #x80000000)
                    (logand val #x7FFFFFFF)))))
  nil)

(defun mpic-dispatch-ipi (m ipi-idx targets)
  (declare (type mpic m) (type u32 ipi-idx targets))
  (let ((bit (wrap 32 (ash 1 ipi-idx))))
    (declare (type u32 bit))
    (dotimes (c +mpic-cpus+)
      (when (logbitp c targets)
        (setf (aref (mpic-ipi-pend m) c) (logior (aref (mpic-ipi-pend m) c) bit))))
    (mpic-update m))
  nil)

(defdevice mpic :size #x40000 :width 32 :order :le :lanes t :state (mpic m :declared t))

(defdevreg mpic frr    #x01000 :access :ro
  :read (logior (ash (- +mpic-sources+ 1) 16) (ash (- +mpic-cpus+ 1) 8) #x02))
(defdevreg mpic gcr    #x01020 :keep 0 :read (mpic-gcr m) :write ((mpic-write-gcr m written mask)))
(defdevreg mpic vir    #x01080 :access :ro :read 0)
(defdevreg mpic pir    #x01090 :place (mpic-pir m) :keep #xF)
(defdevreg mpic ipivpr (#x010A0 :count 4 :stride #x10) :keep 0
  :read (mpic-read-ipi-vpr m i)
  :write ((setf (aref (mpic-ipi-vpr m) i) (logand (dev-merge (aref (mpic-ipi-vpr m) i) written mask) #x800F00FF))
          (mpic-update m)))
(defdevreg mpic svr    #x010E0 :place (mpic-svr m) :keep #xFFFF)
(defdevreg mpic tfrr   #x010F0 :place (mpic-tfrr m))

(defdevreg mpic gtccr  (#x01100 :count 4 :stride #x40) :access :ro :moves t :read (aref (mpic-tmr-ccr m) i))
(defdevreg mpic gtbcr  (#x01110 :count 4 :stride #x40) :keep 0
  :read (aref (mpic-tmr-bcr m) i) :write ((mpic-write-gtbcr m i written mask)))
(defdevreg mpic gtvpr  (#x01120 :count 4 :stride #x40) :keep 0
  :read (mpic-read-tmr-vpr m i)
  :write ((setf (aref (mpic-tmr-vpr m) i) (logand (dev-merge (aref (mpic-tmr-vpr m) i) written mask) #x800F00FF))
          (mpic-update m)))
(defdevreg mpic gtdr   (#x01130 :count 4 :stride #x40) :keep 0
  :read (aref (mpic-tmr-dr m) i)
  :write ((setf (aref (mpic-tmr-dr m) i) (logand (dev-merge (aref (mpic-tmr-dr m) i) written mask) #xF))
          (mpic-update m)))

(defdevreg mpic ivpr   (#x10000 :count 64 :stride #x20) :keep 0
  :read (mpic-read-src-vpr m i)
  :write ((setf (aref (mpic-src-vpr m) i) (logand (dev-merge (aref (mpic-src-vpr m) i) written mask) #x80CF00FF))
          (mpic-update m)))
(defdevreg mpic idr    (#x10010 :count 64 :stride #x20) :keep 0
  :read (aref (mpic-src-dr m) i)
  :write ((setf (aref (mpic-src-dr m) i) (logand (dev-merge (aref (mpic-src-dr m) i) written mask) #xF))
          (mpic-update m)))

(defdevreg mpic ipidr  (#x20040 :count (4 4) :stride (#x10 #x1000)) :access :wo :keep 0
  :write ((mpic-dispatch-ipi m i0 (logand written #xF))))
(defdevreg mpic ctpr   (#x20080 :count 4 :stride #x1000) :keep 0
  :read (aref (mpic-ctpr m) i)
  :write ((setf (aref (mpic-ctpr m) i) (logand (dev-merge (aref (mpic-ctpr m) i) written mask) #xF))
          (mpic-update m)))
(defdevreg mpic whoami (#x20090 :count 4 :stride #x1000) :access :ro :read i)
(defdevreg mpic iack   (#x200A0 :count 4 :stride #x1000) :access :ro :read (mpic-iack m i) :read-acts t)
(defdevreg mpic eoi    (#x200B0 :count 4 :stride #x1000) :access :wo :keep 0 :write ((mpic-eoi m i)))

(define-device-access mpic)

(defun mpic-set-irq (m src level)
  "Drive external/internal interrupt source SRC (0..63) to LEVEL (0 or 1)."
  (declare (type mpic m) (type u32 src level))
  (when (< src +mpic-sources+)
    (let ((was (mpic-src-asserted-p m src)))
      (setf (aref (mpic-src-line m) src) (if (/= level 0) 1 0))
      (let ((now (mpic-src-asserted-p m src)))
        (if (logbitp 22 (aref (mpic-src-vpr m) src))
            (setf (aref (mpic-src-pend m) src) (if now 1 0))
            (when (and (not was) now)
              (setf (aref (mpic-src-pend m) src) 1))))
      (mpic-update m)))
  nil)

(defun mpic-tick (m ticks)
  "Advance enabled global timers by TICKS of the MPIC timer clock."
  (declare (type mpic m) (type u32 ticks))
  (let ((fired nil))
    (dotimes (k +mpic-timers+)
      (let ((bcr (aref (mpic-tmr-bcr m) k)))
        (declare (type u32 bcr))
        (unless (logbitp 31 bcr)
          (let* ((base (logand bcr #x7FFFFFFF))
                 (ccr (aref (mpic-tmr-ccr m) k))
                 (tog (logand ccr #x80000000))
                 (cur (logand ccr #x7FFFFFFF)))
            (declare (type u32 base ccr tog cur))
            (when (> base 0)
              (if (> cur ticks)
                  (setf (aref (mpic-tmr-ccr m) k) (logior tog (- cur ticks)))
                  (let* ((rem (- ticks cur))
                         (period (+ base 1))
                         (wraps (+ 1 (floor rem period)))
                         (new-cur (- base (mod rem period)))
                         (new-tog (if (logbitp 0 wraps) (logxor tog #x80000000) tog)))
                    (declare (type u32 rem period wraps new-cur new-tog))
                    (setf (aref (mpic-tmr-ccr m) k) (logior new-tog new-cur)
                          (aref (mpic-tmr-pend m) k) 1)
                    (setq fired t))))))))
    (when fired (mpic-update m)))
  nil)

(defun mpic-cpu-irq (m cpu)
  (declare (type mpic m) (type u32 cpu))
  (if (< cpu +mpic-cpus+) (ldb (byte 1 cpu) (mpic-cpu-out m)) 0))

(defun mpic-cpu-irq-mask (m)
  (declare (type mpic m))
  (mpic-cpu-out m))
