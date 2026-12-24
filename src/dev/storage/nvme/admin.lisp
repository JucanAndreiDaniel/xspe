;;;; admin.lisp - the NVMe controller's Admin command set: queues, Identify, features, log pages, events, Abort.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NVME14] 5, the sections named below; the data structures' offsets
;;;; checked against [FBSDNVME].
;;;;
;;;; - The mandatory commands (figure 139): Create and Delete I/O
;;;;   Completion and Submission Queue (5.3-5.6), Get Log Page (5.14),
;;;;   Identify (5.15), Abort (5.1), Set and Get Features (5.21, 5.13),
;;;;   Asynchronous Event Request (5.2). Any other opcode, the optional ones
;;;;   included (OACS 0), ends with Invalid Command Opcode, said once with
;;;;   its value.
;;;; - Queues. Up to 16 I/O queue pairs (Number of Queues answers 16 of
;;;;   each whatever is asked, and only before a queue is created: else
;;;;   Command Sequence Error, 5.21.1.7), 2 to 2048 entries (CAP.MQES),
;;;;   physically contiguous (CAP.CQR: PC 0 is Invalid Field), page
;;;;   aligned (else PRP Offset Invalid), with CC.IOSQES 6 and IOCQES 4
;;;;   (else Invalid Queue Size), a completion queue's vector below 17
;;;;   (else Invalid Interrupt Vector). A completion queue with a
;;;;   submission queue on it is not deleted (Invalid Queue Deletion).
;;;; - Identify: the namespace (CNS 00h), the controller (01h), the active
;;;;   namespace list (02h) and the namespace's identification descriptors
;;;;   (03h); another CNS is Invalid Field, said once. NN 1: NSID 1 is the
;;;;   namespace (inactive when the machine attached no image: CNS 00h
;;;;   gives zeros, the others Invalid Field, 6.1.5), NSID 0 and 2 to
;;;;   FFFFFFFEh are Invalid Namespace or Format, FFFFFFFFh too for CNS 00h
;;;;   (no namespace management). The controller's strings: MN "xspe NVMe
;;;;   controller", SN the namespace UUID's first ten bytes in hexadecimal,
;;;;   FR "1.0" (this description's choices); SUBNQN the UUID-based NQN
;;;;   (7.9) of the namespace UUID; RAB 6, ACL 3, AERL 3, the power state
;;;;   descriptor's 25 W, 16 us and 4 us ([QEMU]'s); WCTEMP 0157h (the
;;;;   value 5.15.2.2 recommends), CCTEMP 0175h ([QEMU]'s). The
;;;;   identification descriptors are the EUI-64 and the UUID the machine
;;;;   gave (NVME-SET-EUI64, NVME-SET-UUID); with neither the list is empty,
;;;;   said once (5.15.2.4 wants one).
;;;; - Features. Arbitration, Power Management (power state 0 only),
;;;;   Temperature Threshold (the composite temperature's: the 8 sensors
;;;;   are not implemented, so TMPSEL Fh, "all implemented temperature
;;;;   sensors", sets none; the warning's event is sent when the warning
;;;;   becomes set, not at each Set while it stays set *(this description's
;;;;   reading of 5.21.1.4: [QEMU] sends one at each)*), Error Recovery (DULBE refused: NSFEAT bit 2
;;;;   is 0), Number of Queues, Interrupt Coalescing, Interrupt Vector
;;;;   Configuration (the vector of an I/O completion queue; vector 0 reads
;;;;   CD 1, the admin queue's interrupts are not coalesced, [QEMU]'s),
;;;;   Write Atomicity Normal, Asynchronous Event Configuration (bit 14
;;;;   refused: no Endurance Groups). Get Features' Select: current,
;;;;   default, saved (the default: none is saveable) and the capabilities
;;;;   (changeable; Error Recovery namespace specific). Set Features' Save
;;;;   is Feature Identifier Not Saveable. The Volatile Write Cache (none,
;;;;   VWC 0) and every other feature are Invalid Field, said once.
;;;; - Log pages (5.14.1): Error Information (4 entries, the newest first;
;;;;   Parameter Error Location FFFFh: not tracked), SMART / Health
;;;;   Information (the counters of Read and Write commands, data units
;;;;   in thousands rounded up, power cycles 1, the composite temperature
;;;;   323 K ([QEMU]'s), available spare 100% and its threshold 10% (this
;;;;   description's choice: nothing is spent), the error count; power-on
;;;;   hours 0: time is not described), Firmware Slot Information (slot 1
;;;;   active, read only: FRMW 03h). The offset and the 32-bit length are
;;;;   supported (LPA bit 2); an offset past the page, not dword aligned,
;;;;   or a namespace other than 0 or FFFFFFFFh (none is per namespace) is
;;;;   Invalid Field; the bytes past the page's end are not written. RAE
;;;;   clear clears the Error (01h) and SMART (02h) events.
;;;; - Asynchronous Event Request: up to 4 outstanding (else Asynchronous
;;;;   Event Request Limit Exceeded); completed with an event waiting
;;;;   whose type is not masked, which masks the type until its log page is
;;;;   read with RAE clear (5.2). The events: Write to Invalid Doorbell
;;;;   Register and Invalid Doorbell Write Value (nvme.lisp), and the SMART
;;;;   critical warning of the temperature (5.21.1.4) when its bit of the
;;;;   Asynchronous Event Configuration is set. Up to 64 events wait; past
;;;;   that one is dropped, said once ([QEMU]'s limit).
;;;; - Abort (5.1): every command but an Asynchronous Event Request
;;;;   completes in the doorbell write that submits it, so only those can be
;;;;   aborted: the request completes with Command Abort Requested before
;;;;   the Abort, which reports bit 0 of Dword 0 clear; else bit 0 set
;;;;   ("not aborted").

(in-package :dev.storage.nvme)

;; the Admin commands, by their opcode ([NVME14] figure 139)
(defcommands nvme-admin
  :width 8 :state (nvme o) :answers u32
  :unknown ((setf (nvme-unknown o) (+ (nvme-unknown o) 1))
            (dev-refuse o +rf-admin-op+ "nvme: admin command " (hex insn 2) " is not described: Invalid Command Opcode")
            +sc-opcode+))
(definsn nvme-admin delete-io-sq "00000000" (delete-sq o))
(definsn nvme-admin create-io-sq "00000001" (create-sq o))
(definsn nvme-admin get-log-page "00000010" (get-log-page o))
(definsn nvme-admin delete-io-cq "00000100" (delete-cq o))
(definsn nvme-admin create-io-cq "00000101" (create-cq o))
(definsn nvme-admin identify "00000110" (identify o))
(definsn nvme-admin abort "00001000" (abort-command o))
(definsn nvme-admin set-features "00001001" (set-features o))
(definsn nvme-admin get-features "00001010" (get-features o))
(definsn nvme-admin async-event-request "00001100" (async-event-request o))
(define-commands nvme-admin :run admin-run)

(defun admin-command (o)
  "the admin command in CDW -> its status"
  (declare (type nvme o))
  (let ((opc (ldb (byte 8 0) (aref (nvme-cdw o) 0))))
    (declare (type u32 opc))
    (admin-run o opc)))

;;; ---- queues ([NVME14] 5.3-5.6) ----------------------------------------------------------------------------

(defun io-qid-p (q) (declare (type u32 q)) (and (>= q 1) (<= q +nvme-io-max+)))

(defun create-cq (o)
  (declare (type nvme o))
  (let* ((c (nvme-cdw o)) (q (ldb (byte 16 0) (aref c 10))) (size (ldb (byte 16 16) (aref c 10)))
         (pc (ldb (byte 1 0) (aref c 11))) (ien (ldb (byte 1 1) (aref c 11))) (iv (ldb (byte 16 16) (aref c 11)))
         (base (logior (aref c 6) (ash (aref c 7) 32))))
    (declare (type u32 q size pc ien iv) (type u64 base))
    (cond ((or (not (io-qid-p q)) (logbitp q (nvme-cqs o))) +sc-qid+)
          ((or (= size 0) (> size +nvme-mqes+) (/= (ldb (byte 4 20) (breg o +r-cc+)) 4)) +sc-qsize+)
          ((= pc 0) +sc-field+)
          ((>= iv +nvme-vectors+) +sc-vector+)
          ((/= (logand base (- (page-size o) 1)) 0) +sc-prp-offset+)
          (t (setf (aref (nvme-cq-base o) q) base (aref (nvme-cq-size o) q) (+ size 1) (aref (nvme-cq-head o) q) 0
                   (aref (nvme-cq-tail o) q) 0 (aref (nvme-cq-phase o) q) 1 (aref (nvme-cq-iv o) q) iv
                   (aref (nvme-cq-ien o) q) ien (nvme-cqs o) (logior (nvme-cqs o) (ash 1 q)) (nvme-created o) 1)
             +sc-ok+))))

(defun create-sq (o)
  (declare (type nvme o))
  (let* ((c (nvme-cdw o)) (q (ldb (byte 16 0) (aref c 10))) (size (ldb (byte 16 16) (aref c 10)))
         (pc (ldb (byte 1 0) (aref c 11))) (cq (ldb (byte 16 16) (aref c 11)))
         (base (logior (aref c 6) (ash (aref c 7) 32))))
    (declare (type u32 q size pc cq) (type u64 base))
    (cond ((or (not (io-qid-p q)) (logbitp q (nvme-sqs o)) (not (io-qid-p cq))) +sc-qid+)
          ((not (logbitp cq (nvme-cqs o))) +sc-cq-invalid+)
          ((or (= size 0) (> size +nvme-mqes+) (/= (ldb (byte 4 16) (breg o +r-cc+)) 6)) +sc-qsize+)
          ((= pc 0) +sc-field+)
          ((/= (logand base (- (page-size o) 1)) 0) +sc-prp-offset+)
          (t (setf (aref (nvme-sq-base o) q) base (aref (nvme-sq-size o) q) (+ size 1) (aref (nvme-sq-head o) q) 0
                   (aref (nvme-sq-tail o) q) 0 (aref (nvme-sq-cq o) q) cq
                   (nvme-sqs o) (logior (nvme-sqs o) (ash 1 q)) (nvme-created o) 1)
             +sc-ok+))))

(defun delete-sq (o)
  (declare (type nvme o))
  (let ((q (ldb (byte 16 0) (aref (nvme-cdw o) 10))))
    (declare (type u32 q))
    (if (or (not (io-qid-p q)) (not (logbitp q (nvme-sqs o))))
        +sc-qid+
        (progn (setf (nvme-sqs o) (logand (nvme-sqs o) (wrap 32 (lognot (ash 1 q)))))
               +sc-ok+))))

(defun delete-cq (o)
  (declare (type nvme o))
  (let ((q (ldb (byte 16 0) (aref (nvme-cdw o) 10))) (used 0))
    (declare (type u32 q used))
    (dotimes (s +nvme-queues+)
      (when (and (logbitp s (nvme-sqs o)) (= (aref (nvme-sq-cq o) s) q)) (setq used 1)))
    (cond ((or (not (io-qid-p q)) (not (logbitp q (nvme-cqs o)))) +sc-qid+)
          ((= used 1) +sc-qdelete+)
          (t (setf (nvme-cqs o) (logand (nvme-cqs o) (wrap 32 (lognot (ash 1 q)))))
             (irq-update o)
             +sc-ok+))))

;;; ---- Abort and Asynchronous Event Request ([NVME14] 5.1, 5.2) --------------------------------------------

(defun cq-free (o q)
  "the free slots of completion queue Q"
  (declare (type nvme o) (type u32 q))
  (let ((size (aref (nvme-cq-size o) q)))
    (declare (type u32 size))
    (- size 1 (mod (- (+ (aref (nvme-cq-tail o) q) size) (aref (nvme-cq-head o) q)) size))))

(defun abort-command (o)
  (declare (type nvme o))
  (let* ((c (nvme-cdw o)) (sq (ldb (byte 16 0) (aref c 10))) (cid (ldb (byte 16 16) (aref c 10))) (at 4))
    (declare (type u32 sq cid at))
    (when (= sq 0)
      (dotimes (k (nvme-aer-n o)) (when (= (aref (nvme-aer-cid o) k) cid) (setq at k))))
    (setf (nvme-dw0 o) 1)
    (when (and (< at 4) (>= (cq-free o 0) 2))
      (dotimes (j (- (nvme-aer-n o) at 1)) (setf (aref (nvme-aer-cid o) (+ at j)) (aref (nvme-aer-cid o) (+ at j 1))))
      (setf (nvme-aer-n o) (- (nvme-aer-n o) 1))
      (complete o 0 cid +sc-abort-requested+)
      (setf (nvme-dw0 o) 0))
    +sc-ok+))

(defun async-event-request (o)
  (declare (type nvme o))
  (if (> (nvme-aer-n o) +nvme-aerl+)
      +sc-aer-limit+
      (progn (setf (aref (nvme-aer-cid o) (nvme-aer-n o)) (ldb (byte 16 16) (aref (nvme-cdw o) 0))
                   (nvme-aer-n o) (+ (nvme-aer-n o) 1))
             +nvme-held+)))

(defun temperature-check (o was)
  "the SMART critical warning of the temperature (5.14.1.2 bit 1, 5.21.1.4): its event when it becomes set with its
   bit of the Asynchronous Event Configuration (WAS: the warnings reported before the change)"
  (declare (type nvme o) (type u32 was))
  (let ((w (if (or (>= +nvme-temp+ (nvme-f-tover o)) (<= +nvme-temp+ (nvme-f-tunder o))) 2 0)))
    (declare (type u32 w))
    (setf (nvme-warn o) w)
    (when (and (logbitp 1 (logand w (nvme-f-aec o))) (not (logbitp 1 was)))
      (event o 1 1 2)))
  nil)

;;; ---- features ([NVME14] 5.13, 5.21) -------------------------------------------------------------------------

(defun feature-p (fid)
  "FID is a feature described: 01h, 02h, 04h, 05h, 07h to 0Bh"
  (declare (type u32 fid))
  (and (< fid 32) (logbitp fid #xFB6)))

(defun feature-refused (o fid)
  (declare (type nvme o) (type u32 fid))
  (setf (nvme-unknown o) (+ (nvme-unknown o) 1))
  (dev-refuse o +rf-feature+ "nvme: feature " (hex fid 2) " is not supported: Invalid Field in Command")
  +sc-field+)

(defun ns-feature-p (o)
  "the namespace of a namespace specific feature: NSID 1 or FFFFFFFFh"
  (declare (type nvme o))
  (let ((ns (aref (nvme-cdw o) 1)))
    (declare (type u32 ns))
    (or (= ns 1) (= ns #xFFFFFFFF))))

;; the features by their identifier, the value set from V ([NVME14] 5.21.1)
(defcommands nvme-set-feature
  :width 8 :state (nvme o) :with ((v u32)) :answers u32 :unknown (+sc-field+))
(definsn nvme-set-feature arbitration "00000001"
  (setf (nvme-f-arb o) (logand v #xFFFFFF07))
  +sc-ok+)
(definsn nvme-set-feature power-management "00000010"
  (if (/= (ldb (byte 5 0) v) 0) +sc-field+ (progn (setf (nvme-f-pm o) (logand v #xFF)) +sc-ok+)))
(definsn nvme-set-feature temperature-threshold "00000100"
  (let ((sel (ldb (byte 4 16) v)) (th (ldb (byte 2 20) v)))
    (declare (type u32 sel th))
    (cond
      ((or (> th 1) (not (or (= sel 0) (= sel 15)))) +sc-field+)
      ((= sel 15) +sc-ok+)            ; every implemented sensor: none is
      (t
        (let ((was (logand (nvme-warn o) (nvme-f-aec o))))
          (declare (type u32 was))
          (if (= th 0)
              (setf (nvme-f-tover o) (ldb (byte 16 0) v))
              (setf (nvme-f-tunder o) (ldb (byte 16 0) v)))
          (temperature-check o was)
          +sc-ok+)))))
(definsn nvme-set-feature error-recovery "00000101"
  (cond ((not (ns-feature-p o)) +sc-namespace+)
        ((logbitp 16 v) +sc-field+)
        (t (setf (nvme-f-errrec o) (ldb (byte 16 0) v)) +sc-ok+)))
(definsn nvme-set-feature number-of-queues "00000111"
  (cond ((= (nvme-created o) 1) +sc-sequence+)
        ((or (= (ldb (byte 16 0) v) #xFFFF) (= (ldb (byte 16 16) v) #xFFFF)) +sc-field+)
        (t (setf (nvme-dw0 o) (logior (- +nvme-io-max+ 1) (ash (- +nvme-io-max+ 1) 16))) +sc-ok+)))
(definsn nvme-set-feature interrupt-coalescing "00001000"
  (setf (nvme-f-coal o) (logand v #xFFFF))
  +sc-ok+)
(definsn nvme-set-feature interrupt-vector "00001001"
  (let ((iv (ldb (byte 16 0) v)) (on 0))
    (declare (type u32 iv on))
    (dotimes (q +nvme-queues+)
      (when (and (>= q 1) (logbitp q (nvme-cqs o)) (= (aref (nvme-cq-iv o) q) iv)) (setq on 1)))
    (if (= on 0)
        +sc-field+
        (progn (setf (nvme-f-ivcd o) (if (logbitp 16 v) (logior (nvme-f-ivcd o) (ash 1 iv))
                                         (logand (nvme-f-ivcd o) (wrap 32 (lognot (ash 1 iv))))))
               +sc-ok+))))
(definsn nvme-set-feature write-atomicity "00001010"
  (setf (nvme-f-wan o) (logand v 1))
  +sc-ok+)
(definsn nvme-set-feature asynchronous-event-configuration "00001011"
  (if (logbitp 14 v)
      +sc-field+
      (let ((was (logand (nvme-warn o) (nvme-f-aec o))))
        (declare (type u32 was))
        (setf (nvme-f-aec o) (logand v #x3FFF))
        (temperature-check o was)
        +sc-ok+)))
(define-commands nvme-set-feature :run feature-set)

(defun set-features (o)
  (declare (type nvme o))
  (let* ((c (nvme-cdw o)) (fid (ldb (byte 8 0) (aref c 10))) (v (aref c 11)))
    (declare (type u32 fid v))
    (cond ((not (feature-p fid)) (feature-refused o fid))
          ((logbitp 31 (aref c 10)) +sc-not-saveable+)
          (t (feature-set o v fid)))))

;; a feature's current value, or its default when DFLT is 1, by its identifier: Get Features' Dword 0, Invalid Field
;; left to the caller ([NVME14] 5.13)
(defcommands nvme-feature-value
  :width 8 :state (nvme o) :with ((v u32) (dflt u32)) :answers u32 :unknown (0))
(definsn nvme-feature-value arbitration "00000001"
  (if (= dflt 1) 7 (nvme-f-arb o)))
(definsn nvme-feature-value power-management "00000010"
  (if (= dflt 1) 0 (nvme-f-pm o)))
(definsn nvme-feature-value temperature-threshold "00000100"
  (if (= (ldb (byte 2 20) v) 0)
      (if (= dflt 1) +nvme-wctemp+ (nvme-f-tover o))
      (if (= dflt 1) 0 (nvme-f-tunder o))))
(definsn nvme-feature-value error-recovery "00000101"
  (if (= dflt 1) 0 (nvme-f-errrec o)))
(definsn nvme-feature-value number-of-queues "00000111"
  (logior (- +nvme-io-max+ 1) (ash (- +nvme-io-max+ 1) 16)))
(definsn nvme-feature-value interrupt-coalescing "00001000"
  (if (= dflt 1) 0 (nvme-f-coal o)))
(definsn nvme-feature-value interrupt-vector "00001001"
  (let ((iv (ldb (byte 16 0) v)))
    (declare (type u32 iv))
    (logior iv (if (or (= iv 0) (and (= dflt 0) (logbitp iv (nvme-f-ivcd o)))) #x10000 0))))
(definsn nvme-feature-value write-atomicity "00001010"
  (if (= dflt 1) 0 (nvme-f-wan o)))
(definsn nvme-feature-value asynchronous-event-configuration "00001011"
  (if (= dflt 1) 0 (nvme-f-aec o)))
(define-commands nvme-feature-value :run feature-value)

(defun get-features (o)
  (declare (type nvme o))
  (let* ((c (nvme-cdw o)) (fid (ldb (byte 8 0) (aref c 10))) (sel (ldb (byte 3 8) (aref c 10))) (v (aref c 11)))
    (declare (type u32 fid sel v))
    (cond ((not (feature-p fid)) (feature-refused o fid))
          ((> sel 3)
           (dev-refuse o +rf-select+ "nvme: Get Features' Select " (udec sel) " is reserved: Invalid Field in Command")
           +sc-field+)
          ((and (= fid 4) (or (> (ldb (byte 2 20) v) 1) (/= (ldb (byte 4 16) v) 0))) +sc-field+)
          ((and (= fid 5) (not (ns-feature-p o))) +sc-namespace+)
          ((and (= fid 9) (>= (ldb (byte 16 0) v) +nvme-vectors+)) +sc-field+)
          ((= sel 3) (setf (nvme-dw0 o) (if (= fid 5) 6 4)) +sc-ok+)
          (t (setf (nvme-dw0 o) (feature-value o (aref c 11) (if (= sel 0) 0 1) fid)) +sc-ok+))))

;;; ---- log pages ([NVME14] 5.14) ---------------------------------------------------------------------------

;; the log pages' bytes, by their identifier; 0: none such
(defcommands nvme-log-size
  :width 8 :answers u32 :unknown (0))
(definsn nvme-log-size error-information "00000001" (* 64 (+ +nvme-elpe+ 1)))
(definsn nvme-log-size smart-health "00000010" 512)
(definsn nvme-log-size firmware-slot "00000011" 512)
(define-commands nvme-log-size :run log-size)

(defun build-error-log (o)
  (declare (type nvme o))
  (buf-zero o 256)
  (dotimes (k (nvme-err-n o))
    (let ((b (* 64 k)))
      (declare (type u32 b))
      (put64 o b (aref (nvme-e-count o) k))
      (put32 o (+ b 8) (aref (nvme-e-id o) k))
      (put16 o (+ b 12) (aref (nvme-e-sf o) k))
      (put16 o (+ b 14) #xFFFF)
      (put64 o (+ b 16) (aref (nvme-e-lba o) k))
      (put32 o (+ b 24) (aref (nvme-e-nsid o) k))))
  nil)

(defun units (n)
  "N data units of 512 bytes in thousands, rounded up (5.14.1.2)"
  (declare (type u64 n))
  (floor (+ n 999) 1000))

(defun build-smart-log (o)
  (declare (type nvme o))
  (buf-zero o 512)
  (put8 o 0 (nvme-warn o))
  (put16 o 1 +nvme-temp+)
  (put8 o 3 100)
  (put8 o 4 10)
  (put64 o 32 (units (nvme-units-read o)))
  (put64 o 48 (units (nvme-units-written o)))
  (put64 o 64 (nvme-reads o))
  (put64 o 80 (nvme-writes o))
  (put64 o 112 1)
  (put64 o 176 (nvme-err-count o))
  nil)

(defun build-firmware-log (o)
  (declare (type nvme o))
  (buf-zero o 512)
  (put8 o 0 1)
  (put-ascii o 8 "1.0" 8)
  nil)

;; the log page built in the buffer, by its identifier: only 1, 2 and 3 come here, LOG-SIZE gives the others 0 and
;; none of them is built
(defcommands nvme-log
  :width 8 :state (nvme o))
(definsn nvme-log error-information "00000001" (build-error-log o))
(definsn nvme-log smart-health "00000010" (build-smart-log o))
(definsn nvme-log firmware-slot "00000011" (build-firmware-log o))
(define-commands nvme-log :run build-log)

(defun get-log-page (o)
  (declare (type nvme o))
  (let* ((c (nvme-cdw o)) (lid (ldb (byte 8 0) (aref c 10))) (rae (ldb (byte 1 15) (aref c 10)))
         (numd (+ (logior (ldb (byte 16 16) (aref c 10)) (ash (ldb (byte 16 0) (aref c 11)) 16)) 1))
         (off (logior (aref c 12) (ash (aref c 13) 32))) (ns (aref c 1)) (size (log-size lid)))
    (declare (type u32 lid rae size ns) (type u64 numd off))
    (cond ((= size 0)
           (setf (nvme-unknown o) (+ (nvme-unknown o) 1))
           (dev-refuse o +rf-log+ "nvme: log page " (hex lid 2) " is not supported: Invalid Field in Command")
           +sc-field+)
          ((or (and (/= ns 0) (/= ns #xFFFFFFFF)) (/= (logand off 3) 0) (> off size)) +sc-field+)
          ((> (* 4 numd) +nvme-xfer-max+) +sc-field+)
          (t
           (let ((st (prp-map o (* 4 numd))))
             (declare (type u32 st))
             (if (/= st 0)
                 st
                 (progn
                   (build-log o lid)
                   (to-host o (+ (nvme-buf o) off) (min (* 4 numd) (- size off)))
                   (when (= rae 0)
                     (cond ((= lid 1) (clear-event o 0))
                           ((= lid 2) (clear-event o 1))))
                   +sc-ok+)))))))

;;; ---- Identify ([NVME14] 5.15) -----------------------------------------------------------------------------

(defun hex-digit (n) (declare (type u32 n)) (if (< n 10) (+ 48 n) (+ 87 n)))

(defun uuid-p (o)
  (declare (type nvme o))
  (let ((any 0))
    (declare (type u32 any))
    (dotimes (k 16) (setq any (logior any (aref (nvme-uuid o) k))))
    (/= any 0)))

(defun put-uuid-text (o off)
  "the namespace UUID as RFC 4122's text, 36 characters, at byte OFF of the buffer"
  (declare (type nvme o) (type u32 off))
  (let ((at off))
    (declare (type u32 at))
    (dotimes (k 16)
      (when (or (= k 4) (= k 6) (= k 8) (= k 10)) (put8 o at 45) (setq at (+ at 1)))
      (put8 o at (hex-digit (ash (aref (nvme-uuid o) k) -4)))
      (put8 o (+ at 1) (hex-digit (logand (aref (nvme-uuid o) k) 15)))
      (setq at (+ at 2))))
  nil)

(defmacro put-nqn-prefix (o off)
  (let ((s "nqn.2014-08.org.nvmexpress:uuid:"))
    `(progn ,@(loop for k from 0 below (length s) collect `(put8 ,o ,(+ off k) ,(char-code (char s k)))) nil)))

(defun build-identify-controller (o)
  (declare (type nvme o))
  (buf-zero o 4096)
  (put16 o 0 (nvme-vid o))
  (put16 o 2 (nvme-ssvid o))
  (dotimes (k 10)
    (put8 o (+ 4 (* 2 k)) (hex-digit (ash (aref (nvme-uuid o) k) -4)))
    (put8 o (+ 5 (* 2 k)) (hex-digit (logand (aref (nvme-uuid o) k) 15))))
  (put-ascii o 24 "xspe NVMe controller" 40)
  (put-ascii o 64 "1.0" 8)
  (put8 o 72 6)                            ; RAB
  (put8 o 77 5)                            ; MDTS: 128 KiB
  (put32 o 80 +vs+)
  (put8 o 111 1)                           ; CNTRLTYPE: an I/O controller
  (put8 o 258 3)                           ; ACL
  (put8 o 259 +nvme-aerl+)
  (put8 o 260 3)                           ; FRMW: one slot, read only
  (put8 o 261 4)                           ; LPA: extended data
  (put8 o 262 +nvme-elpe+)
  (put16 o 266 +nvme-wctemp+)
  (put16 o 268 +nvme-cctemp+)
  (put8 o 512 #x66)                        ; SQES
  (put8 o 513 #x44)                        ; CQES
  (put32 o 516 1)                          ; NN
  (put16 o 520 #x18)                       ; ONCS: Write Zeroes, Save and Select
  (put8 o 525 6)                           ; VWC: none; Flush takes NSID FFFFFFFFh
  (put-nqn-prefix o 768)
  (put-uuid-text o 800)
  (put16 o 2048 #x9C4)                     ; PSD0: 25 W
  (put32 o 2052 #x10)                      ; ENLAT
  (put32 o 2056 4)                         ; EXLAT
  nil)

(defun build-identify-namespace (o)
  (declare (type nvme o))
  (buf-zero o 4096)
  (put64 o 0 (nvme-blocks o))
  (put64 o 8 (nvme-blocks o))
  (put64 o 16 (nvme-blocks o))
  (put8 o 99 (if (blk-writable-p (nvme-med o)) 0 1))      ; NSATTR: write protected when it takes no writes
  (dotimes (k 8) (put8 o (+ 120 k) (ldb (byte 8 (- 56 (* 8 k))) (nvme-eui64 o))))
  (put32 o 128 #x00090000)                 ; LBAF0: 512-byte blocks, no metadata
  nil)

(defun build-descriptors (o)
  (declare (type nvme o))
  (buf-zero o 4096)
  (let ((at 0))
    (declare (type u32 at))
    (when (/= (nvme-eui64 o) 0)
      (put8 o 0 1) (put8 o 1 8)
      (dotimes (k 8) (put8 o (+ 4 k) (ldb (byte 8 (- 56 (* 8 k))) (nvme-eui64 o))))
      (setq at 12))
    (if (uuid-p o)
        (progn (put8 o at 3) (put8 o (+ at 1) 16)
               (dotimes (k 16) (put8 o (+ at 4 k) (aref (nvme-uuid o) k))))
        (when (= at 0)
          (dev-refuse o +rf-no-id+ "nvme: the namespace has no EUI-64 or UUID (NVME-SET-EUI64, NVME-SET-UUID):"
                      " its identification descriptor list is empty"))))
  nil)

;; Identify, by its CNS ([NVME14] 5.15.1): the status the namespace ID and the namespace give it, and the page
(defcommands nvme-identify
  :width 8 :state (nvme o) :with ((ns u32)) :answers u32
  :unknown ((setf (nvme-unknown o) (+ (nvme-unknown o) 1))
            (dev-refuse o +rf-cns+ "nvme: Identify's CNS " (hex insn 2) " is not supported: Invalid Field in Command")
            +sc-field+))
(definsn nvme-identify namespace-page "00000000" (if (/= ns 1) +sc-namespace+ +sc-ok+))
(definsn nvme-identify controller "00000001" +sc-ok+)
(definsn nvme-identify active-namespace-list "00000010" (if (>= ns #xFFFFFFFE) +sc-namespace+ +sc-ok+))
(definsn nvme-identify descriptor-list "00000011"
  (cond ((/= ns 1) +sc-namespace+)
        ((= (nvme-blocks o) 0) +sc-field+)
        (t +sc-ok+)))
(define-commands nvme-identify :run identify-status)

(defcommands nvme-identify-page
  :width 8 :state (nvme o) :with ((ns u32)))
(definsn nvme-identify-page namespace-page "00000000"
  (if (> (nvme-blocks o) 0) (build-identify-namespace o) (buf-zero o 4096)))
(definsn nvme-identify-page controller "00000001"
  (build-identify-controller o))
(definsn nvme-identify-page active-namespace-list "00000010"
  (buf-zero o 4096)
  (when (and (> (nvme-blocks o) 0) (= ns 0)) (put32 o 0 1)))
(definsn nvme-identify-page descriptor-list "00000011"
  (build-descriptors o))
(define-commands nvme-identify-page :run identify-page)

(defun identify (o)
  (declare (type nvme o))
  (let* ((c (nvme-cdw o)) (cns (ldb (byte 8 0) (aref c 10))) (ns (aref c 1)) (st (identify-status o ns cns)))
    (declare (type u32 cns ns st))
    (when (= st +sc-ok+)
      (setq st (prp-map o 4096))
      (when (= st +sc-ok+)
        (identify-page o ns cns)
        (reply o 4096)))
    st))
