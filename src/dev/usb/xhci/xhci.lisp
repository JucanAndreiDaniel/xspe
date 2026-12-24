;;;; xhci.lisp - an xHCI USB host controller: its registers, root hub ports, command ring, event ring and interrupter, with no device on its ports.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [XHCI] eXtensible Host Controller Interface for Universal Serial Bus,
;;;; revision 1.2, the sections named below; its registers', TRBs' and
;;;; completion codes' bits checked against [FBSDUSB] (FreeBSD's xhcireg.h
;;;; and xhci.h). [QEMU] hw/usb/hcd-xhci.c (read, not copied) where the
;;;; specification leaves a value to the implementation, and named where this
;;;; description reads the specification another way.
;;;;
;;;; The controller derives from the baseline device (src/dev/dev): its
;;;; registers are the baseline's register file at their offsets, a write
;;;; gives the byte lanes it touches, the interrupt is the baseline's line 0.
;;;; The space is [QEMU]'s: the capability registers at 00h, two Supported
;;;; Protocol capabilities at 20h, the operational registers at CAPLENGTH
;;;; (40h) with the ports' at 440h, the runtime registers at RTSOFF (1000h),
;;;; the doorbells at DBOFF (2000h). A 64-bit register is two words, the
;;;; low one written first (5.1): what it starts, its high word's write does.
;;;;
;;;; - The capability registers (5.3), read only. CAPLENGTH 40h, HCIVERSION
;;;;   0100h. HCSPARAMS1: 32 device slots, one interrupter, the ports
;;;;   (XHCI-SET-PORTS). HCSPARAMS2 0000000Fh ([QEMU]'s): ERST Max 0, one
;;;;   segment in the event ring segment table; no scratchpad buffer.
;;;;   HCSPARAMS3 0. HCCPARAMS1 00080001h ([QEMU]'s): 64-bit addressing, no
;;;;   port power control, 32-byte contexts, no streams, the extended
;;;;   capabilities at 20h. HCCPARAMS2 0.
;;;; - The extended capabilities (7.2), [QEMU]'s words: a Supported
;;;;   Protocol capability for USB 2.0 naming the ports after the USB 3
;;;;   ones, then one for USB 3.0 naming ports 1 to the USB 3 count, both
;;;;   slot type 0, the second the list's end.
;;;; - The operational registers (5.4). USBCMD keeps RS, INTE, HSEE, EWE and
;;;;   EU3S; HCRST is done in the write that asks for it and reads 0 after
;;;;   it; LHCRST does nothing (no light reset: LHRC 0); CSS and CRS are done
;;;;   in the write and read 0: a save clears Save/Restore Error, a restore
;;;;   sets it, there being nothing saved ([QEMU]'s). USBSTS: a 1 written
;;;;   clears HSE, EINT, PCD or SRE; HCHalted the controller's, CNR 0 (ready
;;;;   at once). PAGESIZE 1 (4 KiB). DNCTRL 16 bits. CRCR: RCS and the
;;;;   pointer are written while the ring is not running; a read gives CRR
;;;;   alone, the pointer reading 0 (5.4.5; [QEMU] gives the low word's
;;;;   pointer too). DCBAAP, its 6 low bits 0. CONFIG: MaxSlotsEn.
;;;; - The resets. A hardware reset (XHCI-RESET) and HCRST (5.4.1) are the
;;;;   same: every register at its reset value, HCHalted, no slot enabled, no
;;;;   event ring. IMOD's interval is 4000 (1 ms) *(unverified against a
;;;;   controller; [QEMU] resets it to 0)*.
;;;; - Run and halt (5.4.1). RS set: HCHalted clears and microframes run;
;;;;   RS clear: HCHalted is set at once and the command ring stops (CRR 0).
;;;; - Time. The controller's time is in ticks of 250 ns (IMOD's unit), 500
;;;;   to a microframe. At each microframe boundary MFINDEX (5.5.1, 14 bits)
;;;;   is incremented; its wrap to 0, with EWE, posts an MFINDEX Wrap Event
;;;;   (6.4.2.8).
;;;; - The command ring (4.6, 4.9.3). A write of doorbell 0 with target 0
;;;;   while running starts it (CRR 1); its commands are done in that write,
;;;;   one TRB after another from the dequeue pointer while its cycle bit is
;;;;   RCS; a Link TRB moves the dequeue pointer, toggling RCS when its TC is
;;;;   set. A done command posts a Command Completion Event (6.4.2.2: the
;;;;   command's address, the code, the slot). CRCR's CS or CA, written while
;;;;   it runs, stops it: CRR 0, and a Command Completion Event with Command
;;;;   Ring Stopped and the dequeue pointer (4.6.1.1; nothing is in progress
;;;;   for CA to abort). A ring that does not end (Link TRBs only) is refused
;;;;   by name after +XHCI-COMMAND-VISITS+ TRBs.
;;;; - The commands (4.6). No Op: Success. Enable Slot: the lowest slot not
;;;;   enabled up to MaxSlotsEn, else No Slots Available. Disable Slot:
;;;;   Success, or Slot Not Enabled. Address Device on an enabled slot: no
;;;;   port has a device, so USB Transaction Error, the contexts untouched
;;;;   and the slot still Enabled ([QEMU]'s reading); with BSR set, refused
;;;;   (the Default state is not described). Configure Endpoint, Evaluate
;;;;   Context, Reset Endpoint, Stop Endpoint, Set TR Dequeue Pointer and
;;;;   Reset Device need a slot past the Enabled state, which none reaches:
;;;;   Context State Error, or Slot Not Enabled (4.6.6-4.6.11). Get Port
;;;;   Bandwidth is refused. Force Event, Negotiate Bandwidth, Set Latency
;;;;   Tolerance Value and Force Header, whose capabilities the controller
;;;;   does not give, and every other type: TRB Error. A refused command is
;;;;   left at the dequeue pointer and the ring's service ends there, said
;;;;   once.
;;;; - The event ring (4.9.4, 6.5). Writing ERSTBA's high word reads the
;;;;   segment table's first entry: the ring is that segment (16 to 4096
;;;;   TRBs), its enqueue pointer at its start, the producer cycle state 1;
;;;;   a size outside that is refused, said once, and leaves no event ring.
;;;;   An event goes to the enqueue pointer with the cycle state, which
;;;;   toggles at the segment's end. With ERDP two TRBs ahead of the enqueue
;;;;   pointer the event is an Event Ring Full Error (a Host Controller
;;;;   Event); with ERDP one TRB ahead it is lost ([QEMU]'s reading of
;;;;   4.9.4). ERDP outside the segment, or no event ring: the event is lost,
;;;;   refused once by name.
;;;; - The interrupter (4.17, 5.5.2). An event makes it pending; while
;;;;   pending, with EHB clear and IMODC 0, IP and EHB are set, EINT is set
;;;;   and IMODC takes IMODI. IMODC counts down a tick at a time while
;;;;   running. A 1 written to ERDP's EHB clears it; the interrupter is
;;;;   pending again when ERDP is then in the segment short of the enqueue
;;;;   pointer. The moderation's details are this description's reading of
;;;;   4.17.2 *(unverified against a controller; [QEMU] has no moderation)*. The line is
;;;;   up while IP, IE and INTE are set, or HSE and HSEE.
;;;; - The ports (4.19, 5.4.8), none with a device: PORTSC reads PP (no port
;;;;   power control) and PLS RxDetect, the Disconnected state of both
;;;;   protocols. WCE, WDE and WOE keep what is written; a 1 written to a
;;;;   change bit clears it, and none is ever set, so no Port Status Change
;;;;   Event comes and PCD stays 0. PR, WPR and a link state written with
;;;;   LWS do nothing on a port with no device ([QEMU]'s reading); PED reads
;;;;   0. PORTPMSC, PORTLI and PORTHLPMC read 0 ([QEMU]'s).
;;;; - The doorbells (5.6) read 0. Doorbell 0's targets other than 0 are
;;;;   reserved and do nothing; a slot's doorbell does nothing, no endpoint
;;;;   of a slot in the Enabled state running.
;;;; - Memory. The machine gives the controller the memory it masters
;;;;   (XHCI-SET-MEMORY). An access outside it is a host system error
;;;;   (5.4.2): HSE is set, RS cleared, the controller halted until a reset.
;;;; Not described yet: devices on the ports, so no slot leaves the Enabled
;;;; state, no transfer ring is served and no port is ever connected;
;;;; more than one interrupter or event ring segment; overcurrent; power
;;;; management of the ports; the save and restore of the controller's
;;;; state.
;;;;
;;;; The machine maps the registers (XHCI-READ, XHCI-WRITE at a word's byte
;;;; offset), moves the controller's time in ticks of 250 ns (XHCI-ADVANCE,
;;;; XHCI-TO-EVENT: the ticks to the next microframe boundary or interrupt
;;;; moderation's end) and routes its line (XHCI-LINE).

(in-package :dev.usb.xhci)

(defconstant +xhci-never+ +usb-hc-never+)
(defconstant +xhci-uframe-ticks+ +usb-uframe-ticks+)
(defconstant +xhci-command-visits+ +usb-hc-visits+)
(defconstant +xhci-slots+ 32)

;; the registers' byte offsets
(defconstant +r-caps+ #x00)
(defconstant +r-hcs1+ #x04)
(defconstant +r-hcs2+ #x08)
(defconstant +r-hcc1+ #x10)
(defconstant +r-dboff+ #x14)
(defconstant +r-rtsoff+ #x18)
(defconstant +r-xcap+ #x20)
(defconstant +r-cmd+ #x40)
(defconstant +r-sts+ #x44)
(defconstant +r-pagesize+ #x48)
(defconstant +r-dnctrl+ #x54)
(defconstant +r-crcr+ #x58)
(defconstant +r-crcr-hi+ #x5C)
(defconstant +r-dcbaap+ #x70)
(defconstant +r-dcbaap-hi+ #x74)
(defconstant +r-config+ #x78)
(defconstant +r-port+ #x440)
(defconstant +r-mfindex+ #x1000)
(defconstant +r-iman+ #x1020)
(defconstant +r-imod+ #x1024)
(defconstant +r-erstsz+ #x1028)
(defconstant +r-erstba+ #x1030)
(defconstant +r-erstba-hi+ #x1034)
(defconstant +r-erdp+ #x1038)
(defconstant +r-erdp-hi+ #x103C)
(defconstant +r-db+ #x2000)
;; USBCMD: what a write keeps (RS, INTE, HSEE, EWE, EU3S)
(defconstant +c-writable+ #xC0D)
;; USBSTS: HCHalted, HSE, EINT, and the bits a 1 clears (HSE, EINT, PCD, SRE)
(defconstant +s-hch+ #x1)
(defconstant +s-hse+ #x4)
(defconstant +s-eint+ #x8)
(defconstant +s-sre+ #x400)
(defconstant +s-w1c+ #x41C)
;; PORTSC: PP and PLS RxDetect, the wake enables, the change bits
(defconstant +p-reset+ #x2A0)
(defconstant +p-wake+ #xE000000)
;; TRB types and completion codes ([XHCI] 6.4.6, 6.4.5)
(defconstant +trb-link+ 6)
(defconstant +trb-event-command+ 33)
(defconstant +trb-event-hc+ 37)
(defconstant +trb-event-mfwrap+ 39)
(defconstant +cc-success+ 1)
(defconstant +cc-transaction+ 4)
(defconstant +cc-trb+ 5)
(defconstant +cc-no-slots+ 9)
(defconstant +cc-slot-not-enabled+ 11)
(defconstant +cc-context-state+ 19)
(defconstant +cc-ring-full+ 21)
(defconstant +cc-ring-stopped+ 24)

(defstruct (xhci (:include usb-hc) (:conc-name xhci-))
  (usb2 1 :type u32)                      ; the USB 2 ports, after the USB 3 ones
  (usb3 1 :type u32)                      ; the USB 3 ports, from port 1
  (pending 0 :type u32)                   ; 1: the interrupter has an event to signal
  (slots 0 :type u32)                     ; the enabled slots, bit N - 1 for slot N
  (cmd-dq 0 :type u64)                    ; the command ring's dequeue pointer
  (rcs 0 :type u32)                       ; its consumer cycle state
  (crr 0 :type u32)                       ; 1: it runs
  (er-base 0 :type u64)                   ; the event ring's segment, 0 TRBs when there is none
  (er-size 0 :type u32)
  (er-enq 0 :type u32)                    ; the enqueue pointer's index in the segment
  (pcs 1 :type u32))                      ; the producer cycle state

(defmacro xhci-r (o off) `(dev-reg ,o ,off))

(defun xhci-ports (o) (declare (type xhci o)) (+ (xhci-usb2 o) (xhci-usb3 o)))

(defun xhci-running-p (o)
  "microframes run and commands are served: RS set, and no host system error"
  (declare (type xhci o))
  (and (logbitp 0 (xhci-r o +r-cmd+)) (= (xhci-fault o) 0)))

(defun xhci-set-ports (o usb2 usb3)
  "USB2 USB 2 ports and USB3 USB 3 ones on the root hub, 15 at most in all; the next XHCI-RESET shows them"
  (declare (type xhci o) (type u32 usb2 usb3))
  (setf (xhci-usb2 o) usb2 (xhci-usb3 o) usb3)
  nil)

;;; ---- memory, as the controller masters it: little-endian words ------------------------------

(defun xhci-set-memory (o flat mask limit)
  "the controller's memory: bus address A below LIMIT is the flat address FLAT + (A & MASK)"
  (declare (type xhci o) (type u32 flat mask) (type u64 limit))
  (usb-hc-set-memory o flat mask limit))

(defmacro rd32 (o a) `(usb-hc-rd32 ,o ,a))
(defmacro wr32 (o a v) `(usb-hc-wr32 ,o ,a ,v))
(defmacro rd64 (o a) `(usb-hc-rd64 ,o ,a))
(defmacro reg64 (o off) `(usb-hc-reg64 ,o ,off))

;;; ---- the interrupt ----------------------------------------------------------------------------

(defun irq-update (o)
  "the line: IP, IE and INTE, or HSE and HSEE ([XHCI] 4.17, 5.4.2)"
  (declare (type xhci o))
  (let ((c (xhci-r o +r-cmd+)))
    (declare (type u32 c))
    (setf (dev-irq o)
          (if (or (and (= (logand (xhci-r o +r-iman+) 3) 3) (logbitp 2 c))
                  (and (logbitp 2 (xhci-r o +r-sts+)) (logbitp 3 c)))
              1 0)))
  nil)

(defun xhci-line (o)
  "the interrupt line: 1 while it is up"
  (declare (type xhci o))
  (usb-hc-line o))

(defun interrupter-update (o)
  "pending, EHB clear and IMODC 0: IP, EHB and EINT set, IMODC from IMODI ([XHCI] 4.17.2)"
  (declare (type xhci o))
  (when (and (= (xhci-pending o) 1) (not (logbitp 3 (xhci-r o +r-erdp+)))
             (= (ldb (byte 16 16) (xhci-r o +r-imod+)) 0))
    (setf (xhci-pending o) 0)
    (dev-set-bits o +r-iman+ 1)
    (dev-set-bits o +r-erdp+ 8)
    (dev-set-bits o +r-sts+ +s-eint+)
    (setf (xhci-r o +r-imod+) (dpb (ldb (byte 16 0) (xhci-r o +r-imod+)) (byte 16 16) (xhci-r o +r-imod+))))
  (irq-update o))

;;; ---- the event ring -----------------------------------------------------------------------------

(defun event-write (o d0 d1 d2 d3)
  "the TRB at the enqueue pointer, with the producer cycle state; the pointer moves on"
  (declare (type xhci o) (type u32 d0 d1 d2 d3))
  (let ((a (+ (xhci-er-base o) (* 16 (xhci-er-enq o)))))
    (declare (type u64 a))
    (wr32 o a d0) (wr32 o (+ a 4) d1) (wr32 o (+ a 8) d2) (wr32 o (+ a 12) (logior d3 (xhci-pcs o))))
  (if (< (+ (xhci-er-enq o) 1) (xhci-er-size o))
      (setf (xhci-er-enq o) (+ (xhci-er-enq o) 1))
      (setf (xhci-er-enq o) 0 (xhci-pcs o) (logxor (xhci-pcs o) 1)))
  nil)

(defun ring-step (i k n)
  "index I moved K places on in a ring of N"
  (declare (type u32 i k n))
  (if (>= (+ i k) n) (- (+ i k) n) (+ i k)))

(defun post-event (o d0 d1 d2 d3)
  "an event (its words, D3 without the cycle bit) to the event ring ([XHCI] 4.9.4), the interrupter pending"
  (declare (type xhci o) (type u32 d0 d1 d2 d3))
  (let ((dq (logand (reg64 o +r-erdp+) #xFFFFFFFFFFFFFFF0)) (base (xhci-er-base o)) (n (xhci-er-size o)))
    (declare (type u64 dq base) (type u32 n))
    (cond ((= n 0) (dev-refuse o 0 "xhci: an event with no event ring is lost (ERSTBA not written, or its segment's size refused)"))
          ((or (< dq base) (>= dq (+ base (* 16 n))))
           (dev-refuse o 1 "xhci: an event with ERDP outside the event ring's segment is lost"))
          (t
           (let ((di (wrap 32 (ash (- dq base) -4))))
             (declare (type u32 di))
             (cond ((= (ring-step (xhci-er-enq o) 2 n) di) (event-write o 0 0 (ash +cc-ring-full+ 24) (ash +trb-event-hc+ 10)))
                   ((= (ring-step (xhci-er-enq o) 1 n) di)
                    (dev-refuse o 2 "xhci: an event with the event ring full is lost"))
                   (t (event-write o d0 d1 d2 d3))))
           (setf (xhci-pending o) 1))))
  (interrupter-update o))

(defun event-ring-start (o)
  "ERSTBA written: the ring is the first entry's segment, the enqueue pointer at its start, the cycle state 1"
  (declare (type xhci o))
  (let* ((t0 (logand (reg64 o +r-erstba+) #xFFFFFFFFFFFFFFC0))
         (base (logand (rd64 o t0) #xFFFFFFFFFFFFFFC0)) (n (logand (rd32 o (+ t0 8)) #xFFFF)))
    (declare (type u64 t0 base) (type u32 n))
    (if (or (< n 16) (> n 4096))
        (progn (dev-refuse o 3 "xhci: an event ring segment of fewer than 16 or more than 4096 TRBs is refused: no event ring")
               (setf (xhci-er-size o) 0))
        (setf (xhci-er-base o) base (xhci-er-size o) n))
    (setf (xhci-er-enq o) 0 (xhci-pcs o) 1))
  nil)

(defun erdp-moved (o)
  "ERDP written: the interrupter pending again when events are left past it in the segment"
  (declare (type xhci o))
  (let ((dq (logand (reg64 o +r-erdp+) #xFFFFFFFFFFFFFFF0)) (base (xhci-er-base o)))
    (declare (type u64 dq base))
    (when (and (> (xhci-er-size o) 0) (not (logbitp 3 (xhci-r o +r-erdp+)))
               (>= dq base) (< dq (+ base (* 16 (xhci-er-size o)))) (/= dq (+ base (* 16 (xhci-er-enq o)))))
      (setf (xhci-pending o) 1)))
  (interrupter-update o))

;;; ---- the reset ----------------------------------------------------------------------------------

(defun xhci-reset (o)
  "a hardware reset, and HCRST ([XHCI] 5.4.1): every register at its reset value, no slot, no event ring"
  (declare (type xhci o))
  (dev-reset o)
  (let ((n2 (xhci-usb2 o)) (n3 (xhci-usb3 o)))
    (declare (type u32 n2 n3))
    (setf (xhci-r o +r-caps+) #x01000040
          (xhci-r o +r-hcs1+) (logior (ash (+ n2 n3) 24) (ash 1 8) +xhci-slots+)
          (xhci-r o +r-hcs2+) #xF (xhci-r o +r-hcc1+) #x00080001
          (xhci-r o +r-dboff+) +r-db+ (xhci-r o +r-rtsoff+) +r-mfindex+
          (xhci-r o #x20) #x02000402 (xhci-r o #x24) #x20425355 (xhci-r o #x28) (logior (ash n2 8) (+ n3 1))
          (xhci-r o #x30) #x03000002 (xhci-r o #x34) #x20425355 (xhci-r o #x38) (logior (ash n3 8) 1)))
  (setf (xhci-r o +r-sts+) +s-hch+ (xhci-r o +r-pagesize+) 1 (xhci-r o +r-imod+) 4000
        (xhci-frame-left o) 0 (xhci-pending o) 0 (xhci-slots o) 0 (xhci-cmd-dq o) 0 (xhci-rcs o) 0
        (xhci-crr o) 0 (xhci-er-base o) 0 (xhci-er-size o) 0 (xhci-er-enq o) 0 (xhci-pcs o) 1 (xhci-fault o) 0)
  (dotimes (i (xhci-ports o)) (setf (xhci-r o (+ +r-port+ (* 16 i))) +p-reset+))
  nil)

;;; ---- the commands -----------------------------------------------------------------------------

(defun slot-on-p (o s)
  (declare (type xhci o) (type u32 s))
  (and (>= s 1) (<= s +xhci-slots+) (logbitp (- s 1) (xhci-slots o))))

(defun enable-slot (o)
  "Enable Slot ([XHCI] 4.6.3): the lowest slot not enabled up to MaxSlotsEn -> its ID, or 0"
  (declare (type xhci o))
  (let ((s 0) (top (min +xhci-slots+ (logand (xhci-r o +r-config+) #xFF))))
    (declare (type u32 s top))
    (dotimes (j top)
      (when (and (= s 0) (not (logbitp j (xhci-slots o)))) (setq s (+ j 1))))
    (unless (= s 0) (setf (xhci-slots o) (logior (xhci-slots o) (ash 1 (- s 1)))))
    s))

(defun slot-answer (o slot cc)
  "completion code CC and SLOT, for a command of an enabled slot; Slot Not Enabled for another"
  (declare (type xhci o) (type u32 slot cc))
  (logior (if (slot-on-p o slot) cc +cc-slot-not-enabled+) (ash slot 8)))

(defcommands trb
  :width 32 :state (xhci o) :answers u32 :unknown (+cc-trb+)
  :doc "the command TRBs, by their fourth word ([XHCI] 6.4.3) -> the completion code + 256 x slot, 0 when it is
        refused. The Link TRB is the ring's (RING-COMMANDS)")

(definsn trb no-op "---------------- 010111 ----------"
  +cc-success+)
(definsn trb enable-slot "---------------- 001001 ----------"
  (let ((k (enable-slot o)))
    (declare (type u32 k))
    (if (= k 0) +cc-no-slots+ (logior +cc-success+ (ash k 8)))))
(definsn trb disable-slot "slot:8 -------- 001010 ----------"
  (if (slot-on-p o slot)
      (progn (setf (xhci-slots o) (logand (xhci-slots o) (lognot (ash 1 (- slot 1)))))
             (logior +cc-success+ (ash slot 8)))
      (slot-answer o slot +cc-success+)))
(definsn trb address-device "slot:8 -------- 001011 bsr:1 ---------" (:doc "no device answers")
  (cond ((not (slot-on-p o slot)) (slot-answer o slot +cc-transaction+))
        ((= bsr 1)
         (dev-refuse o 4 "xhci: Address Device with BSR set is refused (a slot in the Default state is not described): the command ring stops there")
         0)
        (t (slot-answer o slot +cc-transaction+))))
(definsn trb configure-endpoint "slot:8 -------- 001100 ----------" (:doc "the slot only Enabled, here and below")
  (slot-answer o slot +cc-context-state+))
(definsn trb evaluate-context "slot:8 -------- 001101 ----------"
  (slot-answer o slot +cc-context-state+))
(definsn trb reset-endpoint "slot:8 -------- 001110 ----------"
  (slot-answer o slot +cc-context-state+))
(definsn trb stop-endpoint "slot:8 -------- 001111 ----------"
  (slot-answer o slot +cc-context-state+))
(definsn trb set-tr-dequeue-pointer "slot:8 -------- 010000 ----------"
  (slot-answer o slot +cc-context-state+))
(definsn trb reset-device "slot:8 -------- 010001 ----------"
  (slot-answer o slot +cc-context-state+))
(definsn trb get-port-bandwidth "---------------- 010101 ----------"
  (dev-refuse o 5 "xhci: Get Port Bandwidth is refused (the ports' bandwidth is not described): the command ring stops there")
  0)
(define-commands trb :run command)

(defun ring-commands (o)
  "the command ring served from its dequeue pointer while the TRBs' cycle bit is RCS ([XHCI] 4.9.3)"
  (declare (type xhci o))
  (let ((go-on 1) (visits +xhci-command-visits+))
    (declare (type u32 go-on visits))
    (loop while (and (= go-on 1) (= (xhci-fault o) 0)) do
      (let* ((a (xhci-cmd-dq o)) (d3 (rd32 o (+ a 12))))
        (declare (type u64 a) (type u32 d3))
        (cond ((or (/= (logand d3 1) (xhci-rcs o)) (= (xhci-fault o) 1)) (setq go-on 0))
              ((= visits 0)
               (dev-refuse o 6 "xhci: the command ring still has TRBs after 16384: its service stops there")
               (setq go-on 0))
              ((= (ldb (byte 6 10) d3) +trb-link+)
               (setq visits (- visits 1))
               (setf (xhci-cmd-dq o) (logand (rd64 o a) #xFFFFFFFFFFFFFFF0))
               (when (logbitp 1 d3) (setf (xhci-rcs o) (logxor (xhci-rcs o) 1))))
              (t
               (setq visits (- visits 1))
               (let ((r (command o d3)))
                 (declare (type u32 r))
                 (if (= r 0)
                     (setq go-on 0)
                     (progn
                       (setf (xhci-cmd-dq o) (+ a 16))
                       (post-event o (wrap 32 a) (wrap 32 (ash a -32)) (ash (logand r #xFF) 24)
                                   (logior (ash (ldb (byte 8 8) r) 24) (ash +trb-event-command+ 10)))))))))))
  nil)

;;; ---- the registers ----------------------------------------------------------------------------

(defun halt (o)
  "HCHalted, the command ring stopped"
  (declare (type xhci o))
  (dev-set-bits o +r-sts+ +s-hch+)
  (setf (xhci-crr o) 0)
  nil)

(defun system-error (o)
  "an access outside the memory, noted, now signalled ([XHCI] 5.4.2): HSE, RS clear, halted"
  (declare (type xhci o))
  (setf (xhci-fault o) 2)
  (dev-set-bits o +r-sts+ +s-hse+)
  (dev-clear-bits o +r-cmd+ 1)
  (halt o)
  (irq-update o))

(defun command-write (o v was)
  "USBCMD written over WAS ([XHCI] 5.4.1)"
  (declare (type xhci o) (type u32 v was))
  (if (logbitp 1 v)
      (xhci-reset o)
      (progn
        (setf (xhci-r o +r-cmd+) (logand v +c-writable+))
        (when (logbitp 8 v) (dev-clear-bits o +r-sts+ +s-sre+))       ; CSS
        (when (logbitp 9 v) (dev-set-bits o +r-sts+ +s-sre+))         ; CRS: nothing saved
        (cond ((and (logbitp 0 v) (not (logbitp 0 was)) (= (xhci-fault o) 0))
               (dev-clear-bits o +r-sts+ +s-hch+)
               (setf (xhci-frame-left o) +xhci-uframe-ticks+))
              ((not (logbitp 0 v)) (halt o)))))
  (irq-update o))

(defun crcr-write-hi (o)
  "CRCR's high word written: CS or CA stop the running ring; a ring not running takes RCS and the pointer
   ([XHCI] 5.4.5)"
  (declare (type xhci o))
  (let ((lo (xhci-r o +r-crcr+)))
    (declare (type u32 lo))
    (cond ((= (xhci-crr o) 1)
           (unless (= (logand lo 6) 0)
             (setf (xhci-crr o) 0)
             (let ((a (xhci-cmd-dq o)))
               (declare (type u64 a))
               (post-event o (wrap 32 a) (wrap 32 (ash a -32)) (ash +cc-ring-stopped+ 24) (ash +trb-event-command+ 10)))))
          (t (setf (xhci-cmd-dq o) (logand (reg64 o +r-crcr+) #xFFFFFFFFFFFFFFC0) (xhci-rcs o) (logand lo 1))))
    (setf (xhci-r o +r-crcr+) 0 (xhci-r o +r-crcr-hi+) 0))
  nil)

;;; The registers ([XHCI] 5.3-5.6). A write is by byte lanes; V is the word that the lanes make of the old one (OLD),
;;; WRITTEN the bytes written. The capabilities, PAGESIZE and the reserved words are not writable.
(defdevice xhci-regs :size #x4000 :lanes t :aligned t :state (xhci o :declared t) :rest (xhci-r o off))
(defdevreg xhci-regs caps    #x00 :access :ro :place (xhci-r o +r-caps+))
(defdevreg xhci-regs hcsparams1 #x04 :access :ro :place (xhci-r o +r-hcs1+))
(defdevreg xhci-regs hcsparams2 #x08 :access :ro :place (xhci-r o +r-hcs2+))
(defdevreg xhci-regs hccparams1 #x10 :access :ro :place (xhci-r o +r-hcc1+))
(defdevreg xhci-regs dboff   #x14 :access :ro :place (xhci-r o +r-dboff+))
(defdevreg xhci-regs rtsoff  #x18 :access :ro :place (xhci-r o +r-rtsoff+))
(defdevreg xhci-regs usbcmd  #x40 :place (xhci-r o +r-cmd+) :write ((command-write o v old)))
(defdevreg xhci-regs usbsts  #x44 :place (xhci-r o +r-sts+)
  :fields ((halted 0 2 :ro) (hse 2 1 :w1c) (eint 3 1 :w1c) (pcd 4 1 :w1c) (state 5 5 :ro) (sre 10 1 :w1c) (other 11 21 :ro))
  :write ((irq-update o)))
(defdevreg xhci-regs pagesize #x48 :access :ro :place (xhci-r o +r-pagesize+))
(defdevreg xhci-regs dnctrl  #x54 :place (xhci-r o +r-dnctrl+) :fields ((notify 0 16) (other 16 16 :ro)))
;; CRCR is written and reads as CRR alone; its high word takes the pointer
(defdevreg xhci-regs crcr-low  #x58 :place (xhci-r o +r-crcr+) :read (if (= (xhci-crr o) 1) 8 0))
(defdevreg xhci-regs crcr-high #x5C :place (xhci-r o +r-crcr-hi+) :read 0 :write ((crcr-write-hi o)))
(defdevreg xhci-regs dcbaap-low  #x70 :place (xhci-r o +r-dcbaap+) :fields ((low 0 6 :ro) (base 6 26)))
(defdevreg xhci-regs dcbaap-high #x74 :place (xhci-r o +r-dcbaap-hi+))
(defdevreg xhci-regs config  #x78 :place (xhci-r o +r-config+) :fields ((slots 0 8) (other 8 24 :ro)))
;; PORTSC of the ports that there are: a 1 to a change bit does nothing, none is set; the wake enables are kept
(defdevreg xhci-regs portsc (#x440 :count 15 :stride 16) :place (xhci-r o (+ +r-port+ (* i 16)))
  :fields ((low 0 25 :ro) (wake 25 3) (high 28 4 :ro)) :when (< i (xhci-ports o)))
;; interrupter 0
(defdevreg xhci-regs iman    #x1020 :place (xhci-r o +r-iman+) :fields ((ip 0 1 :w1c) (ie 1 1) (other 2 30 :ro))
  :write ((irq-update o)))
(defdevreg xhci-regs imod    #x1024 :place (xhci-r o +r-imod+) :write ((interrupter-update o)))
(defdevreg xhci-regs erstsz  #x1028 :place (xhci-r o +r-erstsz+) :fields ((size 0 16) (other 16 16 :ro)))
(defdevreg xhci-regs erstba-low  #x1030 :place (xhci-r o +r-erstba+) :fields ((low 0 6 :ro) (base 6 26)))
(defdevreg xhci-regs erstba-high #x1034 :place (xhci-r o +r-erstba-hi+) :write ((event-ring-start o)))
(defdevreg xhci-regs erdp-low  #x1038 :place (xhci-r o +r-erdp+) :fields ((desi 0 3) (ehb 3 1 :w1c) (pointer 4 28))
  :write ((erdp-moved o)))
(defdevreg xhci-regs erdp-high #x103C :place (xhci-r o +r-erdp-hi+) :write ((erdp-moved o)))
;; the doorbells: the host's (a 0 rings the command ring), the slots' (which read 0 and are written by nothing here)
(defdevreg xhci-regs doorbell0 #x2000 :keep 0 :read 0
  :write ((when (and (= (logand written #xFF) 0) (xhci-running-p o))
            (setf (xhci-crr o) 1)
            (ring-commands o))))
(defdevreg xhci-regs doorbells (#x2004 :count 32) :keep 0 :read 0)
;; above them the words keep what is written
(defdevreg xhci-regs above (#x2084 :count 2015) :place (xhci-r o (+ #x2084 (* i 4))))
(define-device-access xhci-regs :read xhci-regs-read :write xhci-regs-write)

(defun xhci-read (o off)
  "the register word at byte offset OFF"
  (declare (type xhci o) (type u32 off))
  (xhci-regs-read o off))

(defun xhci-write (o off v mask)
  "the lanes MASK selects of V to the register word at byte offset OFF"
  (declare (type xhci o) (type u32 off v mask))
  (xhci-regs-write o off v mask)
  (when (= (xhci-fault o) 1) (system-error o))
  nil)

;;; ---- time ----------------------------------------------------------------------------------------

(defun uframe-boundary (o)
  "a microframe's start: MFINDEX, and an MFINDEX Wrap Event with EWE when it wraps ([XHCI] 5.5.1, 6.4.2.8)"
  (declare (type xhci o))
  (let ((now (logand (+ (xhci-r o +r-mfindex+) 1) #x3FFF)))
    (declare (type u32 now))
    (setf (xhci-r o +r-mfindex+) now)
    (when (and (= now 0) (logbitp 10 (xhci-r o +r-cmd+)))
      (post-event o 0 0 (ash +cc-success+ 24) (ash +trb-event-mfwrap+ 10))
      (when (= (xhci-fault o) 1) (system-error o))))
  nil)

(defun xhci-advance (o ticks)
  "TICKS ticks of 250 ns pass: the microframe boundaries they cross, IMODC counting down"
  (declare (type xhci o) (type u32 ticks))
  (let ((n ticks))
    (declare (type u32 n))
    (loop while (and (xhci-running-p o) (/= n 0)) do
      (let* ((c (ldb (byte 16 16) (xhci-r o +r-imod+)))
             (step (min n (min (xhci-frame-left o) (if (= c 0) #xFFFFFFFF c)))))
        (declare (type u32 c step))
        (setq n (- n step))
        (unless (= c 0)
          (setf (xhci-r o +r-imod+) (dpb (- c step) (byte 16 16) (xhci-r o +r-imod+)))
          (when (= c step) (interrupter-update o)))
        (setf (xhci-frame-left o) (- (xhci-frame-left o) step))
        (when (= (xhci-frame-left o) 0)
          (setf (xhci-frame-left o) +xhci-uframe-ticks+)
          (uframe-boundary o)))))
  nil)

(defun xhci-to-event (o)
  "the ticks to the next microframe boundary or to the end of interrupt moderation with an event pending, or
   +XHCI-NEVER+ when the controller is halted"
  (declare (type xhci o))
  (let ((c (ldb (byte 16 16) (xhci-r o +r-imod+))))
    (declare (type u32 c))
    (cond ((not (xhci-running-p o)) +xhci-never+)
          ((and (= (xhci-pending o) 1) (/= c 0)) (min c (xhci-frame-left o)))
          (t (xhci-frame-left o)))))
