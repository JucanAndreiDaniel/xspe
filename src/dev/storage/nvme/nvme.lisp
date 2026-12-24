;;;; nvme.lisp - an NVM Express controller: its registers, admin and I/O queues, PRP lists, resets and shutdown.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NVME14] (NVM Express Base Specification, revision 1.4), the sections
;;;; named below; the registers', queue entries' and data structures' bits
;;;; checked against [FBSDNVME] (FreeBSD's dev/storage/nvme/nvme.h). [QEMU]
;;;; (hw/nvme/ctrl.c, read for facts) where the specification leaves a value
;;;; or a behaviour to the implementation, named where used.
;;;;
;;;; The controller is a PCI Express function (pci.lisp: its configuration
;;;; space, MSI-X table and interrupts) deriving from the baseline device
;;;; (src/dev/dev): BAR0's 16 KiB are the register file, at [NVME14]
;;;; 3.1's offsets, and its interrupts src/dev/bus/pci's (pci.lisp).
;;;; A machine maps BAR0 (NVME-READ, NVME-WRITE: a word's byte offset and
;;;; the byte lanes a write touches) and the configuration space
;;;; (NVME-CFG-READ, NVME-CFG-WRITE). BAR0 holds:
;;;;
;;;;   0000h  CAP, VS, INTMS, INTMC, CC, CSTS, NSSR, AQA, ASQ, ACQ (3.1)
;;;;   1000h  the doorbells: SQyTDBL at 1000h + 8y, CQyHDBL at 1004h + 8y,
;;;;          y from 0 (the admin queues) to 16 (CAP.DSTRD 0)
;;;;   2000h  the MSI-X table, 17 entries of 16 bytes (src/dev/bus/pci)
;;;;   3000h  the MSI-X pending bit array (src/dev/bus/pci)
;;;;
;;;; - CAP (3.1.1): MQES 7FFh (2048 entries), CQR 1 (queues contiguous),
;;;;   AMS 0 (round robin only), TO 15 (7.5 s), DSTRD 0, NSSRS 0, CSS the
;;;;   NVM command set, BPS 0, MPSMIN 0 and MPSMAX 4 (4 KiB to 64 KiB
;;;;   pages), PMRS 0, CMBS 0 ([QEMU]'s values). VS 1.4.0 (3.1.2).
;;;; - INTMS and INTMC (3.1.3, 3.1.4) read the interrupt mask; a 1 written
;;;;   sets (INTMS) or clears (INTMC) a vector's bit. With MSI-X enabled
;;;;   their access is undefined: a write is refused, said once.
;;;; - CC (3.1.5): EN written 1 from 0 starts the controller (7.6.1): with
;;;;   MPS from MPSMIN to MPSMAX, CSS the NVM command set, AMS round robin,
;;;;   AQA's sizes above one entry and ASQ and ACQ page aligned, CSTS.RDY
;;;;   is set at once; else CSTS.CFS is set, the values named, said once
;;;;   ([QEMU]'s reading: its start fails the same way). EN written 0 from
;;;;   1 is a Controller Reset (7.3.2): the I/O queues deleted, every
;;;;   register but AQA, ASQ and ACQ at its reset value (CC 0, [QEMU]'s),
;;;;   outstanding Asynchronous Event Requests dropped with no completion
;;;;   (5.2), the features at their defaults, the error log emptied.
;;;;   While EN is 1 only SHN takes a write: a change of MPS, AMS, CSS,
;;;;   IOSQES or IOCQES is refused, its value and the one kept named, as is
;;;;   a write of AQA, ASQ or ACQ (3.1.5: "shall only be modified when EN is
;;;;   cleared"). SHN written 01b or 10b completes the shutdown at once
;;;;   (CSTS.SHST 10b: nothing is cached); written 00b again, SHST returns
;;;;   to 00b ([QEMU]'s). After a shutdown the controller processes no
;;;;   command until a Controller Reset (CSTS.SHST: "the behavior is
;;;;   undefined"), said once.
;;;; - NSSR is not supported (CAP.NSSRS 0): it reads 0 and takes no write.
;;;; - The registers take aligned 32-bit accesses (3: "native width or
;;;;   aligned 32-bit"; a 64-bit register is two); a narrower write is
;;;;   refused, said once, with its offset and lanes. Reserved registers,
;;;;   and the optional ones (CMB, boot partitions, PMR), read 0. While the
;;;;   function's memory space is disabled (CMD.MSE) or it is in D3hot,
;;;;   BAR0 reads FFFFFFFFh and takes no write, said once (pci.lisp).
;;;; - The queues (4.1, 7.4). A queue is contiguous memory at a page-aligned
;;;;   base; an SQ entry is 64 bytes, a CQ entry 16 (CC.IOSQES 6 and
;;;;   IOCQES 4 for the I/O queues). A tail doorbell write runs the SQ: its
;;;;   commands, from its head, are fetched, done and completed in that
;;;;   write (the controller's time is not described), as long as its CQ has
;;;;   a free slot (4.1: a full CQ stops its SQs until a head doorbell
;;;;   frees one). A completion goes to the CQ's tail with the phase tag
;;;;   (4.6: 1 on the first pass after the queue's creation, inverted on
;;;;   each pass), Dword 3 written last, then its interrupt (pci.lisp).
;;;; - Doorbells. A write to the doorbell of a queue that does not exist,
;;;;   a value at or past the queue's size, or a CQ head moved past the
;;;;   controller's tail (an entry taken from an empty queue) is dropped,
;;;;   said once; with an Asynchronous Event Request outstanding it posts
;;;;   an Error event, Write to Invalid Doorbell Register or Invalid
;;;;   Doorbell Write Value (4.1, 5.2, figure 145; [QEMU]'s: no event
;;;;   when none is outstanding). Reads give 0 ("vendor specific").
;;;; - PRP lists (4.3) give every command's data; SGLs (CDW0.PSDT not 00b)
;;;;   are refused: Invalid Field in Command, said once. PRP1's offset is
;;;;   dword aligned, PRP2 and every list entry page aligned, a list
;;;;   pointer qword aligned, the last entry of a list page pointing to the
;;;;   next page when more pages remain; else PRP Offset Invalid. The data
;;;;   is mapped before any byte moves; a transfer longer than MDTS (128
;;;;   KiB) is Invalid Field in Command.
;;;; - Memory. The machine gives the controller the memory it masters
;;;;   (NVME-SET-MEMORY, as src/dev/usb/xhci's). Data or a PRP list outside it
;;;;   ends the command with Data Transfer Error, nothing moved; a queue
;;;;   entry fetched or posted outside it is a fatal controller error
;;;;   (CSTS.CFS, 3.1.6: one "that could not be communicated in the
;;;;   appropriate Completion Queue"): the controller processes nothing
;;;;   more until a reset. Both set the configuration space's Received
;;;;   Master-Abort (2.1.3), said once. With CMD.BME clear the controller
;;;;   issues no request (2.1.2): doorbells are kept and run when BME is set.
;;;; - Errors. Every command that completes with an error makes an entry
;;;;   in the Error Information log (5.14.1.1, the last four kept) and sets
;;;;   the More bit of its completion (4.6.1). Do Not Retry is set on all
;;;;   but Data Transfer Error and Command Abort Requested.
;;;; Not described: the Controller Memory Buffer, the Persistent Memory
;;;; Region, boot partitions, the NVM Subsystem Reset, SGLs, metadata,
;;;; end-to-end protection, fused operations, more than one namespace,
;;;; weighted round robin, the controller's time (interrupt coalescing's
;;;; Aggregation Time, the Keep Alive timer).

(in-package :dev.storage.nvme)

(defconstant +nvme-queues+ 17)           ; the admin queue pair and 16 I/O queue pairs
(defconstant +nvme-vectors+ 17)          ; MSI-X vectors: one for each completion queue
(defconstant +nvme-io-max+ 16)
(defconstant +nvme-mqes+ #x7FF)          ; CAP.MQES, 0's based
(defconstant +nvme-xfer-max+ #x20000)    ; MDTS 5: 2^5 pages of CAP.MPSMIN's 4 KiB
(defconstant +nvme-buf+ 4096)
(defconstant +nvme-aerl+ 3)              ; Identify's AERL, 0's based ([QEMU]'s)
(defconstant +nvme-events+ 64)           ; the events kept for Asynchronous Event Requests ([QEMU]'s aer_max_queued)
(defconstant +nvme-elpe+ 3)              ; Identify's ELPE, 0's based: the error log keeps 4 entries
(defconstant +nvme-held+ #xFFFF)         ; a command's status when it completes later (an Asynchronous Event Request)
(defconstant +nvme-temp+ #x143)          ; the composite temperature, 323 K ([QEMU]'s)
(defconstant +nvme-wctemp+ #x157)        ; Identify's WCTEMP, the over temperature threshold's default
(defconstant +nvme-cctemp+ #x175)

;; BAR0's registers ([NVME14] 3.1, figure 68)
(defconstant +r-cap+ #x00)
(defconstant +r-cap-hi+ #x04)
(defconstant +r-vs+ #x08)
(defconstant +r-intms+ #x0C)
(defconstant +r-intmc+ #x10)
(defconstant +r-cc+ #x14)
(defconstant +r-csts+ #x1C)
(defconstant +r-aqa+ #x24)
(defconstant +r-asq+ #x28)
(defconstant +r-asq-hi+ #x2C)
(defconstant +r-acq+ #x30)
(defconstant +r-acq-hi+ #x34)
(defconstant +r-db+ #x1000)
(defconstant +r-db-end+ #x1088)          ; past the last doorbell (queue 16's CQ head)
(defconstant +r-msix+ #x2000)
(defconstant +r-msix-end+ #x2110)
(defconstant +r-pba+ #x3000)
(defconstant +cap-lo+ #x0F0107FF)        ; MQES 7FFh, CQR, TO 15
(defconstant +cap-hi+ #x00400020)        ; CSS bit 37 (NVM), MPSMAX 4
(defconstant +vs+ #x00010400)
;; CC (3.1.5)
(defconstant +cc-en+ #x1)
(defconstant +cc-fixed+ #xFF3FF0)        ; IOCQES, IOSQES, AMS, MPS, CSS: changed only while EN is 0
(defconstant +cc-writable+ #xFFFFF1)
;; CSTS (3.1.6)
(defconstant +csts-rdy+ #x1)
(defconstant +csts-cfs+ #x2)
(defconstant +csts-shst-done+ #x8)

;; a completion's status field, bits 31:17 of Dword 3 (4.6.1): SC, SCT << 8, M (13), DNR (14)
(defconstant +sf-m+ #x2000)
(defconstant +sf-dnr+ #x4000)
(defconstant +sc-ok+ #x000)
(defconstant +sc-opcode+ #x001)
(defconstant +sc-field+ #x002)
(defconstant +sc-transfer+ #x004)
(defconstant +sc-abort-requested+ #x007)
(defconstant +sc-namespace+ #x00B)
(defconstant +sc-sequence+ #x00C)
(defconstant +sc-prp-offset+ #x013)
(defconstant +sc-lba-range+ #x080)
(defconstant +sc-cq-invalid+ #x100)      ; command specific (SCT 1)
(defconstant +sc-qid+ #x101)
(defconstant +sc-qsize+ #x102)
(defconstant +sc-aer-limit+ #x105)
(defconstant +sc-vector+ #x108)
(defconstant +sc-qdelete+ #x10C)
(defconstant +sc-not-saveable+ #x10D)
(defconstant +sc-read-only+ #x182)

;; the reasons refused, a bit each of DEV-REFUSED
(defconstant +rf-admin-op+ 0)
(defconstant +rf-io-op+ 1)
(defconstant +rf-sgl+ 2)
(defconstant +rf-feature+ 3)
(defconstant +rf-log+ 4)
(defconstant +rf-cns+ 5)
(defconstant +rf-no-overlay+ 6)
(defconstant +rf-narrow+ 7)
(defconstant +rf-cc-fixed+ 8)
(defconstant +rf-aq-enabled+ 9)
(defconstant +rf-start+ 10)
(defconstant +rf-db-queue+ 11)
(defconstant +rf-db-value+ 12)
(defconstant +rf-db-stopped+ 13)
(defconstant +rf-intm-msix+ 14)
(defconstant +rf-power-state+ 15)
(defconstant +rf-memory+ 16)
(defconstant +rf-fused+ 17)
(defconstant +rf-no-id+ 18)
(defconstant +rf-big-overlay+ 19)
(defconstant +rf-bar-off+ 20)
(defconstant +rf-events+ 21)
(defconstant +rf-select+ 22)

(defstruct (nvme (:include dev) (:conc-name nvme-))
  (cfg (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)   ; the configuration space's words
   :type (simple-array (unsigned-byte 32) (64)))
  (vid 0 :type u32) (did 0 :type u32) (ssvid 0 :type u32) (ssid 0 :type u32)  ; the machine's identifiers
  ;; the queues: 0 the admin pair, 1 to 16 the I/O ones
  (sq-base (make-array 17 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (17)))
  (sq-size (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (sq-head (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (sq-tail (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (sq-cq (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (cq-base (make-array 17 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (17)))
  (cq-size (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (cq-head (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (cq-tail (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (cq-phase (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (cq-iv (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (cq-ien (make-array 17 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (17)))
  (sqs 0 :type u32)                       ; the submission queues that exist, a bit each
  (cqs 0 :type u32)                       ; the completion queues that exist, a bit each
  (created 0 :type u32)                   ; 1: an I/O queue was created since the last reset (Number of Queues)
  ;; interrupts (pci.lisp)
  (intm 0 :type u32)                      ; INTMS/INTMC's mask, a bit a vector
  (irq (make-pci-irq) :type pci-irq)      ; MSI-X, its table and PBA, INTA# (src/dev/bus/pci)
  ;; the command under way: its 16 dwords, its result
  (cdw (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (dw0 0 :type u32)                       ; the completion's Dword 0
  (sqid 0 :type u32)                      ; its submission queue
  (err-lba 0 :type u64)                   ; the LBA of its error, for the error log
  ;; its data's pages (PRP-MAP): MDTS's 32 pages and a partial first one, at most
  (seg-addr (make-array 34 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (34)))
  (seg-len (make-array 34 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (34)))
  (seg-n 0 :type u32)
  (seg-i 0 :type u32)                     ; the copy's place: the page, the bytes of it done
  (seg-off 0 :type u32)
  (buf 0 :type u32)                       ; 4096 bytes in the flat space: an Identify page, a log, a block
  ;; the features (5.21.1), their current values
  (f-arb 0 :type u32) (f-pm 0 :type u32) (f-tover 0 :type u32) (f-tunder 0 :type u32) (f-errrec 0 :type u32)
  (f-coal 0 :type u32) (f-ivcd 0 :type u32) (f-wan 0 :type u32) (f-aec 0 :type u32)
  ;; Asynchronous Event Requests (5.2): the commands outstanding, the events waiting
  (aer-cid (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (aer-n 0 :type u32)
  (ev (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (ev-n 0 :type u32)                      ; events waiting, each type | info << 8 | log page << 16
  (ev-mask 0 :type u32)                   ; the event types reported and not yet cleared, a bit a type
  (warn 0 :type u32)                      ; the SMART critical warnings in effect
  ;; the error log (5.14.1.1), the newest entry first
  (err-count 0 :type u64)
  (err-n 0 :type u32)
  (e-count (make-array 4 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (4)))
  (e-lba (make-array 4 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (4)))
  (e-id (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (e-sf (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (e-nsid (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  ;; the SMART / Health counters (5.14.1.2)
  (units-read 0 :type u64) (units-written 0 :type u64) (reads 0 :type u64) (writes 0 :type u64)
  ;; the namespace (nvm.lisp)
  (med (make-blk) :type blk)
  (blocks 0 :type u64)                    ; its size in logical blocks of 512 bytes, 0 when none is attached
  (eui64 0 :type u64)
  (uuid (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (16)))
  (unknown 0 :type u32)                   ; commands refused as not described, all reasons
  ;; the memory it masters
  (mem 0 :type u32)                       ; the flat address of bus address 0
  (mask 0 :type u32)                      ; a bus address's bits that select a byte of it
  (limit 0 :type u64))                    ; the bus addresses below this are memory

(defmacro breg (o off) "BAR0's register word at byte offset OFF (a place)" `(dev-reg ,o ,off))

(defun page-size (o)
  "CC.MPS's page: 2^(12 + MPS) bytes"
  (declare (type nvme o))
  (ash 1 (+ 12 (ldb (byte 4 7) (breg o +r-cc+)))))

(defun nvme-set-memory (o flat mask limit)
  "the controller's memory: bus address A below LIMIT is the flat address FLAT + (A AND MASK)"
  (declare (type nvme o) (type u32 flat mask) (type u64 limit))
  (setf (nvme-mem o) flat (nvme-mask o) mask (nvme-limit o) limit)
  nil)

(defun nvme-set-ids (o vid did ssvid ssid)
  "the PCI Vendor and Device IDs and the Subsystem's ([NVME14] 2.1.1, 2.1.17): the machine's, as the part it models"
  (declare (type nvme o) (type u32 vid did ssvid ssid))
  (setf (nvme-vid o) (logand vid #xFFFF) (nvme-did o) (logand did #xFFFF)
        (nvme-ssvid o) (logand ssvid #xFFFF) (nvme-ssid o) (logand ssid #xFFFF))
  (setf (aref (nvme-cfg o) 0) (logior (nvme-vid o) (ash (nvme-did o) 16))
        (aref (nvme-cfg o) 11) (logior (nvme-ssvid o) (ash (nvme-ssid o) 16)))
  nil)

;;; ---- memory -------------------------------------------------------------------------------------

(defun in-mem-p (o a n)
  "N bytes at bus address A are memory"
  (declare (type nvme o) (type u64 a) (type u32 n))
  (and (< a (nvme-limit o)) (<= n (- (nvme-limit o) a))))

(defun flat (o a)
  (declare (type nvme o) (type u64 a))
  (wrap 32 (+ (nvme-mem o) (logand (wrap 32 a) (nvme-mask o)))))

(defun rd32 (o a) (declare (type nvme o) (type u64 a)) (mem-read 32 (flat o a) :le))
(defun wr32 (o a v) (declare (type nvme o) (type u64 a) (type u32 v)) (mem-write 32 (flat o a) v :le) nil)
(defun rd64 (o a) (declare (type nvme o) (type u64 a)) (logior (rd32 o a) (ash (rd32 o (+ a 4)) 32)))

(defun master-abort (o a)
  "an access at bus address A that no memory answers: Received Master-Abort ([NVME14] 2.1.3), said once"
  (declare (type nvme o) (type u64 a))
  (setf (aref (nvme-cfg o) 1) (logior (aref (nvme-cfg o) 1) #x20000000))
  (dev-refuse o +rf-memory+ "nvme: bus address " (hex a 16) " is outside the memory (bus addresses below "
              (hex (nvme-limit o) 16) "): a master abort")
  nil)

(defun fatal (o a)
  "a queue entry fetched or posted outside memory: a fatal controller error ([NVME14] 3.1.6 CFS)"
  (declare (type nvme o) (type u64 a))
  (master-abort o a)
  (setf (breg o +r-csts+) (logior (breg o +r-csts+) +csts-cfs+))
  nil)

;;; ---- PRP lists ([NVME14] 4.3) -------------------------------------------------------------------

(defun seg-add (o a n)
  "the next N bytes of the data at bus address A -> 0, or Data Transfer Error when they are no memory"
  (declare (type nvme o) (type u64 a) (type u32 n))
  (if (in-mem-p o a n)
      (let ((k (nvme-seg-n o)))
        (setf (aref (nvme-seg-addr o) k) a (aref (nvme-seg-len o) k) n (nvme-seg-n o) (+ k 1))
        +sc-ok+)
      (progn (master-abort o a) +sc-transfer+)))

(defun prp-map (o len)
  "the LEN bytes of the command's data, by its PRP1 and PRP2, as pages (SEG-ADDR, SEG-LEN) -> its status: 0, PRP
   Offset Invalid, Data Transfer Error (a list or a page outside memory), Invalid Field in Command (past MDTS)"
  (declare (type nvme o) (type u32 len))
  (setf (nvme-seg-n o) 0 (nvme-seg-i o) 0 (nvme-seg-off o) 0)
  (block map
    (let* ((ps (page-size o)) (c (nvme-cdw o))
           (prp1 (logior (aref c 6) (ash (aref c 7) 32))) (prp2 (logior (aref c 8) (ash (aref c 9) 32)))
           (n1 (min len (- ps (logand prp1 (- ps 1))))) (left (- len n1)) (st 0))
      (declare (type u64 prp1 prp2) (type u32 ps n1 left st))
      (when (> len +nvme-xfer-max+) (return-from map +sc-field+))
      (when (= len 0) (return-from map +sc-ok+))
      (when (/= (logand prp1 3) 0) (return-from map +sc-prp-offset+))
      (setq st (seg-add o prp1 n1))
      (when (/= st 0) (return-from map st))
      (cond ((= left 0) +sc-ok+)
            ((<= left ps)
             (if (/= (logand prp2 (- ps 1)) 0) +sc-prp-offset+ (seg-add o prp2 left)))
            ((/= (logand prp2 7) 0) +sc-prp-offset+)
            (t
             (let ((lp prp2))
               (declare (type u64 lp))
               (loop while (> left 0) do
                 (unless (in-mem-p o lp 8)
                   (master-abort o lp)
                   (return-from map +sc-transfer+))
                 (let ((e (rd64 o lp)))
                   (declare (type u64 e))
                   (if (/= (logand e (- ps 1)) 0)
                       (return-from map +sc-prp-offset+)
                       (if (and (= (logand lp (- ps 1)) (- ps 8)) (> left ps))
                           (setq lp e)            ; the last entry of a list page: the next page of the list
                           (let ((n (min left ps)))
                             (declare (type u32 n))
                             (setq st (seg-add o e n))
                             (when (/= st 0) (return-from map st))
                             (setq left (- left n) lp (+ lp 8)))))))
               +sc-ok+))))))

(defun to-host (o ea n)
  "N bytes (a multiple of 4) of the flat space at EA to the data's next bytes"
  (declare (type nvme o) (type u32 ea n))
  (let ((k 0))
    (declare (type u32 k))
    (loop while (and (< k n) (< (nvme-seg-i o) (nvme-seg-n o))) do
      (let* ((i (nvme-seg-i o)) (m (min (- n k) (- (aref (nvme-seg-len o) i) (nvme-seg-off o))))
             (a (+ (aref (nvme-seg-addr o) i) (nvme-seg-off o))))
        (declare (type u32 i m) (type u64 a))
        (dotimes (j (floor m 4)) (wr32 o (+ a (* 4 j)) (mem-read 32 (+ ea k (* 4 j)) :le)))
        (setq k (+ k m))
        (setf (nvme-seg-off o) (+ (nvme-seg-off o) m))
        (when (= (nvme-seg-off o) (aref (nvme-seg-len o) i))
          (setf (nvme-seg-i o) (+ i 1) (nvme-seg-off o) 0)))))
  nil)

(defun from-host (o ea n)
  "the data's next N bytes (a multiple of 4) to the flat space at EA"
  (declare (type nvme o) (type u32 ea n))
  (let ((k 0))
    (declare (type u32 k))
    (loop while (and (< k n) (< (nvme-seg-i o) (nvme-seg-n o))) do
      (let* ((i (nvme-seg-i o)) (m (min (- n k) (- (aref (nvme-seg-len o) i) (nvme-seg-off o))))
             (a (+ (aref (nvme-seg-addr o) i) (nvme-seg-off o))))
        (declare (type u32 i m) (type u64 a))
        (dotimes (j (floor m 4)) (mem-write 32 (+ ea k (* 4 j)) (rd32 o (+ a (* 4 j))) :le))
        (setq k (+ k m))
        (setf (nvme-seg-off o) (+ (nvme-seg-off o) m))
        (when (= (nvme-seg-off o) (aref (nvme-seg-len o) i))
          (setf (nvme-seg-i o) (+ i 1) (nvme-seg-off o) 0)))))
  nil)

;;; ---- the buffer -----------------------------------------------------------------------------------

(defun buf-zero (o n)
  (declare (type nvme o) (type u32 n))
  (dotimes (k (floor n 4)) (mem-write 32 (+ (nvme-buf o) (* 4 k)) 0 :le))
  nil)

(defun put8 (o off v) (declare (type nvme o) (type u32 off v)) (mem-write 8 (+ (nvme-buf o) off) (logand v #xFF)) nil)
(defun put16 (o off v)
  (declare (type nvme o) (type u32 off v))
  (mem-write 16 (+ (nvme-buf o) off) (logand v #xFFFF) :le)
  nil)
(defun put32 (o off v) (declare (type nvme o) (type u32 off v)) (mem-write 32 (+ (nvme-buf o) off) v :le) nil)
(defun put64 (o off v)
  (declare (type nvme o) (type u32 off) (type u64 v))
  (mem-write 32 (+ (nvme-buf o) off) (ldb (byte 32 0) v) :le)
  (mem-write 32 (+ (nvme-buf o) off 4) (ldb (byte 32 32) v) :le)
  nil)

(defmacro put-ascii (o off s n)
  "the string literal S at byte OFF of the buffer, padded with spaces to N bytes ([NVME14] 1.5)"
  (let ((forms '()))
    (dotimes (k n)
      (push `(put8 ,o ,(+ off k) ,(if (< k (length s)) (char-code (char s k)) 32)) forms))
    `(progn ,@(nreverse forms) nil)))

(defun reply (o n)
  "the buffer's first N bytes (a multiple of 4) to the command's data, which PRP-MAP mapped"
  (declare (type nvme o) (type u32 n))
  (to-host o (nvme-buf o) n))

;;; ---- the error log, events --------------------------------------------------------------------------

(defun log-error (o cid sf)
  "a command that completed with status field SF: the newest entry of the error log ([NVME14] 5.14.1.1)"
  (declare (type nvme o) (type u32 cid sf))
  (setf (nvme-err-count o) (wrap 64 (+ (nvme-err-count o) 1)))
  (loop for k from 3 downto 1 do
    (setf (aref (nvme-e-count o) k) (aref (nvme-e-count o) (- k 1))
          (aref (nvme-e-lba o) k) (aref (nvme-e-lba o) (- k 1))
          (aref (nvme-e-id o) k) (aref (nvme-e-id o) (- k 1)) (aref (nvme-e-sf o) k) (aref (nvme-e-sf o) (- k 1))
          (aref (nvme-e-nsid o) k) (aref (nvme-e-nsid o) (- k 1))))
  (setf (aref (nvme-e-count o) 0) (nvme-err-count o) (aref (nvme-e-lba o) 0) (nvme-err-lba o)
        (aref (nvme-e-id o) 0) (logior (nvme-sqid o) (ash cid 16)) (aref (nvme-e-sf o) 0) sf
        (aref (nvme-e-nsid o) 0) (aref (nvme-cdw o) 1)
        (nvme-err-n o) (min 4 (+ (nvme-err-n o) 1)))
  nil)

(defun event (o kind info lid)
  "an asynchronous event of type KIND ([NVME14] 5.2, figure 144) kept for an Asynchronous Event Request"
  (declare (type nvme o) (type u32 kind info lid))
  (if (>= (nvme-ev-n o) +nvme-events+)
      (dev-refuse o +rf-events+ "nvme: " (udec +nvme-events+) " asynchronous events wait already: an event of type "
                  (udec kind) ", information " (hex info 2) " is dropped")
      (setf (aref (nvme-ev o) (nvme-ev-n o)) (logior kind (ash info 8) (ash lid 16))
            (nvme-ev-n o) (+ (nvme-ev-n o) 1)))
  nil)

(defun deliver-events (o)
  "complete outstanding Asynchronous Event Requests with the events whose type is not masked, oldest first"
  (declare (type nvme o))
  (let ((k 0))
    (declare (type u32 k))
    (loop while (and (< k (nvme-ev-n o)) (> (nvme-aer-n o) 0) (running-p o) (cq-room-p o 0)) do
      (let* ((e (aref (nvme-ev o) k)) (kind (logand e 7)))
        (declare (type u32 e kind))
        (if (logbitp kind (nvme-ev-mask o))
            (setq k (+ k 1))
            (let ((cid (aref (nvme-aer-cid o) 0)))
              (declare (type u32 cid))
              (dotimes (j (- (nvme-aer-n o) 1)) (setf (aref (nvme-aer-cid o) j) (aref (nvme-aer-cid o) (+ j 1))))
              (setf (nvme-aer-n o) (- (nvme-aer-n o) 1))
              (dotimes (j (- (nvme-ev-n o) k 1)) (setf (aref (nvme-ev o) (+ k j)) (aref (nvme-ev o) (+ k j 1))))
              (setf (nvme-ev-n o) (- (nvme-ev-n o) 1)
                    (nvme-ev-mask o) (logior (nvme-ev-mask o) (ash 1 kind)))
              (setf (nvme-sqid o) 0)
              (post o 0 cid +sc-ok+ e))))))
  nil)

(defun clear-event (o kind)
  "the host read the log page of event type KIND with RAE clear: the type unmasked ([NVME14] 5.2)"
  (declare (type nvme o) (type u32 kind))
  (setf (nvme-ev-mask o) (logand (nvme-ev-mask o) (wrap 32 (lognot (ash 1 kind)))))
  nil)

;;; ---- the queues ([NVME14] 4.1, 4.6) -----------------------------------------------------------------

(defun running-p (o)
  "ready to fetch and post: enabled, ready, no fatal error, not shut down, bus mastering ([NVME14] 2.1.2)"
  (declare (type nvme o))
  (let ((csts (breg o +r-csts+)))
    (declare (type u32 csts))
    (and (= (logand csts (logior +csts-rdy+ +csts-cfs+ #xC)) +csts-rdy+) (logbitp 2 (aref (nvme-cfg o) 1)))))

(defun cq-room-p (o q)
  "completion queue Q has a free slot: its tail one short of its head is full (4.1.2)"
  (declare (type nvme o) (type u32 q))
  (/= (mod (+ (aref (nvme-cq-tail o) q) 1) (aref (nvme-cq-size o) q)) (aref (nvme-cq-head o) q)))

(defun post (o q cid sf dw0)
  "a completion to queue Q for command CID of submission queue SQID, with status field SF ([NVME14] 4.6): Dword 3
   (the phase tag) written last, then the queue's interrupt"
  (declare (type nvme o) (type u32 q cid sf dw0))
  (let* ((tail (aref (nvme-cq-tail o) q)) (a (+ (aref (nvme-cq-base o) q) (* 16 tail))) (sq (nvme-sqid o)))
    (declare (type u32 tail sq) (type u64 a))
    (if (not (in-mem-p o a 16))
        (fatal o a)
        (progn
          (wr32 o a dw0)
          (wr32 o (+ a 4) 0)
          (wr32 o (+ a 8) (logior (aref (nvme-sq-head o) sq) (ash sq 16)))
          (wr32 o (+ a 12) (logior cid (ash (aref (nvme-cq-phase o) q) 16) (ash sf 17)))
          (if (= (+ tail 1) (aref (nvme-cq-size o) q))
              (setf (aref (nvme-cq-tail o) q) 0 (aref (nvme-cq-phase o) q) (logxor (aref (nvme-cq-phase o) q) 1))
              (setf (aref (nvme-cq-tail o) q) (+ tail 1)))
          (when (= (aref (nvme-cq-ien o) q) 1) (signal-vector o (aref (nvme-cq-iv o) q))))))
  nil)

(defun complete (o q cid st)
  "command CID's end with status ST (SC | SCT << 8, or +nvme-held+): its completion to queue Q, an error logged"
  (declare (type nvme o) (type u32 q cid st))
  (unless (= st +nvme-held+)
    (let ((sf st))
      (declare (type u32 sf))
      (unless (= st +sc-ok+)
        (unless (or (= st +sc-transfer+) (= st +sc-abort-requested+)) (setq sf (logior sf +sf-dnr+)))
        (setq sf (logior sf +sf-m+))
        (log-error o cid (logior (ash sf 1) (aref (nvme-cq-phase o) q))))
      (post o q cid sf (if (= st +sc-ok+) (nvme-dw0 o) 0))))
  nil)

(defun run-sq (o s)
  "submission queue S's commands from its head to its tail, while its completion queue has room"
  (declare (type nvme o) (type u32 s))
  (loop while (and (running-p o) (logbitp s (nvme-sqs o))
                   (/= (aref (nvme-sq-head o) s) (aref (nvme-sq-tail o) s))
                   (cq-room-p o (aref (nvme-sq-cq o) s))) do
    (let ((a (+ (aref (nvme-sq-base o) s) (* 64 (aref (nvme-sq-head o) s)))))
      (declare (type u64 a))
      (if (not (in-mem-p o a 64))
          (fatal o a)
          (progn
            (dotimes (k 16) (setf (aref (nvme-cdw o) k) (rd32 o (+ a (* 4 k)))))
            (setf (aref (nvme-sq-head o) s) (mod (+ (aref (nvme-sq-head o) s) 1) (aref (nvme-sq-size o) s))
                  (nvme-sqid o) s (nvme-dw0 o) 0 (nvme-err-lba o) 0)
            (let ((cid (ldb (byte 16 16) (aref (nvme-cdw o) 0))))
              (declare (type u32 cid))
              (complete o (aref (nvme-sq-cq o) s) cid (execute o s))
              (deliver-events o))))))
  nil)

(defun execute (o s)
  "the command in CDW, from submission queue S -> its status"
  (declare (type nvme o) (type u32 s))
  (let ((c0 (aref (nvme-cdw o) 0)))
    (declare (type u32 c0))
    (cond ((/= (ldb (byte 2 14) c0) 0)
           (dev-refuse o +rf-sgl+ "nvme: SGLs (PSDT " (udec (ldb (byte 2 14) c0)) ") are not described: PRPs only,"
                       " the command ends with Invalid Field in Command")
           +sc-field+)
          ((/= (ldb (byte 2 8) c0) 0)
           (dev-refuse o +rf-fused+ "nvme: fused operations (FUSE " (udec (ldb (byte 2 8) c0)) ") are not supported"
                       " (FUSES 0): Invalid Field in Command")
           +sc-field+)
          ((= s 0) (admin-command o))
          (t (io-command o)))))

(defun run-all (o)
  "every submission queue, then the events waiting"
  (declare (type nvme o))
  (dotimes (s +nvme-queues+) (run-sq o s))
  (deliver-events o))

;;; ---- resets ([NVME14] 7.3) --------------------------------------------------------------------------

(defun features-default (o)
  "the features' default values (5.21.1; 7.8)"
  (declare (type nvme o))
  (setf (nvme-f-arb o) 7 (nvme-f-pm o) 0 (nvme-f-tover o) +nvme-wctemp+ (nvme-f-tunder o) 0 (nvme-f-errrec o) 0
        (nvme-f-coal o) 0 (nvme-f-ivcd o) 0 (nvme-f-wan o) 0 (nvme-f-aec o) 0)
  nil)

(defun controller-reset (o)
  "a Controller Level Reset (7.3.2): the I/O queues deleted, the admin queues reset, every register but AQA, ASQ and ACQ
   at its reset value, outstanding Asynchronous Event Requests dropped (5.2), the features and the error log cleared"
  (declare (type nvme o))
  (let ((aqa (breg o +r-aqa+)) (asq (breg o +r-asq+)) (asqh (breg o +r-asq-hi+)) (acq (breg o +r-acq+))
        (acqh (breg o +r-acq-hi+)))
    (declare (type u32 aqa asq asqh acq acqh))
    (dotimes (k (ash +r-msix+ -2)) (setf (breg o (* 4 k)) 0))
    (setf (breg o +r-cap+) +cap-lo+ (breg o +r-cap-hi+) +cap-hi+ (breg o +r-vs+) +vs+
          (breg o +r-aqa+) aqa (breg o +r-asq+) asq (breg o +r-asq-hi+) asqh (breg o +r-acq+) acq (breg o +r-acq-hi+) acqh))
  (dotimes (q +nvme-queues+)
    (setf (aref (nvme-sq-head o) q) 0 (aref (nvme-sq-tail o) q) 0 (aref (nvme-cq-head o) q) 0
          (aref (nvme-cq-tail o) q) 0 (aref (nvme-cq-ien o) q) 0))
  (setf (nvme-sqs o) 0 (nvme-cqs o) 0 (nvme-created o) 0 (nvme-intm o) 0 (nvme-aer-n o) 0 (nvme-ev-n o) 0
        (nvme-ev-mask o) 0 (nvme-err-n o) 0 (nvme-warn o) 0)
  (features-default o)
  (irq-update o)
  nil)

(defun nvme-reset (o)
  "a conventional reset, as at power-on (7.3.2): the configuration space, the MSI-X table masked, the controller,
   the SMART counters; the staging buffer taken the first time"
  (declare (type nvme o))
  (when (= (nvme-buf o) 0) (setf (nvme-buf o) (stage-alloc +nvme-buf+)))
  (dev-reset o)
  (cfg-reset o)
  (controller-reset o)
  (setf (nvme-units-read o) 0 (nvme-units-written o) 0 (nvme-reads o) 0 (nvme-writes o) 0 (nvme-err-count o) 0)
  nil)

(defun start (o)
  "CC.EN written 1: the admin queues from AQA, ASQ and ACQ (7.6.1), or CSTS.CFS when the settings cannot start"
  (declare (type nvme o))
  (let* ((cc (breg o +r-cc+)) (aqa (breg o +r-aqa+)) (mps (ldb (byte 4 7) cc)) (ps (page-size o))
         (asq (logior (breg o +r-asq+) (ash (breg o +r-asq-hi+) 32)))
         (acq (logior (breg o +r-acq+) (ash (breg o +r-acq-hi+) 32))))
    (declare (type u32 cc aqa mps ps) (type u64 asq acq))
    (if (or (> mps 4) (/= (ldb (byte 3 4) cc) 0) (/= (ldb (byte 3 11) cc) 0) (= (ldb (byte 12 0) aqa) 0)
            (= (ldb (byte 12 16) aqa) 0) (/= (logand asq (- ps 1)) 0) (/= (logand acq (- ps 1)) 0))
        (progn
          (dev-refuse o +rf-start+ "nvme: the controller cannot start (CSTS.CFS set): CC.MPS " (udec mps)
                      " (0 to 4), CC.CSS " (udec (ldb (byte 3 4) cc)) " (0), CC.AMS " (udec (ldb (byte 3 11) cc))
                      " (0), AQA " (hex aqa 8) " (both sizes above 0), ASQ " (hex asq 16) ", ACQ " (hex acq 16)
                      " (aligned to " (udec ps) " bytes)")
          (setf (breg o +r-csts+) +csts-cfs+))
        (progn
          (setf (aref (nvme-sq-base o) 0) asq (aref (nvme-sq-size o) 0) (+ (ldb (byte 12 0) aqa) 1)
                (aref (nvme-sq-cq o) 0) 0 (aref (nvme-sq-head o) 0) 0 (aref (nvme-sq-tail o) 0) 0
                (aref (nvme-cq-base o) 0) acq (aref (nvme-cq-size o) 0) (+ (ldb (byte 12 16) aqa) 1)
                (aref (nvme-cq-head o) 0) 0 (aref (nvme-cq-tail o) 0) 0 (aref (nvme-cq-phase o) 0) 1
                (aref (nvme-cq-iv o) 0) 0 (aref (nvme-cq-ien o) 0) 1
                (nvme-sqs o) 1 (nvme-cqs o) 1)
          (setf (breg o +r-csts+) +csts-rdy+))))
  nil)

(defun cc-write (o v)
  "CC written V ([NVME14] 3.1.5)"
  (declare (type nvme o) (type u32 v))
  (let* ((old (breg o +r-cc+)) (en (logand v +cc-en+)) (was (logand old +cc-en+)))
    (declare (type u32 old en was))
    (when (and (= was 1) (= en 1) (/= (logand v +cc-fixed+) (logand old +cc-fixed+)))
      (dev-refuse o +rf-cc-fixed+ "nvme: CC " (hex v 8) " changes MPS, AMS, CSS or a queue entry size while EN is 1:"
                  " they keep " (hex (logand old +cc-fixed+) 8))
      (setq v (logior (logand v (wrap 32 (lognot +cc-fixed+))) (logand old +cc-fixed+))))
    (if (and (= was 1) (= en 0))
        (controller-reset o)
        (progn
          (setf (breg o +r-cc+) (logand v +cc-writable+))
          (let ((shn (ldb (byte 2 14) v)) (oshn (ldb (byte 2 14) old)))
            (declare (type u32 shn oshn))
            (cond ((and (/= shn 0) (= oshn 0))
                   (setf (breg o +r-csts+) (logior (logand (breg o +r-csts+) (wrap 32 (lognot #xC))) +csts-shst-done+)))
                  ((and (= shn 0) (/= oshn 0))
                   (setf (breg o +r-csts+) (logand (breg o +r-csts+) (wrap 32 (lognot #xC)))))))
          (when (and (= was 0) (= en 1)) (start o)))))
  nil)

;;; ---- doorbells ------------------------------------------------------------------------------------

(defun bad-doorbell (o info)
  "a doorbell write dropped: with an Asynchronous Event Request outstanding, an Error event ([NVME14] 4.1, figure 145)"
  (declare (type nvme o) (type u32 info))
  (when (> (nvme-aer-n o) 0)
    (event o 0 info 1)
    (deliver-events o))
  nil)

(defun doorbell (o off v)
  "the doorbell at byte OFF written V"
  (declare (type nvme o) (type u32 off v))
  (let* ((y (ash (- off +r-db+) -3)) (cq (ldb (byte 1 2) off)) (d (logand v #xFFFF)))
    (declare (type u32 y cq d))
    (cond ((not (logbitp 0 (breg o +r-cc+)))
           (dev-refuse o +rf-db-stopped+ "nvme: a doorbell (" (hex off 4) ") written " (hex v 8)
                       " while the controller is disabled (CC.EN 0): dropped"))
          ((not (logbitp y (if (= cq 1) (nvme-cqs o) (nvme-sqs o))))
           (dev-refuse o +rf-db-queue+ "nvme: the doorbell at " (hex off 4) " is of no queue: " (hex v 8) " dropped")
           (bad-doorbell o 0))
          ((let ((size (if (= cq 1) (aref (nvme-cq-size o) y) (aref (nvme-sq-size o) y))))
             (declare (type u32 size))
             (or (>= d size)
                 (and (= cq 1) (> (mod (- (+ d size) (aref (nvme-cq-head o) y)) size)
                            (mod (- (+ (aref (nvme-cq-tail o) y) size) (aref (nvme-cq-head o) y)) size)))))
           (dev-refuse o +rf-db-value+ "nvme: the doorbell at " (hex off 4) " written " (hex v 8)
                       ": past the queue's size or, for a CQ head, past the entries posted; dropped")
           (bad-doorbell o 1))
          ((= cq 1)
           (setf (aref (nvme-cq-head o) y) d)
           (irq-update o)
           (dotimes (s +nvme-queues+)
             (when (and (logbitp s (nvme-sqs o)) (= (aref (nvme-sq-cq o) s) y)) (run-sq o s)))
           (when (= y 0) (deliver-events o)))
          ((not (running-p o))
           (setf (aref (nvme-sq-tail o) y) d)
           (unless (logbitp 2 (aref (nvme-cfg o) 1))
             (dev-refuse o +rf-db-stopped+ "nvme: SQ " (udec y) "'s tail written with bus mastering off (CMD.BME 0):"
                         " its commands run when it is set"))
           (when (/= (logand (breg o +r-csts+) #xC) 0)
             (dev-refuse o +rf-db-stopped+ "nvme: SQ " (udec y) "'s tail written after a shutdown (CSTS.SHST "
                         (udec (ldb (byte 2 2) (breg o +r-csts+))) "): no command runs until a Controller Reset")))
          (t
           (setf (aref (nvme-sq-tail o) y) d)
           (run-sq o y))))
  nil)

;;; ---- the registers ------------------------------------------------------------------------------------

;;; BAR0's registers. Every register reads its word of BAR0 (BREG), but where one says otherwise; the MSI-X table and
;;; pending bits are the interrupt's own windows (nvme-read, nvme-write).
(defun intm-write (o off v)
  "INTMS (a 1 masks) or INTMC (a 1 unmasks) written V"
  (declare (type nvme o) (type u32 off v))
  (if (msix-enabled-p o)
      (dev-refuse o +rf-intm-msix+ "nvme: INTMS or INTMC (" (hex off 2) ") written " (hex v 8)
                  " with MSI-X enabled (undefined, 3.1.3): dropped")
      (progn (setf (nvme-intm o) (if (= off +r-intms+) (logior (nvme-intm o) v)
                                     (logand (nvme-intm o) (wrap 32 (lognot v)))))
             (irq-update o)))
  nil)

(defun aq-write (o off v keep)
  "AQA, ASQ or ACQ written V, of which KEEP is stored: not while CC.EN is 1"
  (declare (type nvme o) (type u32 off v keep))
  (if (logbitp 0 (breg o +r-cc+))
      (dev-refuse o +rf-aq-enabled+ "nvme: AQA, ASQ or ACQ (" (hex off 4) ") written " (hex v 8)
                  " while CC.EN is 1: dropped, it keeps " (hex (breg o off) 8))
      (setf (breg o off) (logand v keep)))
  nil)

(defdevice nvme-bar :size #x4000 :aligned t :state (nvme o :declared t) :rest (breg o off))
(defdevreg nvme-bar intms  #x000C :keep 0 :read (nvme-intm o) :write ((intm-write o +r-intms+ v)))
(defdevreg nvme-bar intmc  #x0010 :keep 0 :read (nvme-intm o) :write ((intm-write o +r-intmc+ v)))
(defdevreg nvme-bar cc     #x0014 :keep 0 :read (breg o +r-cc+) :write ((cc-write o v)))
(defdevreg nvme-bar aqa    #x0024 :keep 0 :read (breg o +r-aqa+) :write ((aq-write o +r-aqa+ v #x0FFF0FFF)))
(defdevreg nvme-bar asq    #x0028 :keep 0 :read (breg o +r-asq+) :write ((aq-write o +r-asq+ v #xFFFFF000)))
(defdevreg nvme-bar asq-hi #x002C :keep 0 :read (breg o +r-asq-hi+) :write ((aq-write o +r-asq-hi+ v #xFFFFFFFF)))
(defdevreg nvme-bar acq    #x0030 :keep 0 :read (breg o +r-acq+) :write ((aq-write o +r-acq+ v #xFFFFF000)))
(defdevreg nvme-bar acq-hi #x0034 :keep 0 :read (breg o +r-acq-hi+) :write ((aq-write o +r-acq-hi+ v #xFFFFFFFF)))
;; the doorbells of the 17 queue pairs, and what lies past the last one's
(defdevreg nvme-bar doorbells (#x1000 :count 34) :keep 0 :read 0 :write ((doorbell o (+ +r-db+ (* i 4)) v)))
(defdevreg nvme-bar past-doorbells (#x1088 :count 990) :keep 0 :read 0
  :write ((dev-refuse o +rf-db-queue+ "nvme: the doorbell at " (hex (+ +r-db-end+ (* i 4)) 4)
                      " is past the last queue's (16): " (hex v 8) " dropped")
          (bad-doorbell o 0)))
(define-device-access nvme-bar :read nvme-bar-read :write nvme-bar-write)

(defun nvme-read (o off)
  "the BAR0 word at byte offset OFF"
  (declare (type nvme o) (type u32 off))
  (cond ((not (bar-on-p o)) #xFFFFFFFF)
        ((and (>= off +r-msix+) (< off +r-msix-end+)) (pci-irq-table-read (nvme-irq o) (- off +r-msix+)))
        ((and (>= off +r-pba+) (< off #x4000)) (pci-irq-pba-read (nvme-irq o) (- off +r-pba+)))
        (t (nvme-bar-read o off))))

(defun nvme-write (o off v mask)
  "the BAR0 word at byte offset OFF written V in the byte lanes MASK"
  (declare (type nvme o) (type u32 off v mask))
  (cond ((not (bar-on-p o))
         (dev-refuse o +rf-bar-off+ "nvme: BAR0 written at " (hex off 4) " with its memory space off (CMD.MSE "
                     (udec (ldb (byte 1 1) (aref (nvme-cfg o) 1))) ", power state D"
                     (udec (ldb (byte 2 0) (aref (nvme-cfg o) 17)))
                     "): dropped"))
        ((and (>= off +r-msix+) (< off +r-msix-end+)) (pci-irq-table-write (nvme-irq o) (- off +r-msix+) v mask))
        ((/= mask #xFFFFFFFF)
         (dev-refuse o +rf-narrow+ "nvme: BAR0 written at " (hex off 4) " in byte lanes " (hex mask 8)
                     ": the registers take aligned 32-bit accesses; dropped"))
        (t (nvme-bar-write o off v)))
  nil)
