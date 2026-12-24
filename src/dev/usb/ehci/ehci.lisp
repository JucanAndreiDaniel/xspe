;;;; ehci.lisp - an EHCI USB 2.0 host controller: its registers, root hub ports, microframes, periodic and asynchronous schedules, with no device on its ports.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [EHCI] Enhanced Host Controller Interface Specification for Universal
;;;; Serial Bus, revision 1.0, the sections named below; its registers' and
;;;; descriptors' bits checked against [FBSDUSB] (FreeBSD's ehcireg.h and
;;;; ehci.h). [QEMU] hw/usb/hcd-ehci.c (read, not copied) where the
;;;; specification leaves a value to the implementation, and named where this
;;;; description reads the specification another way.
;;;;
;;;; The controller derives from the baseline device (src/dev/dev): its
;;;; registers are the baseline's register file at their offsets, the
;;;; capability registers at 00h and the operational ones at CAPLENGTH (20h),
;;;; a write gives the byte lanes it touches, the interrupt is the baseline's
;;;; line 0. The registers past PORTSC[N_PORTS] are the baseline's plain ones.
;;;;
;;;; - The capability registers (2.2), read only. CAPLENGTH 20h and
;;;;   HCIVERSION 0100h (00h). HCSPARAMS (04h): N_PORTS (EHCI-SET-PORTS), PPC
;;;;   0 (the ports always powered), no companion controller (N_CC, N_PCC 0:
;;;;   [QEMU]'s), no port indicators, no debug port. HCCPARAMS (08h): 32-bit
;;;;   addressing, a programmable frame list (FLS), no asynchronous park, IST
;;;;   8 (a whole frame cached: [QEMU]'s), no extended capability.
;;;;   HCSP-PORTROUTE (0Ch) 0.
;;;; - The operational registers (2.3). USBCMD (20h) keeps RS, the Frame
;;;;   List Size, PSE, ASE, IAAD and ITC; HCRESET is done in the write that
;;;;   asks for it and reads 0 after it; LHCR and the park bits read 0 (not
;;;;   supported). USBSTS (24h): a 1 written clears one of the six events;
;;;;   HCHalted, Reclamation, the schedules' status are the controller's.
;;;;   USBINTR (28h) the six enables. FRINDEX (2Ch), 14 bits, written only
;;;;   while halted (2.3.4). CTRLDSSEGMENT (30h) reads 0: no 64-bit
;;;;   addressing (2.3.5). PERIODICLISTBASE (34h), its 12 low bits 0;
;;;;   ASYNCLISTADDR (38h), its 5 low bits 0. CONFIGFLAG (60h), bit 0.
;;;; - The resets. A hardware reset (EHCI-RESET) and HCRESET (2.3.1) are
;;;;   the same: every register at its reset value (USBCMD 00080000h,
;;;;   USBSTS HCHalted, CONFIGFLAG 0), the ports owned by the companion.
;;;;   HCRESET while running is undefined in 2.3.1: it resets the same.
;;;; - Run and halt (2.3.1). RS set: HCHalted clears and microframes run;
;;;;   RS clear: HCHalted is set at once (the specification allows 16
;;;;   microframes). The schedules' status bits (PSS, ASS) follow PSE and ASE
;;;;   at once while running, and read 0 halted, as Reclamation does.
;;;; - Microframes (4.5). The controller's time is in ticks of 250 ns, 500
;;;;   to a microframe of 125 us. At each microframe boundary, in this order:
;;;;   FRINDEX is incremented; Frame List Rollover is set when its bit
;;;;   13 - FLS toggled (2.3.2); an Interrupt on Async Advance doorbell
;;;;   (IAAD) is answered: IAAD clears and IAA is set (4.8.2: the advance is
;;;;   this boundary); then the microframe's schedules, the periodic one first
;;;;   (4.4); then the interrupt threshold (below). The first boundary is
;;;;   500 ticks after RS is set, so the first microframe served is the one
;;;;   after FRINDEX's value at that write *(this description's reading: the
;;;;   specification does not say)*.
;;;; - The interrupt threshold (2.3.1's ITC). USBINT and USBERRINT, from the
;;;;   schedules, are held and reach USBSTS every ITC microframes, counted
;;;;   from RS set; the other four events reach it at once. ITC 0, reserved,
;;;;   is taken as 1.
;;;; - Schedules. The time a transaction takes on the bus is the USB
;;;;   specification's and is not described: a microframe's whole service
;;;;   happens at its start. So nothing is ever missed for lack of time and
;;;;   the asynchronous schedule is walked until it is empty (4.8.3).
;;;; - The periodic schedule (4.6), with PSE: the frame list's entry at
;;;;   PERIODICLISTBASE + 4 x (FRINDEX[12:3] mod its size), then each link
;;;;   until one with T set: an iTD serves its transaction of this microframe
;;;;   (FRINDEX[2:0]); a QH is served once when its S-mask names this
;;;;   microframe (4.12.1); an siTD or an FSTN is refused, said once, and
;;;;   its next link followed: a split transaction needs a hub's transaction
;;;;   translator, and none is described.
;;;; - The asynchronous schedule (4.8), with ASE: from ASYNCLISTADDR, which
;;;;   then follows the controller, each QH once in turn by its horizontal
;;;;   link. The Reclamation bit is set at the walk's start (the controller
;;;;   leaving its sleep, 4.8.3) and by each transaction; meeting the QH with
;;;;   H set and Reclamation clear ends the walk (the schedule empty for this
;;;;   microframe), with it set clears it and goes on. A link with T set or of
;;;;   a type other than QH ends the walk, refused once by name.
;;;; - A microframe's service visits +EHCI-UFRAME-VISITS+ descriptors at
;;;;   most: a periodic list that loops, or a qTD with CERR 0 (no retry limit,
;;;;   4.15.1.1) that nothing answers, would not end; the service stops there,
;;;;   refused once by name.
;;;; - A QH (3.6, 4.10). Its overlay idle (Active and Halted clear) takes the
;;;;   next qTD when Next qTD Pointer's T is clear and that qTD is Active:
;;;;   Current qTD Pointer takes its address, the overlay its eight words;
;;;;   with DTC clear the overlay keeps its data toggle (4.10.2); NakCnt
;;;;   takes RL (4.9). The Alternate Next qTD Pointer is never taken: no
;;;;   short packet comes. Then, the overlay Active, one transaction, which
;;;;   no device answers: XactErr is set and CERR, when not 0, decremented;
;;;;   CERR reaching 0 halts the overlay (Active clear, Halted set)
;;;;   (4.15.1.1) *(unverified against a controller; [QEMU] halts at the
;;;;   first error of a port with no device)*. The overlay's token is written back to the qTD after each
;;;;   transaction (4.10.5). A halt sets USBERRINT, and USBINT too when the
;;;;   qTD has IOC (4.15.1.2). A qTD with the reserved PID (11b) is refused:
;;;;   left Active, the QH taken as one with nothing to do, said once.
;;;; - An iTD (3.3, 4.7): its transaction of this microframe, when Active,
;;;;   is cleared Active; an IN, which nothing answers, gets XactErr and
;;;;   length 0 and sets USBERRINT; an OUT, which has no handshake, nothing
;;;;   else (4.7.3); IOC sets USBINT.
;;;; - The root hub ports (2.3.9), none with a device: CCS, PE, LineStatus
;;;;   (SE0) read 0. PP reads 1 (PPC 0). Port Owner reads 1 while CONFIGFLAG
;;;;   is 0; CONFIGFLAG going to 1 gives every port to this controller, going
;;;;   to 0 to the companion (4.2); with it 1 a write sets Port Owner. Port
;;;;   Reset, Port Test Control and the wake enables keep what is written; PE
;;;;   cannot be written 1, Suspend and Force Port Resume need an enabled
;;;;   port and stay 0; a 1 written to a change bit clears it, and none is
;;;;   ever set, so Port Change Detect never comes.
;;;; - The interrupt (4.15): the line is up while an enabled bit of USBSTS's
;;;;   six events is set.
;;;; - Memory. The machine gives the controller the memory it masters
;;;;   (EHCI-SET-MEMORY). An access outside it is a host system error
;;;;   (2.3.2): the microframe's service ends, Host System Error is set, RS
;;;;   cleared and the controller halted until a reset.
;;;; Not described yet: devices on the ports, so no transaction moves data
;;;; and no port is ever connected or enabled; split transactions (siTDs,
;;;; FSTNs); overcurrent; asynchronous schedule park; a companion controller.
;;;;
;;;; The machine maps the registers (EHCI-READ, EHCI-WRITE at a word's byte
;;;; offset), moves the controller's time in ticks of 250 ns (EHCI-ADVANCE,
;;;; EHCI-TO-EVENT: the ticks to the next microframe boundary) and routes
;;;; its line (EHCI-LINE).

