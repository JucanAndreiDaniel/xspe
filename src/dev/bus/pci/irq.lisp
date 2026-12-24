;;;; irq.lisp - a PCI function's interrupts: MSI, MSI-X with its table and PBA, INTx when both are off, the messages.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Every PCI device of src/dev signals through one of these (a slot of its
;;;; struct, PCI-IRQ). The registers are [NVME14] 2.3's (MSI) and 2.4's
;;;; (MSI-X), which give the PCI capabilities' layout for any function; the
;;;; MSI-X table entry is [PCIREGS]'s and [FBSDPCI]'s (the PCI
;;;; specifications are not public); MSI-X's masking and pending bits are
;;;; [NVME14] 7.5.2's; the rest of MSI's and MSI-X's behaviour is [QEMU]'s
;;;; (hw/pci/msi.c, hw/pci/msix.c, read for facts), named where used.
;;;;
;;;; - What a device has (PCI-IRQ-SETUP): an MSI-X table of 1 to 32 entries,
;;;;   or none, at the BAR offsets it gives (BIR in their low 3 bits); an MSI
;;;;   capability asking for 1, 2, 4, 8, 16 or 32 vectors, or none, always
;;;;   64-bit and with per-vector masking (the 24-byte layout of 2.3).
;;;; - The device reads and writes the capabilities' words through this
;;;;   (PCI-IRQ-MSI-READ, -WRITE, PCI-IRQ-MSIX-READ, -WRITE: the byte offset
;;;;   in the capability; the first word's ID and next pointer are the
;;;;   device's), and the table and PBA in its BAR (PCI-IRQ-TABLE-READ,
;;;;   -WRITE, PCI-IRQ-PBA-READ: the offset from their start). It tells this
;;;;   its CMD (PCI-IRQ-COMMAND: BME, Interrupt Disable) and its power state
;;;;   (PCI-IRQ-POWER).
;;;; - The device signals two ways. PCI-IRQ-LEVELS gives its interrupt
;;;;   status, a bit a vector, as levels: with MSI and MSI-X off, bit 0 is
;;;;   INTA# (PCI-IRQ-LINE) while CMD.ID is clear and the function is in D0,
;;;;   and PCI-IRQ-STATUS is CMD's STS.IS; with MSI or MSI-X on, each bit
;;;;   that rises sends its vector's message ([NVME14] 7.5.1). PCI-IRQ-PULSE
;;;;   is an event of one vector (a device that signals each event, as an
;;;;   NVMe controller each completion under MSI-X, 7.5.2): its message with
;;;;   MSI or MSI-X on, nothing with both off (the levels drive INTA#).
;;;; - Which one: MSI when its MSIE is set; else MSI-X when its MXE is set
;;;;   (2.4.2: "If set to '1' and the MSI Enable bit ... is cleared to
;;;;   '0'"); else INTx. Both set is refused, said once, and MSI is used.
;;;; - MSI (2.3): MME, from 0 to MMC, gives 2^MME vectors; an MME written
;;;;   past MMC is refused, said once, and MMC is kept ([QEMU] clamps it).
;;;;   Vector V's message is Message Address and Message Data with its low
;;;;   MME bits replaced by V ([QEMU]'s msi_prepare_message); a vector past
;;;;   those allocated uses V modulo their number *(this description's
;;;;   choice: fewer vectors than asked share them)*. A masked vector's
;;;;   message sets its pending bit (read only, as [QEMU]'s), and goes when
;;;;   it is unmasked. Message Address is dword aligned, Message Data 16
;;;;   bits; the mask bits of the vectors capable take a write.
;;;; - MSI-X (2.4, 7.5.2): the table's entries are Message Address (dword
;;;;   aligned), its upper half, Message Data and Vector Control, whose Mask
;;;;   bit alone takes a write and is set at reset ([QEMU]). A vector masked
;;;;   by its entry or by the Function Mask sets its PBA bit; its message
;;;;   goes when both clear. Vector V's message is its entry's address and
;;;;   data at the time it goes.
;;;; - A message is a memory write: while bus mastering is off (CMD.BME) or
;;;;   the function is not in D0 ([NVME14] 2.2.3: "interrupts are blocked")
;;;;   it waits as a pending bit, sent when both end. A pending bit stays set
;;;;   when the event behind it is gone ([QEMU]'s).
;;;; - Delivery. A message sent joins the machine's message queue (one for
;;;;   every function: the writes the root complex sees, in order), with the
;;;;   function's requester ID (PCI-IRQ-SET-SOURCE: bus << 8 | device << 3 |
;;;;   function). The machine routes each to its interrupt controller by
;;;;   its address and data (PCI-MSG-COUNT, PCI-MSG-ADDRESS, PCI-MSG-DATA,
;;;;   PCI-MSG-SOURCE, PCI-MSG-CONSUME). It holds +PCI-MESSAGES+; one sent
;;;;   past that is dropped, said once with its source.

(in-package :dev.bus.pci)

(defconstant +pci-vectors+ 32)
(defconstant +pci-messages+ 256)

;; the reasons refused, a bit each of PCI-IRQ-REFUSED
(defconstant +rf-setup+ 0)
(defconstant +rf-mme+ 1)
(defconstant +rf-both+ 2)
(defconstant +rf-vector+ 3)

(defstruct (pci-irq (:conc-name pq-))
  (source 0 :type u32)                    ; the requester ID: bus << 8 | device << 3 | function
  (x-size 0 :type u32)                    ; MSI-X table entries, 0: no MSI-X capability
  (x-table 0 :type u32)                   ; MTAB: the table's BAR offset | BIR
  (x-pba 0 :type u32)                     ; MPBA: the PBA's
  (m-vectors 0 :type u32)                 ; MSI vectors capable (1 to 32), 0: no MSI capability
  ;; MSI-X: Message Control's stored bits (MSIX-CAP CONTROL: its word), the table, the pending bits
  (x-mc 0 :type u32)
  (x-lo (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (x-hi (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (x-data (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (x-ctl (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (x-pend 0 :type u32)
  ;; MSI: Message Control's stored bits (MSI-CAP CONTROL: its word), the message, the mask and pending bits
  (m-mc 0 :type u32)
  (m-lo 0 :type u32) (m-hi 0 :type u32) (m-data 0 :type u32) (m-mask 0 :type u32) (m-pend 0 :type u32)
  ;; the device's side
  (levels 0 :type u32)                    ; its interrupt status, a bit a vector
  (cmd 0 :type u32)                       ; its CMD: BME (bit 2), Interrupt Disable (bit 10)
  (d0 1 :type u32)                        ; 1: the function is in D0
  (refused 0 :type u32))                  ; the reasons already said, a bit each

(defmacro refuse (q bit &rest items)
  "say ITEMS (as SAY takes them) the first time function Q refuses reason BIT"
  `(unless (logbitp ,bit (pq-refused ,q))
     (setf (pq-refused ,q) (logior (pq-refused ,q) (ash 1 ,bit)))
     (say 0 ,@items)))

(defun pci-irq-refused (q) (declare (type pci-irq q)) (pq-refused q))

;;; ---- the capabilities' registers ---------------------------------------------------------------

;; REL is the byte offset in a capability: the windows are all of it, so none wraps. The first word's ID is the
;; capability's, its next pointer the device's (PCI-IRQ-MSI-READ, -MSIX-READ), MC its upper half.
(defdevice msi-cap :size #x100000000 :order :le :lanes t :state (pci-irq q :declared t))
(defdevreg msi-cap control #x00 :place (pq-m-mc q)
  :ones #x01800005                                              ; CID 05h, C64, PVM
  :fields ((msie 16) (mmc 17 3 :is (msi-mmc q)) (mme 20 3))
  :write ((let ((mme (devfield msi-cap control mme)) (mmc (msi-mmc q)))
            (declare (type u32 mme mmc))
            (when (> mme mmc)
              (refuse q +rf-mme+ "pci: requester " (hex (pq-source q) 4) "'s MSI MME written " (udec mme)
                      ", past its MMC " (udec mmc) ": it takes " (udec mmc))
              (set-devfield msi-cap control mme mmc)))
          (when (and (msi-on-p q) (= (devfield msix-cap control mxe) 1))
            (refuse q +rf-both+ "pci: requester " (hex (pq-source q) 4) " has MSI and MSI-X both enabled:"
                    " MSI is used"))
          (when (and (msi-on-p q) (not (logbitp 16 old)))
            (setf (pq-m-pend q) (logand (pq-m-pend q) (wrap 32 (- (ash 1 (msi-count q)) 1)))))))
(defdevreg msi-cap address    #x04 :place (pq-m-lo q) :keep #xFFFFFFFC)
(defdevreg msi-cap upper      #x08 :place (pq-m-hi q))
(defdevreg msi-cap data       #x0C :place (pq-m-data q) :keep #xFFFF)
(defdevreg msi-cap mask-bits  #x10 :place (pq-m-mask q)         ; of the vectors capable
  :write ((setf (pq-m-mask q) (logand (pq-m-mask q) (wrap 32 (- (ash 1 (pq-m-vectors q)) 1))))))
(defdevreg msi-cap pending    #x14 :access :ro :place (pq-m-pend q))

(defdevice msix-cap :size #x100000000 :order :le :lanes t :state (pci-irq q :declared t))
(defdevreg msix-cap control #x0 :place (pq-x-mc q)
  :ones #x11                                                    ; CID 11h
  :fields ((ts 16 11 :is (- (max 1 (pq-x-size q)) 1)) (fm 30) (mxe 31))
  :write ((when (and (msi-on-p q) (= (devfield msix-cap control mxe) 1))
            (refuse q +rf-both+ "pci: requester " (hex (pq-source q) 4) " has MSI and MSI-X both enabled:"
                    " MSI is used"))
          (retry q)))
(defdevreg msix-cap table #x4 :access :ro :place (pq-x-table q))
(defdevreg msix-cap pba   #x8 :access :ro :place (pq-x-pba q))

;;; ---- the message queue -------------------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 64) (256)) *pci-msg-addr*)
         (type (simple-array (unsigned-byte 32) (256)) *pci-msg-data* *pci-msg-src*)
         (type u32 *pci-msg-n* *pci-msg-full*))
(defparameter *pci-msg-addr* (make-array 256 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *pci-msg-data* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *pci-msg-src* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *pci-msg-n* 0)
(defparameter *pci-msg-full* 0)          ; 1: a message was dropped (said once)

(defun pci-msg-count () "the messages sent and not yet consumed" *pci-msg-n*)

(defun pci-msg-address (i)
  "the Ith oldest message's address"
  (declare (type u32 i))
  (aref *pci-msg-addr* (logand i 255)))
(defun pci-msg-data (i) "its data" (declare (type u32 i)) (aref *pci-msg-data* (logand i 255)))
(defun pci-msg-source (i) "its requester ID" (declare (type u32 i)) (aref *pci-msg-src* (logand i 255)))

(defun pci-msg-consume (n)
  "the N oldest messages taken by the machine"
  (declare (type u32 n))
  (let ((k (min n *pci-msg-n*)))
    (declare (type u32 k))
    (dotimes (i (- *pci-msg-n* k))
      (setf (aref *pci-msg-addr* i) (aref *pci-msg-addr* (+ i k)) (aref *pci-msg-data* i) (aref *pci-msg-data* (+ i k))
            (aref *pci-msg-src* i) (aref *pci-msg-src* (+ i k))))
    (setq *pci-msg-n* (- *pci-msg-n* k)))
  nil)

(defun pci-msg-reset () "no message waiting" (setq *pci-msg-n* 0 *pci-msg-full* 0) nil)

(defun send (q addr data)
  "function Q's message: the write of DATA to ADDR, queued for the machine"
  (declare (type pci-irq q) (type u64 addr) (type u32 data))
  (if (>= *pci-msg-n* +pci-messages+)
      (when (= *pci-msg-full* 0)
        (setq *pci-msg-full* 1)
        (say 0 "pci: " (udec +pci-messages+) " messages wait for the machine already: one of requester "
             (hex (pq-source q) 4) " (" (hex data 8) " to " (hex addr 16) ") is dropped"))
      (setf (aref *pci-msg-addr* *pci-msg-n*) addr (aref *pci-msg-data* *pci-msg-n*) data
            (aref *pci-msg-src* *pci-msg-n*) (pq-source q) *pci-msg-n* (+ *pci-msg-n* 1)))
  nil)

;;; ---- setup, the device's state -----------------------------------------------------------------

(defun pci-irq-setup (q x-size x-table x-pba m-vectors)
  "function Q's capabilities: an MSI-X table of X-SIZE entries (0: none) at BAR offset X-TABLE, its PBA at X-PBA (both
   with their BIR in the low 3 bits); an MSI capability for M-VECTORS (1, 2, 4, 8, 16 or 32; 0: none)"
  (declare (type pci-irq q) (type u32 x-size x-table x-pba m-vectors))
  (let ((xs (min x-size +pci-vectors+)) (mv 0))
    (declare (type u32 xs mv))
    (dotimes (k 6) (when (<= (ash 1 k) m-vectors) (setq mv (ash 1 k))))
    (when (or (/= xs x-size) (/= mv m-vectors))
      (refuse q +rf-setup+ "pci: requester " (hex (pq-source q) 4) " asked for " (udec x-size) " MSI-X entries and "
              (udec m-vectors) " MSI vectors: it has " (udec xs) " and " (udec mv)
              " (32 entries at most, MSI vectors a power of 2 to 32)"))
    (setf (pq-x-size q) xs (pq-x-table q) x-table (pq-x-pba q) x-pba (pq-m-vectors q) mv))
  nil)

(defun pci-irq-reset (q)
  "the function's reset: MSI and MSI-X off, every MSI-X entry masked, no pending bit, no level, CMD 0, D0"
  (declare (type pci-irq q))
  (dotimes (v +pci-vectors+)
    (setf (aref (pq-x-lo q) v) 0 (aref (pq-x-hi q) v) 0 (aref (pq-x-data q) v) 0 (aref (pq-x-ctl q) v) 1))
  (setf (pq-x-mc q) 0 (pq-x-pend q) 0 (pq-m-mc q) 0 (pq-m-lo q) 0 (pq-m-hi q) 0 (pq-m-data q) 0 (pq-m-mask q) 0
        (pq-m-pend q) 0 (pq-levels q) 0 (pq-cmd q) 0 (pq-d0 q) 1)
  nil)

(defun pci-irq-set-source (q rid)
  "the function's requester ID: bus << 8 | device << 3 | function"
  (declare (type pci-irq q) (type u32 rid))
  (setf (pq-source q) (logand rid #xFFFF))
  nil)

(defun msi-on-p (q) (declare (type pci-irq q)) (= (devfield msi-cap control msie) 1))
(defun msix-on-p (q) (declare (type pci-irq q)) (and (= (devfield msix-cap control mxe) 1) (not (msi-on-p q))))

(defun pci-irq-msi-enabled-p (q) "MSI is what the function signals with" (declare (type pci-irq q)) (msi-on-p q))
(defun pci-irq-msix-enabled-p (q) "MSI-X is" (declare (type pci-irq q)) (msix-on-p q))

(defun held-p (q)
  "a message cannot go now: bus mastering off, or the function not in D0"
  (declare (type pci-irq q))
  (or (not (logbitp 2 (pq-cmd q))) (= (pq-d0 q) 0)))

(defun msi-mmc (q)
  "MSI's MMC: log2 of the vectors capable"
  (declare (type pci-irq q))
  (if (= (pq-m-vectors q) 0) 0 (- (integer-length (pq-m-vectors q)) 1)))

(defun msi-count (q)
  "the MSI vectors allocated: 2^MME"
  (declare (type pci-irq q))
  (ash 1 (devfield msi-cap control mme)))

(defun x-masked-p (q v)
  (declare (type pci-irq q) (type u32 v))
  (or (= (devfield msix-cap control fm) 1) (logbitp 0 (aref (pq-x-ctl q) v))))

(defun x-send (q v)
  (declare (type pci-irq q) (type u32 v))
  (send q (logior (aref (pq-x-lo q) v) (ash (aref (pq-x-hi q) v) 32)) (aref (pq-x-data q) v)))

(defun m-send (q v)
  "MSI vector V's message: Message Data with its low MME bits V ([QEMU]'s msi_prepare_message)"
  (declare (type pci-irq q) (type u32 v))
  (let ((n (msi-count q)))
    (declare (type u32 n))
    (send q (logior (pq-m-lo q) (ash (pq-m-hi q) 32)) (logior (logand (pq-m-data q) (wrap 32 (lognot (- n 1)))) v))))

(defun retry (q)
  "the pending messages no longer masked or held sent ([NVME14] 7.5.2)"
  (declare (type pci-irq q))
  (unless (held-p q)
    (cond ((msi-on-p q)
           (dotimes (v (msi-count q))
             (when (and (logbitp v (pq-m-pend q)) (not (logbitp v (pq-m-mask q))))
               (setf (pq-m-pend q) (logand (pq-m-pend q) (wrap 32 (lognot (ash 1 v)))))
               (m-send q v))))
          ((msix-on-p q)
           (dotimes (v (pq-x-size q))
             (when (and (logbitp v (pq-x-pend q)) (not (x-masked-p q v)))
               (setf (pq-x-pend q) (logand (pq-x-pend q) (wrap 32 (lognot (ash 1 v)))))
               (x-send q v))))))
  nil)

(defun pci-irq-command (q cmd)
  "the function's CMD register written (its low 16 bits): BME set sends what waited"
  (declare (type pci-irq q) (type u32 cmd))
  (setf (pq-cmd q) (logand cmd #xFFFF))
  (retry q)
  nil)

(defun pci-irq-power (q ps)
  "the function's power state (PMCS.PS: 0 D0, 3 D3hot): back in D0 it sends what waited"
  (declare (type pci-irq q) (type u32 ps))
  (setf (pq-d0 q) (if (= ps 0) 1 0))
  (retry q)
  nil)

;;; ---- signalling ------------------------------------------------------------------------------------

(defun pci-irq-pulse (q v)
  "an event of vector V: its message with MSI or MSI-X on, held as a pending bit while masked or held; nothing with
   both off"
  (declare (type pci-irq q) (type u32 v))
  (cond ((msi-on-p q)
         (let ((u (logand v (- (msi-count q) 1))))
           (declare (type u32 u))
           (if (or (logbitp u (pq-m-mask q)) (held-p q))
               (setf (pq-m-pend q) (logior (pq-m-pend q) (ash 1 u)))
               (m-send q u))))
        ((msix-on-p q)
         (if (>= v (pq-x-size q))
             (refuse q +rf-vector+ "pci: requester " (hex (pq-source q) 4) " signalled MSI-X vector " (udec v)
                     " past its table of " (udec (pq-x-size q)) " entries: no message")
             (if (or (x-masked-p q v) (held-p q))
                 (setf (pq-x-pend q) (logior (pq-x-pend q) (ash 1 v)))
                 (x-send q v))))
        (t nil))
  nil)

(defun pci-irq-levels (q bits)
  "the device's interrupt status, a bit a vector: INTA# from bit 0 with MSI and MSI-X off; with either on, each bit
   that rises is its vector's event ([NVME14] 7.5.1)"
  (declare (type pci-irq q) (type u32 bits))
  (let ((up (logand bits (wrap 32 (lognot (pq-levels q))))))
    (declare (type u32 up))
    (setf (pq-levels q) bits)
    (when (or (msi-on-p q) (msix-on-p q))
      (dotimes (v +pci-vectors+) (when (logbitp v up) (pci-irq-pulse q v)))))
  nil)

(defun pci-irq-status (q)
  "STS.IS: the INTx interrupt status (bit 0 of the levels with MSI and MSI-X off), whatever CMD.ID says"
  (declare (type pci-irq q))
  (if (or (msi-on-p q) (msix-on-p q)) 0 (logand (pq-levels q) 1)))

(defun pci-irq-line (q)
  "INTA#: 1 while asserted"
  (declare (type pci-irq q))
  (if (and (= (pci-irq-status q) 1) (not (logbitp 10 (pq-cmd q))) (= (pq-d0 q) 1)) 1 0))

;;; ---- the capabilities' accesses ----------------------------------------------------------------

(define-device-access msi-cap)
(define-device-access msix-cap)

(defun pci-irq-msi-read (q rel next)
  "the MSI capability's word at byte REL of it (its next pointer NEXT): MC with MID, MA, MUA, MD, MMASK, MPEND"
  (declare (type pci-irq q) (type u32 rel next))
  (if (= (logand rel 3) 0)
      (logior (msi-cap-read q rel) (if (= rel 0) (ash (logand next #xFF) 8) 0))
      0))

(defun pci-irq-msi-write (q rel v mask)
  "the MSI capability's word at byte REL written V in the byte lanes MASK; whatever it wrote, what waited may go"
  (declare (type pci-irq q) (type u32 rel v mask))
  (when (= (logand rel 3) 0) (msi-cap-write q rel v mask))
  (retry q)
  nil)

(defun pci-irq-msix-read (q rel next)
  "the MSI-X capability's word at byte REL of it (its next pointer NEXT): MXC with MXID, MTAB, MPBA"
  (declare (type pci-irq q) (type u32 rel next))
  (if (= (logand rel 3) 0)
      (logior (msix-cap-read q rel) (if (= rel 0) (ash (logand next #xFF) 8) 0))
      0))

(defun pci-irq-msix-write (q rel v mask)
  "the MSI-X capability's word at byte REL written V in the byte lanes MASK: MXC's MXE and FM"
  (declare (type pci-irq q) (type u32 rel v mask))
  (when (= (logand rel 3) 0) (msix-cap-write q rel v mask))
  nil)

;;; The MSI-X table, an entry of four words at each 16 bytes: (PCI-IRQ-TABLE-READ q off), (PCI-IRQ-TABLE-WRITE q off v
;;; mask). An entry past the table's size reads 0 and takes nothing; the window is all of an offset, so none wraps.
(defdevice msix-table :size #x100000000 :order :le :lanes t :state (pci-irq q :declared t))
(defdevreg msix-table addr-low  (#x0 :count 32 :stride 16) :place (aref (pq-x-lo q) i) :when (< i (pq-x-size q))
  :keep #xFFFFFFFC)
(defdevreg msix-table addr-high (#x4 :count 32 :stride 16) :place (aref (pq-x-hi q) i) :when (< i (pq-x-size q)))
(defdevreg msix-table data      (#x8 :count 32 :stride 16) :place (aref (pq-x-data q) i) :when (< i (pq-x-size q)))
(defdevreg msix-table control   (#xC :count 32 :stride 16) :place (aref (pq-x-ctl q) i) :when (< i (pq-x-size q))
  :keep 1 :write ((retry q)))                                   ; the Mask bit: an entry unmasked sends what waited
(define-device-access msix-table :read pci-irq-table-read :write pci-irq-table-write)

(defun pci-irq-pba-read (q off)
  "the PBA's word at byte OFF from its start: the pending bits of vectors 0 to 31 in its first word"
  (declare (type pci-irq q) (type u32 off))
  (if (= (logand off #xFFFFFFFC) 0) (pq-x-pend q) 0))
