;;;; nvm.lisp - the NVMe namespace over a block medium, the NVM commands: Read, Write, Flush, Write Zeroes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NVME14] 6, the sections named below.
;;;;
;;;; - The namespace (6.1): NSID 1 (Identify's NN 1), over a medium of
;;;;   src/dev/storage/blk the machine attaches (NVME-SET-NAMESPACE: a raw or
;;;;   Android sparse image), in logical blocks of 512 bytes (LBA format 0,
;;;;   no metadata, no protection information), its size the image's
;;;;   rounded up to a block. Without an image NSID 1 is inactive. The
;;;;   medium's writes go to its overlay (NVME-SET-OVERLAY): without one, or
;;;;   with a medium over 128 GiB (which takes none, said once), the
;;;;   namespace is write protected (NSATTR bit 0) and Write and Write
;;;;   Zeroes end with Attempted Write to Read Only Range before any data
;;;;   (figures 406, 414: the condition is the medium's, not the namespace
;;;;   write protection's), said once.
;;;; - NSID: 0, and 2 to FFFFFFFEh, are Invalid Namespace or Format; NSID
;;;;   1 inactive, or FFFFFFFFh on a command that does not take it, Invalid
;;;;   Field in Command (6.1.5, figure 105). Flush takes FFFFFFFFh (VWC bits
;;;;   2:1 11b).
;;;; - Read and Write (6.9, 6.15): SLBA and NLB, the data by PRPs; a range
;;;;   past the namespace is LBA Out of Range (the error log's LBA the
;;;;   starting one), a transfer past MDTS Invalid Field (MDTS first, as
;;;;   [QEMU]). LR, FUA, PRINFO, DSM and the tags have nothing to act on: no
;;;;   error recovery, cache or protection information is described. The
;;;;   SMART log counts the commands and their 512-byte units.
;;;; - Flush (6.8): no volatile write cache, so it completes at once.
;;;; - Write Zeroes (6.17, ONCS bit 3): the blocks written with zeros in
;;;;   the overlay; DEAC asks for a deallocation the namespace does not
;;;;   describe (DLFEAT 0), so the blocks are written. No MDTS applies.
;;;; - Compare, Write Uncorrectable, Dataset Management, Verify and the
;;;;   reservations (ONCS bits 0-2, 5, 7 clear) and any other opcode end
;;;;   with Invalid Command Opcode, said once with the opcode.

(in-package :dev.storage.nvme)

(defun nvme-set-namespace (o path len)
  "namespace 1 over the host image named by the LEN bytes at flat PATH -> 1; 0 when the image cannot be opened or is
   empty: no namespace is attached then. Its writes fail until NVME-SET-OVERLAY gives it an overlay"
  (declare (type nvme o) (type u32 path len))
  (when (= (nvme-buf o) 0) (setf (nvme-buf o) (stage-alloc +nvme-buf+)))
  (blk-close (nvme-med o))
  (blk-set-overlay (nvme-med o) 0)
  (setf (blk-written (nvme-med o)) 0 (nvme-blocks o) 0)
  (if (or (= len 0) (= (blk-open (nvme-med o) path len 512) 0))
      0
      (progn (setf (nvme-blocks o) (floor (+ (blk-bytes (nvme-med o)) 511) 512))
             1)))

(defun nvme-set-overlay (o base)
  "the namespace's write overlay at BASE in the wide space (sparse: nothing taken until written); 0: writes fail"
  (declare (type nvme o) (type u64 base))
  (if (> (* 512 (nvme-blocks o)) +blk-overlay-max+)
      (dev-refuse o +rf-big-overlay+ "nvme: the namespace's " (udec (nvme-blocks o)) " blocks are over 128 GiB and"
                  " take no write overlay: its writes fail")
      (blk-set-overlay (nvme-med o) base))
  nil)

(defun nvme-set-uuid (o ea)
  "the namespace's UUID, the 16 bytes at flat EA (RFC 4122's order): its identification descriptor, the controller's
   serial number and NQN"
  (declare (type nvme o) (type u32 ea))
  (dotimes (k 16) (setf (aref (nvme-uuid o) k) (mem-read 8 (+ ea k))))
  nil)

(defun nvme-set-eui64 (o v)
  "the namespace's IEEE EUI-64 (0: none)"
  (declare (type nvme o) (type u64 v))
  (setf (nvme-eui64 o) v)
  nil)

(defun nvme-written (o)
  "the blocks written to the namespace's overlay"
  (declare (type nvme o))
  (blk-written (nvme-med o)))

;;; ---- the commands ---------------------------------------------------------------------------------------

(defun ns-check (o broadcast)
  "the command's NSID -> 0 when it names the active namespace (or FFFFFFFFh and BROADCAST is 1), else its status"
  (declare (type nvme o) (type u32 broadcast))
  (let ((ns (aref (nvme-cdw o) 1)))
    (declare (type u32 ns))
    (cond ((= ns #xFFFFFFFF) (if (= broadcast 1) +sc-ok+ +sc-field+))
          ((/= ns 1) +sc-namespace+)
          ((= (nvme-blocks o) 0) +sc-field+)
          (t +sc-ok+))))

(defun range-check (o slba n)
  "N blocks from SLBA lie in the namespace -> 0, else LBA Out of Range with SLBA for the error log"
  (declare (type nvme o) (type u64 slba) (type u32 n))
  (if (and (< slba (nvme-blocks o)) (<= n (- (nvme-blocks o) slba)))
      +sc-ok+
      (progn (setf (nvme-err-lba o) slba) +sc-lba-range+)))

(defun read-only (o slba)
  "a write with no overlay: Attempted Write to Read Only Range"
  (declare (type nvme o) (type u64 slba))
  (dev-refuse o +rf-no-overlay+ "nvme: the namespace has no write overlay (NVME-SET-OVERLAY): its writes end with"
              " Attempted Write to Read Only Range")
  (setf (nvme-err-lba o) slba)
  +sc-read-only+)

(defun read-write (o write)
  "Read (WRITE 0) or Write (1)"
  (declare (type nvme o) (type u32 write))
  (let* ((c (nvme-cdw o)) (slba (logior (aref c 10) (ash (aref c 11) 32))) (n (+ (ldb (byte 16 0) (aref c 12)) 1))
         (st (ns-check o 0)))
    (declare (type u64 slba) (type u32 n st))
    (cond ((/= st 0) st)
          ((> (* 512 n) +nvme-xfer-max+) +sc-field+)
          ((/= (range-check o slba n) 0) +sc-lba-range+)
          ((and (= write 1) (not (blk-writable-p (nvme-med o)))) (read-only o slba))
          (t
           (setq st (prp-map o (* 512 n)))
           (when (= st 0)
             (dotimes (k n)
               (if (= write 1)
                   (progn (from-host o (nvme-buf o) 512) (blk-write (nvme-med o) (+ slba k) (nvme-buf o)))
                   (progn (blk-read (nvme-med o) (+ slba k) (nvme-buf o)) (to-host o (nvme-buf o) 512))))
             (if (= write 1)
                 (setf (nvme-writes o) (+ (nvme-writes o) 1) (nvme-units-written o) (+ (nvme-units-written o) n))
                 (setf (nvme-reads o) (+ (nvme-reads o) 1) (nvme-units-read o) (+ (nvme-units-read o) n))))
           st))))

(defun write-zeroes (o)
  (declare (type nvme o))
  (let* ((c (nvme-cdw o)) (slba (logior (aref c 10) (ash (aref c 11) 32))) (n (+ (ldb (byte 16 0) (aref c 12)) 1))
         (st (ns-check o 0)))
    (declare (type u64 slba) (type u32 n st))
    (cond ((/= st 0) st)
          ((/= (range-check o slba n) 0) +sc-lba-range+)
          ((not (blk-writable-p (nvme-med o))) (read-only o slba))
          (t (buf-zero o 512)
             (dotimes (k n) (blk-write (nvme-med o) (+ slba k) (nvme-buf o)))
             +sc-ok+))))

;; the NVM commands, by their opcode
(defcommands nvme-io
  :width 8 :state (nvme o) :answers u32
  :unknown ((setf (nvme-unknown o) (+ (nvme-unknown o) 1))
            (dev-refuse o +rf-io-op+ "nvme: NVM command " (hex insn 2) " is not described: Invalid Command Opcode")
            +sc-opcode+))
(definsn nvme-io flush "00000000" (ns-check o 1))
(definsn nvme-io write "00000001" (read-write o 1))
(definsn nvme-io read "00000010" (read-write o 0))
(definsn nvme-io write-zeroes "00001000" (write-zeroes o))
(define-commands nvme-io :run io-run)

(defun io-command (o)
  "the NVM command in CDW -> its status"
  (declare (type nvme o))
  (let ((opc (ldb (byte 8 0) (aref (nvme-cdw o) 0))))
    (declare (type u32 opc))
    (io-run o opc)))