(in-package :dev.usb.ehci)

(defconstant +ehci-never+ +usb-hc-never+)
(defconstant +ehci-uframe-ticks+ +usb-uframe-ticks+)
(defconstant +ehci-uframe-visits+ +usb-hc-visits+)

;; the registers' byte offsets ([EHCI] 2.2, 2.3: the operational ones at CAPLENGTH 20h)
(defconstant +r-caps+ #x00)
(defconstant +r-hcs+ #x04)
(defconstant +r-hcc+ #x08)
(defconstant +r-op+ #x20)
(defconstant +r-cmd+ #x20)
(defconstant +r-sts+ #x24)
(defconstant +r-intr+ #x28)
(defconstant +r-frindex+ #x2C)
(defconstant +r-seg+ #x30)
(defconstant +r-plist+ #x34)
(defconstant +r-alist+ #x38)
(defconstant +r-cf+ #x60)
(defconstant +r-port+ #x64)
;; USBCMD: RS, HCRESET, PSE, ASE, IAAD; what a write keeps (RS, FLS, PSE, ASE, IAAD, ITC)
(defconstant +c-rs+ #x1)
(defconstant +c-hcreset+ #x2)
(defconstant +c-pse+ #x10)
(defconstant +c-ase+ #x20)
(defconstant +c-iaad+ #x40)
(defconstant +c-writable+ #xFF007D)
;; USBSTS
(defconstant +s-int+ #x1)
(defconstant +s-err+ #x2)
(defconstant +s-flr+ #x8)
(defconstant +s-hse+ #x10)
(defconstant +s-iaa+ #x20)
(defconstant +s-events+ #x3F)
(defconstant +s-halted+ #x1000)
(defconstant +s-recl+ #x2000)
(defconstant +s-pss+ #x4000)
(defconstant +s-ass+ #x8000)
;; PORTSC: the change bits, PP, Port Owner, and what keeps what is written (PR, PTC, the wake enables)
(defconstant +p-changes+ #x2A)            ; CSC, PEC, OCC
(defconstant +p-pp+ #x1000)
(defconstant +p-po+ #x2000)
(defconstant +p-kept+ #x7F0100)
;; a qTD's token ([EHCI] 3.5.3)
(defconstant +t-active+ #x80)
(defconstant +t-halted+ #x40)
(defconstant +t-xacterr+ #x8)

(defstruct (ehci (:include usb-hc) (:conc-name ehci-))
  (ports 1 :type u32)                     ; N_PORTS
  (itc-left 1 :type u32)                  ; microframes to the next interrupt threshold
  (pend 0 :type u32))                     ; USBINT and USBERRINT held for the threshold

(defmacro ehci-r (o off) `(dev-reg ,o ,off))

(defun ehci-running-p (o)
  "microframes run: RS set, and no host system error"
  (declare (type ehci o))
  (and (logbitp 0 (ehci-r o +r-cmd+)) (= (ehci-fault o) 0)))

(defun ehci-set-ports (o n)
  "N ports on the root hub, 1 to 15 ([EHCI] 2.2.3's N_PORTS); the next EHCI-RESET shows them"
  (declare (type ehci o) (type u32 n))
  (setf (ehci-ports o) n)
  nil)

;;; ---- memory, as the controller masters it: little-endian words ------------------------------

(defun ehci-set-memory (o flat mask limit)
  "the controller's memory: bus address A below LIMIT is the flat address FLAT + (A & MASK)"
  (declare (type ehci o) (type u32 flat mask) (type u64 limit))
  (usb-hc-set-memory o flat mask limit))

(defmacro rd32 (o a) `(usb-hc-rd32 ,o ,a))
(defmacro wr32 (o a v) `(usb-hc-wr32 ,o ,a ,v))

;;; ---- the interrupt and the status --------------------------------------------------------------

(defun irq-update (o)
  "the line: an enabled event of USBSTS ([EHCI] 4.15)"
  (declare (type ehci o))
  (setf (dev-irq o) (if (= (logand (ehci-r o +r-sts+) (ehci-r o +r-intr+) +s-events+) 0) 0 1))
  nil)

(defun set-sts (o bits)
  (declare (type ehci o) (type u32 bits))
  (dev-set-bits o +r-sts+ bits)
  (irq-update o))

(defun ehci-line (o)
  "the interrupt line: 1 while it is up"
  (declare (type ehci o))
  (usb-hc-line o))

(defun status-update (o)
  "HCHalted, PSS and ASS from RS, PSE and ASE ([EHCI] 2.3.2); Reclamation clear halted"
  (declare (type ehci o))
  (let ((c (ehci-r o +r-cmd+)) (s (logand (ehci-r o +r-sts+) (lognot (logior +s-halted+ +s-pss+ +s-ass+)))))
    (declare (type u32 c s))
    (setf (ehci-r o +r-sts+)
          (if (ehci-running-p o)
              (logior s (if (logbitp 4 c) +s-pss+ 0) (if (logbitp 5 c) +s-ass+ 0))
              (logior (logand s (lognot +s-recl+)) +s-halted+))))
  nil)

(defun itc (o)
  "the interrupt threshold in microframes; 0, reserved, taken as 1"
  (declare (type ehci o))
  (max 1 (ldb (byte 8 16) (ehci-r o +r-cmd+))))

;;; ---- the reset ----------------------------------------------------------------------------------

(defun ehci-reset (o)
  "a hardware reset, and HCRESET ([EHCI] 2.3.1): every register at its reset value, the ports the companion's"
  (declare (type ehci o))
  (dev-reset o)
  (setf (ehci-r o +r-caps+) #x01000020 (ehci-r o +r-hcs+) (ehci-ports o) (ehci-r o +r-hcc+) #x82
        (ehci-r o +r-cmd+) #x80000 (ehci-r o +r-sts+) +s-halted+
        (ehci-frame-left o) 0 (ehci-itc-left o) 1 (ehci-pend o) 0 (ehci-fault o) 0 (ehci-visits o) 0)
  (dotimes (i (ehci-ports o)) (setf (ehci-r o (+ +r-port+ (* 4 i))) (logior +p-pp+ +p-po+)))
  nil)

;;; ---- the registers ----------------------------------------------------------------------------

(defun command-write (o v was)
  "USBCMD written over WAS ([EHCI] 2.3.1): HCRESET resets; RS set starts the microframes"
  (declare (type ehci o) (type u32 v was))
  (if (logbitp 1 v)
      (ehci-reset o)
      (progn
        (setf (ehci-r o +r-cmd+) (logand v +c-writable+))
        (when (and (logbitp 0 v) (not (logbitp 0 was)))
          (setf (ehci-frame-left o) +ehci-uframe-ticks+ (ehci-itc-left o) (itc o)))
        (status-update o)))
  (irq-update o))

(defun config-write (o v before)
  "CONFIGFLAG written ([EHCI] 2.3.8, 4.2): going to 1 gives every port to this controller, to 0 to the companion"
  (declare (type ehci o) (type u32 v before))
  (let ((was (logand before 1)) (now (logand v 1)))
    (declare (type u32 was now))
    (setf (ehci-r o +r-cf+) now)
    (unless (= was now)
      (dotimes (i (ehci-ports o))
        (let ((off (+ +r-port+ (* 4 i))))
          (declare (type u32 off))
          (setf (ehci-r o off)
                (if (= now 1) (logand (ehci-r o off) (lognot +p-po+)) (logior (ehci-r o off) +p-po+)))))))
  nil)

(defun port-write (o i v before)
  "PORTSC[I] written ([EHCI] 2.3.9), no device on the port: the change bits cleared by a 1, PR, PTC and the wake
   enables kept, Port Owner with CONFIGFLAG set"
  (declare (type ehci o) (type u32 i v before))
  (let* ((off (+ +r-port+ (* 4 i)))
         (p (logand before (lognot (logand v +p-changes+)) (lognot +p-kept+))))
    (declare (type u32 off p))
    (setq p (logior p (logand v +p-kept+)))
    (when (logbitp 0 (ehci-r o +r-cf+))
      (setq p (logior (logand p (lognot +p-po+)) (logand v +p-po+))))
    (setf (ehci-r o off) p))
  nil)

;;; The registers ([EHCI] 2.2, 2.3). What is not writable here: the capabilities, CTRLDSSEGMENT and the reserved words
;;; below the ports. A write is by byte lanes; V is the word that the lanes make of the old one, OLD.
(defdevice ehci-regs :size #x4000 :lanes t :aligned t :state (ehci o :declared t) :rest (ehci-r o off))
(defdevreg ehci-regs caps    #x00 :access :ro :place (ehci-r o +r-caps+))
(defdevreg ehci-regs hcs     #x04 :access :ro :place (ehci-r o +r-hcs+))
(defdevreg ehci-regs hcc     #x08 :access :ro :place (ehci-r o +r-hcc+))
(defdevreg ehci-regs usbcmd  #x20 :place (ehci-r o +r-cmd+) :write ((command-write o v old)))
(defdevreg ehci-regs usbsts  #x24 :place (ehci-r o +r-sts+) :fields ((events 0 6 :w1c) (state 6 26 :ro))
  :write ((irq-update o)))
(defdevreg ehci-regs usbintr #x28 :place (ehci-r o +r-intr+) :fields ((enables 0 6) (other 6 26 :ro))
  :write ((irq-update o)))
;; FRINDEX is written only while the microframes are still
(defdevreg ehci-regs frindex #x2C :access :wo :place (ehci-r o +r-frindex+) :fields ((index 0 14) (other 14 18 :ro))
  :when (not (ehci-running-p o)))
(defdevreg ehci-regs periodic-list #x34 :place (ehci-r o +r-plist+) :fields ((low 0 12 :ro) (base 12 20)))
(defdevreg ehci-regs async-list    #x38 :place (ehci-r o +r-alist+) :fields ((low 0 5 :ro) (address 5 27)))
(defdevreg ehci-regs configflag    #x60 :place (ehci-r o +r-cf+) :write ((config-write o v old)))
;; PORTSC of the ports that there are; past them, and above, the words keep what is written
(defdevreg ehci-regs portsc (#x64 :count 15) :place (ehci-r o (+ +r-port+ (* i 4))) :when (< i (ehci-ports o))
  :write ((port-write o i v old)))
(defdevreg ehci-regs no-port (#x64 :count 15) :place (ehci-r o (+ +r-port+ (* i 4))))
(defdevreg ehci-regs above (#xA0 :count 4056) :place (ehci-r o (+ #xA0 (* i 4))))
(define-device-access ehci-regs :read ehci-regs-read :write ehci-regs-write)

(defun ehci-read (o off)
  "the register word at byte offset OFF"
  (declare (type ehci o) (type u32 off))
  (dev-read o off))

(defun ehci-write (o off v mask)
  "the lanes MASK selects of V to the register word at byte offset OFF"
  (declare (type ehci o) (type u32 off v mask))
  (ehci-regs-write o off v mask)
  nil)

;;; ---- the schedules ------------------------------------------------------------------------------

(defun visit-p (o)
  "the microframe's service may visit another descriptor; refused once when it may not"
  (declare (type ehci o))
  (usb-hc-visit-p o 2 "ehci: a microframe's schedules still ask for service after 16384 descriptors were visited: the microframe's service stops there (the time of a transaction on the bus, which ends a microframe's service, is not described)"))

(defun advance-queue (o qh)
  "the QH's overlay takes its next qTD when that one is Active ([EHCI] 4.10.2) -> 1 when it did"
  (declare (type ehci o) (type u32 qh))
  (let ((next (rd32 o (+ qh #x10))))
    (declare (type u32 next))
    (if (or (logbitp 0 next) (not (logbitp 7 (rd32 o (+ (logand next #xFFFFFFE0) 8)))))
        0
        (let* ((td (logand next #xFFFFFFE0)) (old (rd32 o (+ qh #x18))) (chars (rd32 o (+ qh 4))))
          (declare (type u32 td old chars))
          (wr32 o (+ qh #xC) td)
          (dotimes (k 8) (wr32 o (+ qh #x10 (* 4 k)) (rd32 o (+ td (* 4 k)))))
          ;; DTC clear: the toggle the overlay had; NakCnt from RL
          (unless (logbitp 14 chars)
            (wr32 o (+ qh #x18) (dpb (ldb (byte 1 31) old) (byte 1 31) (rd32 o (+ qh #x18)))))
          (wr32 o (+ qh #x14) (dpb (ldb (byte 4 28) chars) (byte 4 1) (rd32 o (+ qh #x14))))
          1))))

(defun service-qh (o qh)
  "the QH at bus address QH served once ([EHCI] 4.10): its queue advanced when idle, then a transaction that no
   device answers -> 1 when a transaction was done, else 0"
  (declare (type ehci o) (type u32 qh))
  (let ((tok (rd32 o (+ qh #x18))))
    (declare (type u32 tok))
    (cond ((logbitp 6 tok) 0)
          ((and (not (logbitp 7 tok)) (= (advance-queue o qh) 0)) 0)
          ((= (ldb (byte 2 8) (rd32 o (+ qh #x18))) 3)
           (dev-refuse o 0 "ehci: a qTD with the reserved PID (11b) is refused: left Active, its QH as one with nothing to do")
           0)
          (t
           (let* ((w (logior (rd32 o (+ qh #x18)) +t-xacterr+)) (cerr (ldb (byte 2 10) w)))
             (declare (type u32 w cerr))
             (when (> cerr 0)
               (setq w (dpb (- cerr 1) (byte 2 10) w))
               (when (= cerr 1)
                 (setq w (logior (logand w (lognot +t-active+)) +t-halted+))
                 (setf (ehci-pend o) (logior (ehci-pend o) +s-err+ (if (logbitp 15 w) +s-int+ 0)))))
             (wr32 o (+ qh #x18) w)
             (wr32 o (+ (logand (rd32 o (+ qh #xC)) #xFFFFFFE0) 8) w)
             1)))))

(defun service-itd (o itd)
  "the iTD's transaction of this microframe ([EHCI] 4.7), which nothing answers"
  (declare (type ehci o) (type u32 itd))
  (let* ((a (+ itd 4 (* 4 (logand (ehci-r o +r-frindex+) 7)))) (w (rd32 o a)))
    (declare (type u32 a w))
    (when (logbitp 31 w)
      (if (logbitp 11 (rd32 o (+ itd #x28)))
          (progn (setq w (logior (logand w #x0000FFFF) #x10000000))      ; IN: XactErr, length 0
                 (setf (ehci-pend o) (logior (ehci-pend o) +s-err+)))
          (setq w (logand w #x7FFFFFFF)))                                 ; OUT
      (when (logbitp 15 w) (setf (ehci-pend o) (logior (ehci-pend o) +s-int+)))
      (wr32 o a w)))
  nil)

(defun service-periodic (o)
  "the periodic schedule of this microframe ([EHCI] 4.6): the frame list's entry, then each link"
  (declare (type ehci o))
  (let* ((fls (ldb (byte 2 2) (ehci-r o +r-cmd+)))
         (idx (logand (ash (ehci-r o +r-frindex+) -3) (- (ash 1024 (- fls)) 1)))
         (uf (logand (ehci-r o +r-frindex+) 7))
         (link (rd32 o (+ (ehci-r o +r-plist+) (* 4 idx)))))
    (declare (type u32 fls idx uf link))
    (loop while (and (not (logbitp 0 link)) (visit-p o)) do
      (let ((a (logand link #xFFFFFFE0)) (typ (ldb (byte 2 1) link)))
        (declare (type u32 a typ))
        (cond ((= typ 0) (service-itd o a))
              ((= typ 1) (when (logbitp uf (rd32 o (+ a 8))) (service-qh o a)))
              (t (dev-refuse o 1 "ehci: an siTD or FSTN in the periodic schedule is refused: its next link is followed (split transactions need a hub's transaction translator, which is not described)")))
        (setq link (rd32 o a)))))
  nil)

(defun service-async (o)
  "the asynchronous schedule until it is empty ([EHCI] 4.8.3): each QH once in turn, Reclamation and the H bit"
  (declare (type ehci o))
  (dev-set-bits o +r-sts+ +s-recl+)
  (let ((go-on 1))
    (declare (type u32 go-on))
    (loop while (and (= go-on 1) (visit-p o)) do
      (let ((qh (ehci-r o +r-alist+)))
        (declare (type u32 qh))
        (if (and (logbitp 15 (rd32 o (+ qh 4))) (not (logbitp 13 (ehci-r o +r-sts+))))
            (setq go-on 0)
            (progn
              (when (logbitp 15 (rd32 o (+ qh 4))) (dev-clear-bits o +r-sts+ +s-recl+))
              (when (= (service-qh o qh) 1) (dev-set-bits o +r-sts+ +s-recl+))
              (let ((link (rd32 o qh)))
                (declare (type u32 link))
                (if (or (logbitp 0 link) (/= (ldb (byte 2 1) link) 1))
                    (progn
                      (dev-refuse o 3 "ehci: a QH of the asynchronous schedule links to no QH (T set, or another type): the schedule's service stops there")
                      (setq go-on 0))
                    (setf (ehci-r o +r-alist+) (logand link #xFFFFFFE0)))))))))
  nil)

;;; ---- time ----------------------------------------------------------------------------------------

(defun uframe-boundary (o)
  "a microframe's start ([EHCI] 4.5): FRINDEX and Frame List Rollover, the async advance doorbell, the schedules,
   the interrupt threshold"
  (declare (type ehci o))
  (let* ((was (ehci-r o +r-frindex+)) (now (logand (+ was 1) #x3FFF))
         (bit (- 13 (ldb (byte 2 2) (ehci-r o +r-cmd+)))))
    (declare (type u32 was now bit))
    (setf (ehci-r o +r-frindex+) now)
    (unless (= (logand (logxor was now) (ash 1 bit)) 0) (set-sts o +s-flr+)))
  (when (logbitp 6 (ehci-r o +r-cmd+))
    (dev-clear-bits o +r-cmd+ +c-iaad+)
    (set-sts o +s-iaa+))
  (setf (ehci-visits o) +ehci-uframe-visits+)
  (when (logbitp 4 (ehci-r o +r-cmd+)) (service-periodic o))
  (when (and (logbitp 5 (ehci-r o +r-cmd+)) (= (ehci-fault o) 0)) (service-async o))
  (if (> (ehci-itc-left o) 1)
      (setf (ehci-itc-left o) (- (ehci-itc-left o) 1))
      (progn (setf (ehci-itc-left o) (itc o))
             (set-sts o (ehci-pend o))
             (setf (ehci-pend o) 0)))
  (when (= (ehci-fault o) 1)
    (dev-clear-bits o +r-cmd+ +c-rs+)
    (status-update o)
    (set-sts o +s-hse+))
  nil)

(defun ehci-advance (o ticks)
  "TICKS ticks of 250 ns pass: the microframe boundaries they cross"
  (declare (type ehci o) (type u32 ticks))
  (usb-hc-advance-loop o ticks (ehci-running-p o) +ehci-uframe-ticks+ (uframe-boundary o)))

(defun ehci-to-event (o)
  "the ticks to the next microframe boundary, or +EHCI-NEVER+ when no microframe runs"
  (declare (type ehci o))
  (usb-hc-to-event o (ehci-running-p o)))
