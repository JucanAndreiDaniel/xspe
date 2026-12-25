;;;; uhci.lisp - Intel Universal Host Controller Interface (UHCI USB 1.1) over dev.usb.core.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Intel Universal Host Controller Interface (UHCI) Design Guide, Revision 1.1
;;;; (March 1996) ([UHCI11]), Section 2 (Register Description) and Section 3
;;;; (Data Structures: Frame List, Transfer Descriptors, Queue Heads).
;;;;
;;;; Derives from :dev.usb.core's USB-HC struct (shared DMA windows, visit budget,
;;;; periodic stepping, USB HID Boot Keyboard, and machine-defined USB-DEV).
;;;;
;;;; 32-byte PCI I/O BAR4 (accessed as aligned 32-bit words via UHCI-READ/WRITE
;;;; or 8/16/32-bit I/O accesses via UHCI-READ-PART/WRITE-PART):
;;;;   00h  USBCMD (16b) | 02h USBSTS (16b)
;;;;   04h  USBINTR (16b) | 06h FRNUM (16b, bits 10:0)
;;;;   08h  FRBASEADD (32b, 4 KiB aligned)
;;;;   0Ch  SOFMOD (8b, bits 6:0, reset 40h)
;;;;   10h  PORTSC1 (16b) | 12h PORTSC2 (16b)
;;;;
;;;; Each 1 ms frame (12000 bit times at 12 MHz) while USBCMD.RS=1 walks the
;;;; 1024-entry Frame List at FRBASEADD + 4*(FRNUM & 1023), traversing linked
;;;; Queue Heads (Q=1) and Transfer Descriptors (Q=0) up to +USB-HC-VISITS+
;;;; visits per frame.
;;;;
;;;; Not described yet: isochronous TD bit-timing/scheduling, Global Suspend/
;;;; Resume wakeup signalling, and Legacy Keyboard/Mouse SMI emulation (LEGSUP).

(in-package :dev.usb.uhci)

(defconstant +uhci-never+ +usb-hc-never+)
(defconstant +uhci-frame-bits+ 12000)     ; 1 ms at 12 MHz full-speed bit clock

