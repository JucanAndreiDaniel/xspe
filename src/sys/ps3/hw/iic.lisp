;;;; iic.lisp - the Cell's internal interrupt controller (IIC): its queues, its ports and the PPU threads' signal.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The IIC takes interrupt packets and presents them to the two PPU
;;;; threads ([CBEREG] 6, [CBEHB] 9.6). Its registers, from BE_MMIO_Base
;;;; ([CBEREG] Table 6-1):
;;;;
;;;;   x'508400' IIC_IPP0, read without a side effect; x'508408' the same,
;;;;     read destructively. x'508410' IIC_IGP0 (write only). x'508418'
;;;;     IIC_CPL0. x'508420' to x'508438': the same four for thread 1.
;;;;   x'508440' IIC_IR, the routing of IIC_IS's interrupt. x'508448' IIC_IS.
;;;;
;;;; Bits below are LSB-0 (the manuals number them MSB-0 in 64 bits).
;;;;
;;;; A packet carries a priority (4 bits: [CBEHB] 9.6.2.3, the low four of
;;;; CBEA's eight are not implemented), a class (2 bits) and its source, the
;;;; ISRC (BIF node ID, unit ID: [CBEHB] Table 9-24). Its destination is a
;;;; BIF node and unit: unit x'E' is thread 0 and x'F' thread 1 ([CBEHB]
;;;; Table 9-21). The PS3 has one Cell, node 0 *(unverified: the PS3's BIF
;;;; node ID is not in a document here)*.
;;;;
;;;; Each thread's queue has one entry for each of the 16 priorities, and
;;;; one more latch for each priority for the interrupts of its IGP
;;;; ([CBEHB] 9.6.2.3, 9.6.2.4). A second IGP write of a pending priority
;;;; changes nothing (the interrupts merge). A packet whose priority's entry
;;;; is full gets a retry response on the EIB, and its sender holds it
;;;; ([CBEHB] 9.6.4.3). After a destructive read of a pending port, the IIC
;;;; sends an interrupt-reissue on the EIB when it gave a retry since its
;;;; last reissue, whatever the priority and thread (9.6.2.3). Each sender
;;;; then sends its held packets to this node again, and a packet that
;;;; finds its entry full again is held again. Every sender here does the
;;;; same, so the held packets are one table of the EIB's (IIC-HELD); a
;;;; packet that finds that table full is named and counted *(a gap)*.
;;;;
;;;; The pending port shows the valid entry of the highest priority (the
;;;; lowest number): V (bit 31), T (bit 30: 1 for an IGP interrupt), the
;;;; class (17:16), the ISRC (15:8) and the priority (7:4); class and ISRC
;;;; read 0 for an IGP interrupt. When an IGP latch and a packet hold the
;;;; same priority, the IGP's shows first *(unverified: [CBEHB] 9.6.2.4
;;;; only advises handlers to check the IGP first)*. A destructive read
;;;; takes the entry out and sets CPL to its priority (CPL's five bits 7:3
;;;; take the priority's four and a 0, [CBEHB] 9.6.2.2).
;;;;
;;;; The thread's external interrupt signal is active while the shown
;;;; entry's priority is numerically less than CPL's (as five bits: the
;;;; priority with a 0 below it). The thread takes it as an external
;;;; interrupt (0x500) when MSR[EE] allows (cpu.lisp); the interrupt is
;;;; deferred, not lost, while it is masked ([CBEHB] 9.6.2.3).
;;;;
;;;; IIC_IS collects the MIC's, EIB's, TKM's, I/O translation's and the
;;;; performance monitor's conditions: ELDI (bit 4), MATBFI (3), ATI (2),
;;;; PMI (1), TKM (0) *(the name of bit 0 is cut from our copy of [CBEREG]
;;;; 6.2.8)*. When it becomes nonzero the IIC sends a class 1 packet, from
;;;; ISRC unit x'E', with IIC_IR's priority (15:12) to IIC_IR's node (7:4)
;;;; and unit (3:0) ([CBEHB] 9.6.4.1). A write of 1 resets a bit; a write
;;;; of 0 has no effect. None of those units raises a condition yet.

(in-package :sys.ps3.hw)

(defconstant +iic-lo+ #x20000508400)
(defconstant +iic-hi+ #x20000508450)
(defconstant +iic-node+ 0)                   ; the PS3's Cell's BIF node ID (unverified, above)
(defconstant +isrc-iic+ #x0E)                ; the IIC's own ISRC: node 0, unit x'E'

(declaim (type (simple-array u32 (2)) *iic-ext* *iic-igp* *iic-cpl*)
         (type (simple-array u32 (32)) *iic-src*)
         (type u64 *iic-lost*)
         (type (simple-array u32 (16)) *iic-held*) (type u32 *iic-nheld* *iic-retried*) (type u64 *iic-reissues*))
(defparameter *iic-ext* (make-array 2 :element-type 'u32 :initial-element 0))   ; bit p: an entry of priority p
(defparameter *iic-igp* (make-array 2 :element-type 'u32 :initial-element 0))   ; bit p: an IGP latch of priority p
(defparameter *iic-src* (make-array 32 :element-type 'u32 :initial-element 0))  ; [t*16+p]: class<<8 | ISRC
(defparameter *iic-cpl* (make-array 2 :element-type 'u32 :initial-element 0))
(defparameter *iic-lost* 0)                  ; packets that found the held table full
(defconstant +iic-held-max+ 16)
(defparameter *iic-held* (make-array 16 :element-type 'u32 :initial-element 0))   ; dest<<16 | prio<<12 | class<<8 | isrc
(defparameter *iic-nheld* 0)                 ; the packets the senders hold after a retry
(defparameter *iic-retried* 0)               ; 1: a retry given since the last interrupt-reissue
(defparameter *iic-reissues* 0)

;;; The registers, thread I's four 0x20 I on. The pending ports are read only: a write has no effect. What a read of IGP
;;; gives, 0, is our choice.
(defdevice iic :size #x80 :width 64)
(defdevreg iic ipp      (#x00 :count 2 :stride #x20) :access :ro :read (iic-ipp i))
(defdevreg iic ipp-take (#x08 :count 2 :stride #x20) :access :ro :read (iic-take i) :read-acts t)
(defdevreg iic igp      (#x10 :count 2 :stride #x20) :keep 0
  :write ((setf (aref *iic-igp* i) (logior (aref *iic-igp* i) (ash 1 (ldb (byte 4 4) v))))))
(defdevreg iic cpl      (#x18 :count 2 :stride #x20) :place (aref *iic-cpl* i) :keep #xF8)
(defdevreg iic ir       #x40 :keep #xF0FF)
(defdevreg iic is       #x48 :fields ((conditions 0 5 :w1c)))

(defun iic-reset ()
  (dotimes (k 2) (setf (aref *iic-ext* k) 0 (aref *iic-igp* k) 0 (aref *iic-cpl* k) 0))
  (dotimes (i 32) (setf (aref *iic-src* i) 0))
  (iic-registers-reset)
  (setq *iic-lost* 0 *iic-nheld* 0 *iic-retried* 0 *iic-reissues* 0)
  nil)

(defun iic-retry (dest prio class isrc)
  "the packet's retry response: its sender holds it until the next interrupt-reissue ([CBEHB] 9.6.4.3)"
  (declare (type u32 dest prio class isrc))
  (setq *iic-retried* 1)
  (if (< *iic-nheld* +iic-held-max+)
      (progn (setf (aref *iic-held* *iic-nheld*)
                   (logior (ash (logand dest #xFF) 16) (ash (logand prio #xF) 12) (ash (logand class 3) 8)
                           (logand isrc #xFF)))
             (setq *iic-nheld* (+ *iic-nheld* 1)))
      (progn (setq *iic-lost* (+ *iic-lost* 1))
             (when (= *iic-lost* 1)
               (say 0 "ps3: iic: more than " (udec +iic-held-max+) " packets held after a retry: the packet from "
                    (hex isrc 2) " is lost (counted)"))))
  nil)

(defun iic-send (dest prio class isrc)
  "an interrupt packet of priority PRIO (4 bits), class CLASS and source ISRC to the destination DEST (node,
   unit: 8 bits), as the EIB delivers it"
  (declare (type u32 dest prio class isrc))
  (let ((unit (logand dest #xF)) (node (ash dest -4)))
    (declare (type u32 unit node))
    (if (and (= node +iic-node+) (>= unit #xE))
        (let ((k (- unit #xE)) (bit (ash 1 prio)))
          (declare (type u32 k bit))
          (if (= (logand (aref *iic-ext* k) bit) 0)
              (setf (aref *iic-ext* k) (logior (aref *iic-ext* k) bit)
                    (aref *iic-src* (+ (* k 16) prio)) (logior (ash class 8) isrc))
              (iic-retry dest prio class isrc)))
        (progn
          (setq *iic-lost* (+ *iic-lost* 1))
          (say 1 "ps3: iic: a packet from " (hex isrc 2) " to " (hex dest 2)
               " goes outside the Cell's threads: not described (counted)"))))
  nil)

(defun iic-reissue ()
  "the interrupt-reissue after a destructive read, when a retry was given since the last ([CBEHB] 9.6.2.3): the held
   packets sent again, in their order"
  (when (= *iic-retried* 1)
    (setq *iic-retried* 0 *iic-reissues* (+ *iic-reissues* 1))
    (let ((n *iic-nheld*))
      (declare (type u32 n))
      (setq *iic-nheld* 0)
      (dotimes (i n)
        (let ((h (aref *iic-held* i)))
          (declare (type u32 h))
          (iic-send (ldb (byte 8 16) h) (ldb (byte 4 12) h) (ldb (byte 2 8) h) (ldb (byte 8 0) h))))))
  nil)

(defun iic-ipp (k)
  "thread K's pending port as a read shows it, 0 when nothing is pending"
  (declare (type u32 k))
  (let ((igp (aref *iic-igp* k)) (ext (aref *iic-ext* k)) (v 0))
    (declare (type u32 igp ext) (type u64 v))
    (dotimes (p 16)
      (when (= v 0)
        (cond ((/= (logand igp (ash 1 p)) 0) (setq v (logior #xC0000000 (ash p 4))))
              ((/= (logand ext (ash 1 p)) 0)
               (setq v (logior #x80000000 (ash (aref *iic-src* (+ (* k 16) p)) 8) (ash p 4)))))))
    v))

(defun iic-take (k)
  "a destructive read of thread K's pending port: its value, the entry taken out, CPL set to its priority"
  (declare (type u32 k))
  (let ((v (iic-ipp k)))
    (declare (type u64 v))
    (unless (= v 0)
      (let ((p (ldb (byte 4 4) v)))
        (declare (type u32 p))
        (if (/= (logand v #x40000000) 0)
            (setf (aref *iic-igp* k) (logand (aref *iic-igp* k) (lognot (ash 1 p))))
            (setf (aref *iic-ext* k) (logand (aref *iic-ext* k) (lognot (ash 1 p)))))
        (setf (aref *iic-cpl* k) (ash p 4))))
    (iic-reissue)
    v))

(defun iic-signal (k)
  "1 while thread K's external interrupt signal is active"
  (declare (type u32 k))
  (let ((v (iic-ipp k)))
    (declare (type u64 v))
    (if (and (/= v 0) (< (logand v #xF0) (aref *iic-cpl* k))) 1 0)))

(defun iic-is-set (bits)
  "conditions BITS raised in IIC_IS: its class 1 packet when the register becomes nonzero"
  (declare (type u64 bits))
  (let ((was *iic-is*))
    (setq *iic-is* (logior *iic-is* (logand bits #x1F)))
    (when (and (= was 0) (/= *iic-is* 0))
      (iic-send (logand *iic-ir* #xFF) (ldb (byte 4 12) *iic-ir*) 1 (logior (ash +iic-node+ 4) +isrc-iic+))))
  nil)

(defun iic-p (pa size)
  "1 when PA is one of the IIC's registers, accessed as 64 bits"
  (declare (type u64 pa size))
  (if (and (>= pa +iic-lo+) (< pa +iic-hi+) (= (logand pa 7) 0) (= size 8)) 1 0))

(define-device-access iic :read iic-word :write iic-set-word)

(defun iic-read (pa)
  (declare (type u64 pa))
  (iic-word (wrap 32 (- pa +iic-lo+))))

(defun iic-write (pa v)
  (declare (type u64 pa v))
  (iic-set-word (wrap 32 (- pa +iic-lo+)) v)
  nil)