;; USB PIDs in UHCI TD Token bits 7:0 ([UHCI11] 3.2.3)
(defconstant +uhci-pid-setup+ #x2D)
(defconstant +uhci-pid-in+    #x69)
(defconstant +uhci-pid-out+   #xE1)

;; USBSTS bits (shifted +16 in combined 32-bit word 00h)
(defconstant +sts-usbint+    #x00010000)
(defconstant +sts-usberrint+ #x00020000)
(defconstant +sts-resume+    #x00040000)
(defconstant +sts-hse+       #x00080000)
(defconstant +sts-hcpe+      #x00100000)
(defconstant +sts-hchalted+  #x00200000)

;; PORTSC bits (per 16-bit port register, [UHCI11] 2.1.7)
(defconstant +port-ccs+  #x0001)
(defconstant +port-csc+  #x0002)
(defconstant +port-pe+   #x0004)
(defconstant +port-pedc+ #x0008)
(defconstant +port-rd+   #x0040)
(defconstant +port-res1+ #x0080)          ; Reserved, always reads 1
(defconstant +port-lsda+ #x0100)
(defconstant +port-pr+   #x0200)
(defconstant +port-susp+ #x1000)

;; TD Control & Status bits ([UHCI11] 3.2.2)
(defconstant +td-cs-bitstuff+ #x00020000)
(defconstant +td-cs-crc-to+   #x00040000)
(defconstant +td-cs-nak+      #x00080000)
(defconstant +td-cs-babble+   #x00100000)
(defconstant +td-cs-databuf+  #x00200000)
(defconstant +td-cs-stalled+  #x00400000)
(defconstant +td-cs-active+   #x00800000)
(defconstant +td-cs-ioc+      #x01000000)
(defconstant +td-cs-spd+      #x20000000)

(defstruct (uhci (:include usb-hc) (:conc-name uhci-))
  (cmd-sts +sts-hchalted+ :type u32)      ; low16=USBCMD, high16=USBSTS
  (intr-frnum 0 :type u32)                ; low16=USBINTR, high16=FRNUM (11-bit)
  (frbaseadd 0 :type u32)
  (sofmod #x40 :type u32)
  (portsc (make-array 2 :element-type 'u16 :initial-element #x0080) :type (simple-array u16 (2)))
  ;; Attached shared USB devices (2 = none, 0 or 1 = root-hub port)
  (kbd-port 2 :type u32)
  (kbd (make-usb-hid-kbd) :type usb-hid-kbd)
  (dev-port 2 :type u32)
  (device (make-usb-dev) :type usb-dev))

;;; ---- Memory & device attachment -------------------------------------------------------------

(defun uhci-set-memory (u flat mask limit)
  (declare (type uhci u) (type u32 flat mask) (type u64 limit))
  (usb-hc-set-memory u flat mask limit))

(defun uhci-set-wide-memory (u bus-base limit)
  (declare (type uhci u) (type u64 bus-base limit))
  (usb-hc-set-wide-memory u bus-base limit))

(defun uhci-attach-hid-kbd (u port)
  "Attach USB 1.1 HID Boot Keyboard to root-hub PORT (0, 1, or 2 to detach); effective on reset."
  (declare (type uhci u) (type u32 port))
  (setf (uhci-kbd-port u) port)
  nil)

(defun uhci-attach-dev (u port)
  "Attach machine-defined USB-DEV to root-hub PORT (0, 1, or 2 to detach); effective on reset."
  (declare (type uhci u) (type u32 port))
  (setf (uhci-dev-port u) port)
  nil)

(defun uhci-running-p (u)
  (declare (type uhci u))
  (and (logbitp 0 (uhci-cmd-sts u)) (= (uhci-fault u) 0)))

;;; ---- Interrupts ([UHCI11] 2.1.2-2.1.3) ------------------------------------------------------

(defun uhci-irq-update (u)
  (declare (type uhci u))
  (let ((sts (ldb (byte 16 16) (uhci-cmd-sts u)))
        (ie (logand (uhci-intr-frnum u) #xF)))
    (declare (type u32 sts ie))
    (let ((fire (or (and (logbitp 0 sts) (/= (logand ie #x0C) 0)) ; USBINT & (IOC | SP)
                    (and (logbitp 1 sts) (logbitp 0 ie))          ; USBERRINT & TO_CRC
                    (and (logbitp 2 sts) (logbitp 1 ie))          ; RESUME & RESUME_IE
                    (logbitp 3 sts)                               ; HSE (always non-maskable)
                    (logbitp 4 sts))))                            ; HCPE
      (setf (dev-irq u) (if fire 1 0))))
  nil)

(defun uhci-line (u)
  (declare (type uhci u))
  (usb-hc-line u))

;;; ---- Root-Hub Ports ([UHCI11] 2.1.7) --------------------------------------------------------

(defun uhci-ports-reset (u)
  (declare (type uhci u))
  (dotimes (i 2)
    (let ((present (or (= i (uhci-kbd-port u)) (= i (uhci-dev-port u)))))
      (when (= i (uhci-kbd-port u)) (usb-hid-kbd-reset (uhci-kbd u)))
      (when (= i (uhci-dev-port u)) (usb-dev-reset (uhci-device u)))
      (setf (aref (uhci-portsc u) i) (if present (logior +port-res1+ +port-ccs+ +port-csc+) +port-res1+))))
  nil)

(defun uhci-port-write (u idx val)
  "Write 16-bit value VAL to PORTSC[IDX] (0 or 1)."
  (declare (type uhci u) (type u32 idx val))
  (let* ((old (aref (uhci-portsc u) idx))
         (present (or (= idx (uhci-kbd-port u)) (= idx (uhci-dev-port u))))
         (p old))
    (declare (type u32 old p))
    ;; W1C change bits: CSC (bit 1), PEDC (bit 3)
    (setq p (logand p (lognot (logand val (logior +port-csc+ +port-pedc+)))))
    ;; Port Enable (bit 2): only when connected and not in reset
    (let ((want-pe (and present (logbitp 2 val) (not (logbitp 9 val)))))
      (when (not (eq want-pe (logbitp 2 old)))
        (setq p (logior p +port-pedc+)))
      (setq p (if want-pe (logior p +port-pe+) (logand p (lognot +port-pe+)))))
    ;; Port Reset (bit 9): while 1 disables port and resets attached device
    (if (logbitp 9 val)
        (progn
          (when (= idx (uhci-kbd-port u)) (usb-hid-kbd-reset (uhci-kbd u)))
          (when (= idx (uhci-dev-port u)) (usb-dev-reset (uhci-device u)))
          (setq p (logior (logand p (lognot +port-pe+)) +port-pr+)))
        (setq p (logand p (lognot +port-pr+))))
    ;; Resume Detect (bit 6) and Suspend (bit 12)
    (setq p (logior (logand p (lognot (logior +port-rd+ +port-susp+)))
                    (logand val (logior +port-rd+ +port-susp+))
                    +port-res1+
                    (if present +port-ccs+ 0)))
    (setf (aref (uhci-portsc u) idx) (logand p #xFFFF)))
  nil)

;;; ---- Reset ----------------------------------------------------------------------------------

(defun uhci-hc-reset (u)
  "Host Controller Reset (USBCMD.HCRESET, [UHCI11] 2.1.1)."
  (declare (type uhci u))
  (setf (uhci-cmd-sts u) +sts-hchalted+
        (uhci-intr-frnum u) 0
        (uhci-frbaseadd u) 0
        (uhci-sofmod u) #x40
        (uhci-frame-left u) +uhci-frame-bits+
        (uhci-fault u) 0)
  (uhci-ports-reset u)
  (uhci-irq-update u))

(defun uhci-reset (u)
  "Full power-on reset of the UHCI controller."
  (declare (type uhci u))
  (dev-reset u)
  (uhci-hc-reset u))

;;; ---- Declarative 32-Byte PCI I/O Register Map ([UHCI11] Section 2.1) ------------------------

(defdevice uhci :size #x20 :width 32 :order :le :lanes t :state (uhci u :declared t)
  :rest 0)

(defdevreg uhci cmd-sts #x00 :place (uhci-cmd-sts u) :reset #x00200000
  :fields ((rs 0 1) (hcreset 1 1 :act ((uhci-hc-reset u))) (greset 2 1) (egsm 3 1)
           (fgr 4 1) (swdbg 5 1) (cf 6 1) (maxp 7 1) (rsv0 8 8 :ro)
           (usbint 16 1 :w1c) (usberrint 17 1 :w1c) (resume 18 1 :w1c)
           (hse 19 1 :w1c) (hcpe 20 1 :w1c) (hchalted 21 1 :ro) (rsv1 22 10 :ro))
  :write ((when (logbitp 2 (uhci-cmd-sts u)) (uhci-ports-reset u)) ; GRESET
          ;; HCHalted tracks !RS
          (if (logbitp 0 (uhci-cmd-sts u))
              (progn
                (setf (uhci-cmd-sts u) (logand (uhci-cmd-sts u) (lognot +sts-hchalted+)))
                (when (= (uhci-frame-left u) 0) (setf (uhci-frame-left u) +uhci-frame-bits+)))
              (setf (uhci-cmd-sts u) (logior (uhci-cmd-sts u) +sts-hchalted+)))
          (uhci-irq-update u)))

(defdevreg uhci intr-frnum #x04 :place (uhci-intr-frnum u) :moves t
  :fields ((to-crc 0 1) (res-ie 1 1) (ioc 2 1) (sp 3 1) (rsv0 4 12 :ro)
           (frnum 16 11) (rsv1 27 5 :ro))
  :write ((uhci-irq-update u)))

(defdevreg uhci frbaseadd #x08 :place (uhci-frbaseadd u) :keep #xFFFFF000)
(defdevreg uhci sofmod    #x0C :place (uhci-sofmod u) :reset #x40 :keep #x7F)

(defdevreg uhci portsc #x10 :access :ro
  :read (logior (aref (uhci-portsc u) 0) (ash (aref (uhci-portsc u) 1) 16))
  :write ((when (/= (logand mask #x0000FFFF) 0) (uhci-port-write u 0 (logand v #xFFFF)))
          (when (/= (logand mask #xFFFF0000) 0) (uhci-port-write u 1 (ldb (byte 16 16) v)))))

(define-device-access uhci :read uhci-read :write uhci-write :parts (uhci-read-part uhci-write-part))

;;; ---- Transfer Descriptor & Queue Head Execution ([UHCI11] Section 3) ------------------------

(defun uhci-rd32-unaligned (u a)
  (declare (type uhci u) (type u64 a))
  (logior (usb-hc-rd8 u a) (ash (usb-hc-rd8 u (+ a 1)) 8)
          (ash (usb-hc-rd8 u (+ a 2)) 16) (ash (usb-hc-rd8 u (+ a 3)) 24)))

(defun uhci-complete-td (u td cs actual err-bits)
  "Write back TD Control & Status word: ActLen, clear Active, apply ERR-BITS, update USBSTS."
  (declare (type uhci u) (type u64 td) (type u32 cs actual err-bits))
  (let* ((actlen (if (= actual 0) #x7FF (logand (- actual 1) #x7FF)))
         (ncs (logior (logand cs #xFF00F800) actlen err-bits)))
    (declare (type u32 actlen ncs))
    (usb-hc-wr32 u (+ td 4) ncs)
    (when (/= err-bits 0)
      (setf (uhci-cmd-sts u) (logior (uhci-cmd-sts u) +sts-usberrint+)))
    (when (logbitp 24 cs)                 ; IOC
      (setf (uhci-cmd-sts u) (logior (uhci-cmd-sts u) +sts-usbint+))))
  nil)

(defun uhci-port-enabled-p (u port)
  (declare (type uhci u) (type u32 port))
  (and (< port 2) (logbitp 2 (aref (uhci-portsc u) port))))

(defun uhci-service-kbd (u td cs pid addr en maxlen bpa)
  "Route TD to attached HID Boot Keyboard -> 0 NAK (keep active), 1 retired, 2 not this device."
  (declare (type uhci u) (type u64 td bpa) (type u32 cs pid addr en maxlen))
  (let ((kp (uhci-kbd-port u)) (k (uhci-kbd u)))
    (declare (type u32 kp) (type usb-hid-kbd k))
    (when (or (not (uhci-port-enabled-p u kp)) (/= addr (usb-hid-kbd-addr k)))
      (return-from uhci-service-kbd 2))
    (cond
      ((= en 0)
       (cond
         ((= pid +uhci-pid-setup+)
          (when (>= maxlen 8)
            (usb-hid-kbd-setup k (uhci-rd32-unaligned u bpa) (uhci-rd32-unaligned u (+ bpa 4))))
          (uhci-complete-td u td cs maxlen 0)
          1)
         ((= pid +uhci-pid-in+)
          (let ((rem (usb-hid-kbd-ep0-rem k)))
            (declare (type u32 rem))
            (if (and (> maxlen 0) (> rem 0))
                (let ((n (min maxlen rem)))
                  (declare (type u32 n))
                  (dotimes (i n) (usb-hc-wr8 u (+ bpa i) (usb-hid-kbd-ep0-take k)))
                  (when (and (< n maxlen) (logbitp 29 cs)) ; SPD short packet detect
                    (setf (uhci-cmd-sts u) (logior (uhci-cmd-sts u) +sts-usbint+)))
                  (uhci-complete-td u td cs n 0))
                (progn
                  (usb-hid-kbd-ep0-status-in k)
                  (uhci-complete-td u td cs 0 0))))
          1)
         (t                               ; OUT
          (uhci-complete-td u td cs maxlen 0)
          1)))
      ((and (= en 1) (= pid +uhci-pid-in+))
       (if (and (/= (usb-hid-kbd-cfg k) 0) (= (usb-hid-kbd-poll k) 1))
           (let ((n (min maxlen 8)))
             (declare (type u32 n))
             (dotimes (i n) (usb-hc-wr8 u (+ bpa i) (usb-hid-kbd-report-byte k i)))
             (uhci-complete-td u td cs n 0)
             1)
           0))                            ; NAK: leave TD active
      (t 2))))

(defun uhci-service-dev (u td cs pid addr en maxlen bpa)
  "Route TD to attached machine USB-DEV -> 0 NAK, 1 retired, 2 not this device."
  (declare (type uhci u) (type u64 td bpa) (type u32 cs pid addr en maxlen))
  (let ((dp (uhci-dev-port u)) (d (uhci-device u)))
    (declare (type u32 dp) (type usb-dev d))
    (when (or (not (uhci-port-enabled-p u dp)) (/= addr (usb-dev-addr d)))
      (return-from uhci-service-dev 2))
    (cond
      ((= en 0)
       (cond
         ((= pid +uhci-pid-setup+)
          (when (>= maxlen 8)
            (usb-dev-setup d (uhci-rd32-unaligned u bpa) (uhci-rd32-unaligned u (+ bpa 4))))
          (uhci-complete-td u td cs maxlen 0)
          1)
         ((= (usb-dev-stall d) 1)
          (uhci-complete-td u td cs 0 +td-cs-stalled+)
          1)
         ((= pid +uhci-pid-in+)
          (let ((n (min maxlen (usb-dev-ep0-left d))))
            (declare (type u32 n))
            (dotimes (i n) (usb-hc-wr8 u (+ bpa i) (usb-dev-ep0-take d)))
            (when (= maxlen 0) (usb-dev-ep0-done d))
            (when (and (< n maxlen) (logbitp 29 cs))
              (setf (uhci-cmd-sts u) (logior (uhci-cmd-sts u) +sts-usbint+)))
            (uhci-complete-td u td cs n 0))
          1)
         (t                               ; OUT
          (when (> maxlen 0) (usb-dev-told d (usb-dev-lo d) (usb-dev-hi d) (wrap 32 bpa) maxlen))
          (uhci-complete-td u td cs maxlen 0)
          1)))
      ((= pid +uhci-pid-in+)
       (let ((n (usb-dev-in d en (wrap 32 bpa) maxlen)))
         (declare (type u32 n))
         (if (= n +usb-nak+)
             0
             (progn
               (when (and (< n maxlen) (logbitp 29 cs))
                 (setf (uhci-cmd-sts u) (logior (uhci-cmd-sts u) +sts-usbint+)))
               (uhci-complete-td u td cs n 0)
               1))))
      ((= pid +uhci-pid-out+)
       (if (= (usb-dev-out d en (wrap 32 bpa) maxlen) 1)
           (progn (uhci-complete-td u td cs maxlen 0) 1)
           0))
      (t 2))))

(defun uhci-exec-td (u td)
  "Execute one Transfer Descriptor at physical address TD -> 1 active TD completed, 0 inactive or NAK."
  (declare (type uhci u) (type u64 td))
  (let ((cs (usb-hc-rd32 u (+ td 4)))
        (tok (usb-hc-rd32 u (+ td 8)))
        (bpa (usb-hc-rd32 u (+ td 12))))
    (declare (type u32 cs tok) (type u64 bpa))
    (unless (logbitp 23 cs) (return-from uhci-exec-td 0)) ; Inactive: do not advance QH
    (let* ((pid (logand tok #xFF))
           (addr (ldb (byte 7 8) tok))
           (en (ldb (byte 4 15) tok))
           (ml-raw (ldb (byte 11 21) tok))
           (maxlen (if (= ml-raw #x7FF) 0 (+ ml-raw 1)))
           (r (uhci-service-kbd u td cs pid addr en maxlen bpa)))
      (declare (type u32 pid addr en ml-raw maxlen r))
      (when (= r 2) (setq r (uhci-service-dev u td cs pid addr en maxlen bpa)))
      (if (/= r 2)
          r
          (progn
            ;; No device responded: CRC/Time-Out error, clear Active
            (uhci-complete-td u td cs 0 +td-cs-crc-to+)
            1)))))

(defun uhci-exec-qh (u qh)
  "Traverse a Queue Head's element list at physical address QH; update QH Element Link Pointer."
  (declare (type uhci u) (type u64 qh))
  (let ((elem (usb-hc-rd32 u (+ qh 4))) (go-on 1))
    (declare (type u32 elem go-on))
    (loop while (and (= go-on 1) (not (logbitp 0 elem)) (usb-hc-visit-p u 0 "uhci: descriptor visit limit exceeded")) do
      (let ((pa (logand elem #xFFFFFFF0)))
        (declare (type u64 pa))
        (if (logbitp 1 elem)              ; Nested QH
            (progn
              (uhci-exec-qh u pa)
              (setq elem (usb-hc-rd32 u pa)))
            ;; TD inside QH
            (let* ((link (usb-hc-rd32 u pa))
                   (cs-before (usb-hc-rd32 u (+ pa 4)))
                   (res (uhci-exec-td u pa)))
              (declare (type u32 link cs-before res))
              (if (= res 0)
                  (setq go-on 0)          ; Inactive or NAK: leave QH element unchanged
                  (let ((cs-after (usb-hc-rd32 u (+ pa 4))))
                    (declare (type u32 cs-after))
                    ;; [UHCI11] 3.3.2: do not advance QH past a TD that ended with an error (CRC-TO/Stalled/etc.)
                    (if (/= (logand cs-after #x007E0000) 0)
                        (setq go-on 0)
                        (progn
                          (usb-hc-wr32 u (+ qh 4) link)
                          ;; Stop QH on Breadth-first (Vf=0) after short packet
                          (if (and (logbitp 29 cs-before) (not (logbitp 2 link)))
                              (setq go-on 0)
                              (setq elem link)))))))))))
  nil)

(defun uhci-frame-step (u)
  "Execute one 1 ms UHCI frame: traverse Frame List[FRNUM & 1023] and advance FRNUM."
  (declare (type uhci u))
  (when (uhci-running-p u)
    (setf (uhci-visits u) +usb-hc-visits+)
    (let* ((frnum (ldb (byte 11 16) (uhci-intr-frnum u)))
           (flp-pa (+ (logand (uhci-frbaseadd u) #xFFFFF000) (* 4 (logand frnum 1023))))
           (ptr (usb-hc-rd32 u flp-pa)))
      (declare (type u32 frnum ptr) (type u64 flp-pa))
      (loop while (and (not (logbitp 0 ptr)) (usb-hc-visit-p u 0 "uhci: descriptor visit limit exceeded")) do
        (let ((pa (logand ptr #xFFFFFFF0)))
          (declare (type u64 pa))
          (if (logbitp 1 ptr)             ; Queue Head (Q=1)
              (progn
                (uhci-exec-qh u pa)
                (setq ptr (usb-hc-rd32 u pa)))
              ;; Standalone Transfer Descriptor (Q=0)
              (let ((next (usb-hc-rd32 u pa)))
                (declare (type u32 next))
                (uhci-exec-td u pa)
                (setq ptr next)))))
      ;; Advance 11-bit Frame Number modulo 2048
      (setf (uhci-intr-frnum u) (dpb (logand (+ frnum 1) #x7FF) (byte 11 16) (uhci-intr-frnum u)))
      (when (= (uhci-fault u) 1)
        (setf (uhci-cmd-sts u) (logior (uhci-cmd-sts u) +sts-hse+)))
      (uhci-irq-update u)))
  nil)

(defun uhci-advance (u bits)
  "Advance UHCI time by BITS USB bit times (12 MHz), crossing 1 ms frame boundaries."
  (declare (type uhci u) (type u32 bits))
  (usb-hc-advance-loop u bits (uhci-running-p u) +uhci-frame-bits+ (uhci-frame-step u)))

(defun uhci-to-event (u)
  "Bit times until next 1 ms frame boundary, or +UHCI-NEVER+ while halted."
  (declare (type uhci u))
  (usb-hc-to-event u (uhci-running-p u)))
