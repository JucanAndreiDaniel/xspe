;;;; target.lisp - generic SCSI target core and CDB command engine over dev.storage.blk.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [SPC3] / [SPC4] (T10 SCSI Primary Commands) and [SBC3] (T10 SCSI
;;;; Block Commands - 3):
;;;;   - 00h TEST UNIT READY
;;;;   - 03h REQUEST SENSE (18-byte fixed format 70h)
;;;;   - 08h READ(6), 28h READ(10), 88h READ(16)
;;;;   - 0Ah WRITE(6), 2Ah WRITE(10), 8Ah WRITE(16)
;;;;   - 12h INQUIRY (standard 36-byte + EVPD pages 00h, 80h, 83h)
;;;;   - 1Ah MODE SENSE(6), 5Ah MODE SENSE(10)
;;;;   - 1Bh START STOP UNIT, 1Eh PREVENT ALLOW MEDIUM REMOVAL
;;;;   - 25h READ CAPACITY(10), 9Eh/10h READ CAPACITY(16)
;;;;   - 35h SYNCHRONIZE CACHE(10), 91h SYNCHRONIZE CACHE(16)
;;;;   - A0h REPORT LUNS

(in-package :dev.storage.scsi)

;; SCSI status codes ([SPC4] 5.3.1)
(defconstant +scsi-good+ #x00)
(defconstant +scsi-check-cond+ #x02)
(defconstant +scsi-busy+ #x08)

;; SCSI bus phases (MSG/CD/IO bit encoding: bit 2=MSG, bit 1=C/D, bit 0=I/O)
(defconstant +scsi-phase-dout+ 0)
(defconstant +scsi-phase-din+ 1)
(defconstant +scsi-phase-cmd+ 2)
(defconstant +scsi-phase-stat+ 3)
(defconstant +scsi-phase-mout+ 6)
(defconstant +scsi-phase-min+ 7)

;; Transfer direction
(defconstant +scsi-dir-none+ 0)
(defconstant +scsi-dir-in+ 1)
(defconstant +scsi-dir-out+ 2)

;; Sense keys ([SPC4] 4.5.6)
(defconstant +scsi-sk-none+ #x00)
(defconstant +scsi-sk-not-ready+ #x02)
(defconstant +scsi-sk-illegal+ #x05)
(defconstant +scsi-sk-unit-attn+ #x06)
(defconstant +scsi-sk-data-prot+ #x07)

(defconstant +scsi-buf-size+ 4096)
(defconstant +rf-scsi-op+ 0)

(defstruct (scsi-target (:include dev))
  (medium (make-blk) :type blk)
  (present 0 :type u8)
  (pdt 0 :type u8)                          ; Peripheral Device Type: 0=disk, 5=CD-ROM
  (removable 0 :type u8)
  (wp 0 :type u8)
  (block-size 512 :type u32)
  (blocks 0 :type u64)
  ;; Status & sense
  (status 0 :type u8)
  (sense-key 0 :type u8)
  (asc 0 :type u8)
  (ascq 0 :type u8)
  ;; Active command transfer state
  (dir 0 :type u8)                          ; +scsi-dir-*+
  (is-block-io 0 :type u8)                  ; 1 when streaming directly over BLK sectors
  (lba 0 :type u64)
  (rem-blocks 0 :type u32)
  (xfer-len 0 :type u32)                    ; total bytes remaining to transfer
  (buf (make-array 4096 :element-type 'u8 :initial-element 0) :type (simple-array u8 (4096)))
  (buf-pos 0 :type u32)
  (buf-len 0 :type u32)
  (stage-ea 0 :type u32))

(defun scsi-ensure-stage (tgt)
  (declare (type scsi-target tgt))
  (when (= (scsi-target-stage-ea tgt) 0)
    (setf (scsi-target-stage-ea tgt) (stage-alloc +scsi-buf-size+)))
  (scsi-target-stage-ea tgt))

(defun scsi-target-reset (tgt)
  (declare (type scsi-target tgt))
  (dev-reset tgt)
  (setf (scsi-target-status tgt) +scsi-good+
        (scsi-target-sense-key tgt) +scsi-sk-none+
        (scsi-target-asc tgt) 0 (scsi-target-ascq tgt) 0
        (scsi-target-dir tgt) +scsi-dir-none+
        (scsi-target-is-block-io tgt) 0
        (scsi-target-lba tgt) 0 (scsi-target-rem-blocks tgt) 0
        (scsi-target-xfer-len tgt) 0 (scsi-target-buf-pos tgt) 0 (scsi-target-buf-len tgt) 0)
  nil)

(defun scsi-target-attach (tgt m block-size pdt)
  "Attach block medium M with BLOCK-SIZE (default medium's block size or 512, up to +SCSI-BUF-SIZE+) and PDT."
  (declare (type scsi-target tgt) (type blk m) (type u32 block-size pdt))
  (let* ((raw-bs (if (= block-size 0) (if (> (blk-bs m) 0) (blk-bs m) 512) block-size))
         (bs (min raw-bs +scsi-buf-size+)))
    (declare (type u32 raw-bs bs))
    (blk-share (scsi-target-medium tgt) m)
    (setf (scsi-target-present tgt) (if (blk-present-p m) 1 0)
          (scsi-target-block-size tgt) bs
          (scsi-target-blocks tgt) (floor (blk-bytes m) bs)
          (scsi-target-pdt tgt) (logand pdt #x1F)
          (scsi-target-wp tgt) (if (blk-writable-p m) 0 1)))
  nil)

(defun scsi-target-detach (tgt)
  (declare (type scsi-target tgt))
  (setf (scsi-target-present tgt) 0 (scsi-target-blocks tgt) 0)
  nil)

(defun scsi-set-sense (tgt sk asc ascq)
  (declare (type scsi-target tgt) (type u32 sk asc ascq))
  (setf (scsi-target-status tgt) +scsi-check-cond+
        (scsi-target-sense-key tgt) (logand sk #x0F)
        (scsi-target-asc tgt) (logand asc #xFF)
        (scsi-target-ascq tgt) (logand ascq #xFF)
        (scsi-target-dir tgt) +scsi-dir-none+
        (scsi-target-xfer-len tgt) 0)
  nil)

(defun scsi-ok-nodata (tgt)
  (declare (type scsi-target tgt))
  (setf (scsi-target-status tgt) +scsi-good+
        (scsi-target-dir tgt) +scsi-dir-none+
        (scsi-target-is-block-io tgt) 0
        (scsi-target-xfer-len tgt) 0)
  nil)

(defun scsi-buf-clear (tgt n)
  (declare (type scsi-target tgt) (type u32 n))
  (let ((lim (min n +scsi-buf-size+)))
    (declare (type u32 lim))
    (dotimes (i lim) (setf (aref (scsi-target-buf tgt) i) 0)))
  nil)

(defun scsi-put-be16 (tgt off v)
  (declare (type scsi-target tgt) (type u32 off v))
  (setf (aref (scsi-target-buf tgt) off) (ldb (byte 8 8) v)
        (aref (scsi-target-buf tgt) (+ off 1)) (ldb (byte 8 0) v))
  nil)

(defun scsi-put-be32 (tgt off v)
  (declare (type scsi-target tgt) (type u32 off v))
  (setf (aref (scsi-target-buf tgt) off) (ldb (byte 8 24) v)
        (aref (scsi-target-buf tgt) (+ off 1)) (ldb (byte 8 16) v)
        (aref (scsi-target-buf tgt) (+ off 2)) (ldb (byte 8 8) v)
        (aref (scsi-target-buf tgt) (+ off 3)) (ldb (byte 8 0) v))
  nil)

(defun scsi-put-be64 (tgt off v)
  (declare (type scsi-target tgt) (type u32 off) (type u64 v))
  (scsi-put-be32 tgt off (wrap 32 (ash v -32)))
  (scsi-put-be32 tgt (+ off 4) (wrap 32 v))
  nil)

(defun scsi-cdb-be16 (cdb off)
  (declare (type (simple-array u8 (16)) cdb) (type u32 off))
  (logior (ash (aref cdb off) 8) (aref cdb (+ off 1))))

(defun scsi-cdb-be32 (cdb off)
  (declare (type (simple-array u8 (16)) cdb) (type u32 off))
  (logior (ash (aref cdb off) 24) (ash (aref cdb (+ off 1)) 16)
          (ash (aref cdb (+ off 2)) 8) (aref cdb (+ off 3))))

(defun scsi-cdb-be64 (cdb off)
  (declare (type (simple-array u8 (16)) cdb) (type u32 off))
  (logior (wrap 64 (ash (scsi-cdb-be32 cdb off) 32)) (scsi-cdb-be32 cdb (+ off 4))))

(defun scsi-set-ascii (tgt off b0 b1 b2 b3 b4 b5 b6 b7)
  (declare (type scsi-target tgt) (type u32 off b0 b1 b2 b3 b4 b5 b6 b7))
  (setf (aref (scsi-target-buf tgt) off) b0
        (aref (scsi-target-buf tgt) (+ off 1)) b1
        (aref (scsi-target-buf tgt) (+ off 2)) b2
        (aref (scsi-target-buf tgt) (+ off 3)) b3
        (aref (scsi-target-buf tgt) (+ off 4)) b4
        (aref (scsi-target-buf tgt) (+ off 5)) b5
        (aref (scsi-target-buf tgt) (+ off 6)) b6
        (aref (scsi-target-buf tgt) (+ off 7)) b7)
  nil)

(defun scsi-prep-din (tgt len alloc-len)
  (declare (type scsi-target tgt) (type u32 len alloc-len))
  (let ((n (min len alloc-len)))
    (declare (type u32 n))
    (setf (scsi-target-status tgt) +scsi-good+
          (scsi-target-dir tgt) (if (> n 0) +scsi-dir-in+ +scsi-dir-none+)
          (scsi-target-is-block-io tgt) 0
          (scsi-target-buf-pos tgt) 0
          (scsi-target-buf-len tgt) n
          (scsi-target-xfer-len tgt) n))
  nil)

(defun scsi-load-cur-block (tgt)
  (declare (type scsi-target tgt))
  (let* ((m (scsi-target-medium tgt))
         (bs (min (scsi-target-block-size tgt) +scsi-buf-size+))
         (mbs (if (> (blk-bs m) 0) (blk-bs m) 512))
         (ea (scsi-ensure-stage tgt))
         (lba (scsi-target-lba tgt)))
    (declare (type u32 bs mbs ea) (type u64 lba))
    (cond ((= mbs bs)
           (blk-read m lba ea))
          ((and (> mbs 0) (= (mod bs mbs) 0))
           (let ((ratio (floor bs mbs)))
             (declare (type u32 ratio))
             (dotimes (s ratio)
               (blk-read m (+ (* lba ratio) s) (+ ea (* s mbs))))))
          (t
           (let ((byte-off (* lba bs)) (done 0))
             (declare (type u64 byte-off) (type u32 done))
             (loop while (< done bs) do
               (let* ((mb (floor (+ byte-off done) mbs))
                      (in-mb (wrap 32 (mod (+ byte-off done) mbs)))
                      (take (min (- bs done) (- mbs in-mb))))
                 (declare (type u64 mb) (type u32 in-mb take))
                 (blk-read m mb ea)
                 (dotimes (k take)
                   (setf (aref (scsi-target-buf tgt) (+ done k)) (mem-read 8 (+ ea in-mb k))))
                 (setq done (+ done take))))
             (setf (scsi-target-buf-pos tgt) 0 (scsi-target-buf-len tgt) bs)
             (return-from scsi-load-cur-block nil))))
    (dotimes (k bs) (setf (aref (scsi-target-buf tgt) k) (mem-read 8 (+ ea k))))
    (setf (scsi-target-buf-pos tgt) 0 (scsi-target-buf-len tgt) bs))
  nil)

(defun scsi-flush-cur-block (tgt)
  (declare (type scsi-target tgt))
  (let* ((m (scsi-target-medium tgt))
         (bs (min (scsi-target-block-size tgt) +scsi-buf-size+))
         (mbs (if (> (blk-bs m) 0) (blk-bs m) 512))
         (ea (scsi-ensure-stage tgt))
         (lba (scsi-target-lba tgt)))
    (declare (type u32 bs mbs ea) (type u64 lba))
    (cond ((= mbs bs)
           (dotimes (k bs) (mem-write 8 (+ ea k) (aref (scsi-target-buf tgt) k)))
           (blk-write m lba ea))
          ((and (> mbs 0) (= (mod bs mbs) 0))
           (let ((ratio (floor bs mbs)))
             (declare (type u32 ratio))
             (dotimes (k bs) (mem-write 8 (+ ea k) (aref (scsi-target-buf tgt) k)))
             (dotimes (s ratio)
               (blk-write m (+ (* lba ratio) s) (+ ea (* s mbs))))))
          (t
           (let ((byte-off (* lba bs)) (done 0))
             (declare (type u64 byte-off) (type u32 done))
             (loop while (< done bs) do
               (let* ((mb (floor (+ byte-off done) mbs))
                      (in-mb (wrap 32 (mod (+ byte-off done) mbs)))
                      (take (min (- bs done) (- mbs in-mb))))
                 (declare (type u64 mb) (type u32 in-mb take))
                 (blk-read m mb ea)
                 (dotimes (k take)
                   (mem-write 8 (+ ea in-mb k) (aref (scsi-target-buf tgt) (+ done k))))
                 (blk-write m mb ea)
                 (setq done (+ done take))))))))
  nil)

(defun scsi-start-rw (tgt lba count is-write)
  (declare (type scsi-target tgt) (type u64 lba) (type u32 count is-write))
  (let ((bs (min (scsi-target-block-size tgt) +scsi-buf-size+)))
    (declare (type u32 bs))
    (cond ((= (scsi-target-present tgt) 0)
           (scsi-set-sense tgt +scsi-sk-not-ready+ #x3A #x00)) ; Medium not present
          ((and (= is-write 1) (or (/= (scsi-target-wp tgt) 0) (not (blk-writable-p (scsi-target-medium tgt)))))
           (scsi-set-sense tgt +scsi-sk-data-prot+ #x27 #x00)) ; Write protected
          ((= count 0) (scsi-ok-nodata tgt))
          ((or (> count 65535) (> (+ lba count) (scsi-target-blocks tgt)))
           (scsi-set-sense tgt +scsi-sk-illegal+ #x21 #x00))   ; LBA out of range
          (t
           (setf (scsi-target-status tgt) +scsi-good+
                 (scsi-target-dir tgt) (if (= is-write 1) +scsi-dir-out+ +scsi-dir-in+)
                 (scsi-target-is-block-io tgt) 1
                 (scsi-target-lba tgt) lba
                 (scsi-target-rem-blocks tgt) count
                 (scsi-target-xfer-len tgt) (* count bs)
                 (scsi-target-buf-pos tgt) 0
                 (scsi-target-buf-len tgt) bs)
           (if (= is-write 0)
               (scsi-load-cur-block tgt)
               (scsi-buf-clear tgt bs)))))
  nil)

(defun scsi-do-inquiry (tgt cdb)
  (declare (type scsi-target tgt) (type (simple-array u8 (16)) cdb))
  (let ((evpd (logand (aref cdb 1) 1))
        (page (aref cdb 2))
        (alloc (scsi-cdb-be16 cdb 3)))
    (declare (type u32 evpd page alloc))
    (cond ((= evpd 1)
           (scsi-buf-clear tgt 36)
           (cond ((= page #x00)                             ; Supported VPD pages
                  (setf (aref (scsi-target-buf tgt) 0) (scsi-target-pdt tgt)
                        (aref (scsi-target-buf tgt) 1) #x00
                        (aref (scsi-target-buf tgt) 3) 3
                        (aref (scsi-target-buf tgt) 4) #x00
                        (aref (scsi-target-buf tgt) 5) #x80
                        (aref (scsi-target-buf tgt) 6) #x83)
                  (scsi-prep-din tgt 7 alloc))
                 ((= page #x80)                             ; Unit serial number
                  (setf (aref (scsi-target-buf tgt) 0) (scsi-target-pdt tgt)
                        (aref (scsi-target-buf tgt) 1) #x80
                        (aref (scsi-target-buf tgt) 3) 8)
                  (scsi-set-ascii tgt 4 88 83 80 69 48 48 48 49) ; "XSPE0001"
                  (scsi-prep-din tgt 12 alloc))
                 ((= page #x83)                             ; Device Identification
                  (setf (aref (scsi-target-buf tgt) 0) (scsi-target-pdt tgt)
                        (aref (scsi-target-buf tgt) 1) #x83
                        (aref (scsi-target-buf tgt) 3) 12
                        (aref (scsi-target-buf tgt) 4) #x02 ; ASCII
                        (aref (scsi-target-buf tgt) 5) #x01 ; T10 Vendor ID
                        (aref (scsi-target-buf tgt) 7) 8)
                  (scsi-set-ascii tgt 8 88 83 80 69 68 73 83 75) ; "XSPEDISK"
                  (scsi-prep-din tgt 16 alloc))
                 (t (scsi-set-sense tgt +scsi-sk-illegal+ #x24 #x00))))
          (t
           (scsi-buf-clear tgt 36)
           (setf (aref (scsi-target-buf tgt) 0) (scsi-target-pdt tgt)
                 (aref (scsi-target-buf tgt) 1) (ash (scsi-target-removable tgt) 7)
                 (aref (scsi-target-buf tgt) 2) #x05        ; SPC-3
                 (aref (scsi-target-buf tgt) 3) #x02        ; response data format 2
                 (aref (scsi-target-buf tgt) 4) 31          ; additional length
                 (aref (scsi-target-buf tgt) 7) #x02)       ; CmdQue
           (scsi-set-ascii tgt 8 88 83 80 69 32 32 32 32)   ; "XSPE    "
           (scsi-set-ascii tgt 16 83 67 83 73 32 68 73 83)  ; "SCSI DIS"
           (scsi-set-ascii tgt 24 75 32 32 32 32 32 32 32)  ; "K       "
           (setf (aref (scsi-target-buf tgt) 32) 49 (aref (scsi-target-buf tgt) 33) 46
                 (aref (scsi-target-buf tgt) 34) 48 (aref (scsi-target-buf tgt) 35) 32) ; "1.0 "
           (scsi-prep-din tgt 36 alloc))))
  nil)

(defun scsi-do-mode-sense (tgt cdb is-10)
  (declare (type scsi-target tgt) (type (simple-array u8 (16)) cdb) (type u32 is-10))
  (let ((page (logand (aref cdb 2) #x3F))
        (alloc (if (= is-10 1) (scsi-cdb-be16 cdb 7) (aref cdb 4)))
        (hdr-len (if (= is-10 1) 8 4))
        (pos 0))
    (declare (type u32 page alloc hdr-len pos))
    (scsi-buf-clear tgt 64)
    (setq pos hdr-len)
    ;; Caching Mode Page (08h, 20 bytes) if page 08h or 3Fh (all pages)
    (when (or (= page #x08) (= page #x3F))
      (setf (aref (scsi-target-buf tgt) pos) #x08
            (aref (scsi-target-buf tgt) (+ pos 1)) #x12
            (aref (scsi-target-buf tgt) (+ pos 2)) #x04)    ; WCE=1
      (setq pos (+ pos 20)))
    ;; Write mode parameter header
    (if (= is-10 1)
        (progn
          (scsi-put-be16 tgt 0 (- pos 2))
          (setf (aref (scsi-target-buf tgt) 3) (if (/= (scsi-target-wp tgt) 0) #x80 0)))
        (progn
          (setf (aref (scsi-target-buf tgt) 0) (logand (- pos 1) #xFF)
                (aref (scsi-target-buf tgt) 2) (if (/= (scsi-target-wp tgt) 0) #x80 0))))
    (scsi-prep-din tgt pos alloc))
  nil)

(defun scsi-exec-cdb (tgt cdb cdb-len)
  "Execute SCSI CDB of length CDB-LEN on target TGT. Updates status, dir, xfer-len."
  (declare (type scsi-target tgt) (type (simple-array u8 (16)) cdb) (type u32 cdb-len) (ignore cdb-len))
  (let ((op (aref cdb 0)))
    (declare (type u32 op))
    (case op
      (#x00                                                 ; TEST UNIT READY
       (if (= (scsi-target-present tgt) 1)
           (scsi-ok-nodata tgt)
           (scsi-set-sense tgt +scsi-sk-not-ready+ #x3A #x00)))
      (#x03                                                 ; REQUEST SENSE
       (scsi-buf-clear tgt 18)
       (setf (aref (scsi-target-buf tgt) 0) #x70            ; current fixed-format sense
             (aref (scsi-target-buf tgt) 2) (scsi-target-sense-key tgt)
             (aref (scsi-target-buf tgt) 7) 10
             (aref (scsi-target-buf tgt) 12) (scsi-target-asc tgt)
             (aref (scsi-target-buf tgt) 13) (scsi-target-ascq tgt)
             (scsi-target-sense-key tgt) +scsi-sk-none+
             (scsi-target-asc tgt) 0 (scsi-target-ascq tgt) 0)
       (scsi-prep-din tgt 18 (aref cdb 4)))
      (#x12 (scsi-do-inquiry tgt cdb))                      ; INQUIRY
      (#x1A (scsi-do-mode-sense tgt cdb 0))                 ; MODE SENSE(6)
      (#x5A (scsi-do-mode-sense tgt cdb 1))                 ; MODE SENSE(10)
      (#x25                                                 ; READ CAPACITY(10)
       (if (= (scsi-target-present tgt) 0)
           (scsi-set-sense tgt +scsi-sk-not-ready+ #x3A #x00)
           (let ((last-lba (if (> (scsi-target-blocks tgt) 0)
                               (min #xFFFFFFFF (- (scsi-target-blocks tgt) 1))
                               0)))
             (declare (type u64 last-lba))
             (scsi-buf-clear tgt 8)
             (scsi-put-be32 tgt 0 (wrap 32 last-lba))
             (scsi-put-be32 tgt 4 (scsi-target-block-size tgt))
             (scsi-prep-din tgt 8 8))))
      (#x9E                                                 ; SERVICE ACTION IN(16)
       (if (= (logand (aref cdb 1) #x1F) #x10)              ; READ CAPACITY(16)
           (if (= (scsi-target-present tgt) 0)
               (scsi-set-sense tgt +scsi-sk-not-ready+ #x3A #x00)
               (let ((last-lba (if (> (scsi-target-blocks tgt) 0) (- (scsi-target-blocks tgt) 1) 0)))
                 (declare (type u64 last-lba))
                 (scsi-buf-clear tgt 32)
                 (scsi-put-be64 tgt 0 last-lba)
                 (scsi-put-be32 tgt 8 (scsi-target-block-size tgt))
                 (scsi-prep-din tgt 32 (scsi-cdb-be32 cdb 10))))
           (scsi-set-sense tgt +scsi-sk-illegal+ #x24 #x00)))
      (#x08                                                 ; READ(6)
       (let ((lba (logior (ash (logand (aref cdb 1) #x1F) 16) (ash (aref cdb 2) 8) (aref cdb 3)))
             (cnt (if (= (aref cdb 4) 0) 256 (aref cdb 4))))
         (declare (type u32 lba cnt))
         (scsi-start-rw tgt lba cnt 0)))
      (#x28                                                 ; READ(10)
       (scsi-start-rw tgt (scsi-cdb-be32 cdb 2) (scsi-cdb-be16 cdb 7) 0))
      (#x88                                                 ; READ(16)
       (scsi-start-rw tgt (scsi-cdb-be64 cdb 2) (scsi-cdb-be32 cdb 10) 0))
      (#x0A                                                 ; WRITE(6)
       (let ((lba (logior (ash (logand (aref cdb 1) #x1F) 16) (ash (aref cdb 2) 8) (aref cdb 3)))
             (cnt (if (= (aref cdb 4) 0) 256 (aref cdb 4))))
         (declare (type u32 lba cnt))
         (scsi-start-rw tgt lba cnt 1)))
      (#x2A                                                 ; WRITE(10)
       (scsi-start-rw tgt (scsi-cdb-be32 cdb 2) (scsi-cdb-be16 cdb 7) 1))
      (#x8A                                                 ; WRITE(16)
       (scsi-start-rw tgt (scsi-cdb-be64 cdb 2) (scsi-cdb-be32 cdb 10) 1))
      ((#x35 #x91 #x1B #x1E)                                ; SYNCHRONIZE CACHE(10/16), START STOP, PREVENT REMOVAL
       (scsi-ok-nodata tgt))
      (#xA0                                                 ; REPORT LUNS
       (scsi-buf-clear tgt 16)
       (scsi-put-be32 tgt 0 8)                              ; 1 LUN (LUN 0) = 8 bytes
       (scsi-prep-din tgt 16 (scsi-cdb-be32 cdb 6)))
      (t
       (dev-refuse tgt +rf-scsi-op+ "scsi: unsupported CDB opcode " (hex op 2))
       (scsi-set-sense tgt +scsi-sk-illegal+ #x20 #x00))))
  nil)

(defun scsi-read-byte (tgt)
  "Read next DATA-IN byte from target TGT."
  (declare (type scsi-target tgt))
  (if (or (/= (scsi-target-dir tgt) +scsi-dir-in+) (= (scsi-target-xfer-len tgt) 0))
      0
      (let* ((pos (scsi-target-buf-pos tgt))
             (b (if (< pos +scsi-buf-size+) (aref (scsi-target-buf tgt) pos) 0)))
        (declare (type u32 pos) (type u8 b))
        (setf (scsi-target-buf-pos tgt) (+ pos 1)
              (scsi-target-xfer-len tgt) (- (scsi-target-xfer-len tgt) 1))
        (when (and (= (scsi-target-is-block-io tgt) 1)
                   (>= (scsi-target-buf-pos tgt) (scsi-target-buf-len tgt))
                   (> (scsi-target-rem-blocks tgt) 1))
          (setf (scsi-target-lba tgt) (+ (scsi-target-lba tgt) 1)
                (scsi-target-rem-blocks tgt) (- (scsi-target-rem-blocks tgt) 1))
          (scsi-load-cur-block tgt))
        (when (= (scsi-target-xfer-len tgt) 0)
          (setf (scsi-target-dir tgt) +scsi-dir-none+))
        b)))

(defun scsi-write-byte (tgt v)
  "Write next DATA-OUT byte V to target TGT."
  (declare (type scsi-target tgt) (type u32 v))
  (when (and (= (scsi-target-dir tgt) +scsi-dir-out+) (> (scsi-target-xfer-len tgt) 0))
    (let ((pos (scsi-target-buf-pos tgt)))
      (declare (type u32 pos))
      (when (< pos +scsi-buf-size+)
        (setf (aref (scsi-target-buf tgt) pos) (logand v #xFF)))
      (setf (scsi-target-buf-pos tgt) (+ pos 1)
            (scsi-target-xfer-len tgt) (- (scsi-target-xfer-len tgt) 1)))
    (when (and (= (scsi-target-is-block-io tgt) 1)
               (>= (scsi-target-buf-pos tgt) (scsi-target-buf-len tgt)))
      (scsi-flush-cur-block tgt)
      (setf (scsi-target-buf-pos tgt) 0
            (scsi-target-lba tgt) (+ (scsi-target-lba tgt) 1)
            (scsi-target-rem-blocks tgt) (if (> (scsi-target-rem-blocks tgt) 0)
                                             (- (scsi-target-rem-blocks tgt) 1) 0)))
    (when (= (scsi-target-xfer-len tgt) 0)
      (setf (scsi-target-dir tgt) +scsi-dir-none+)))
  nil)

(defun scsi-complete-write (tgt)
  "Commit any trailing block only once the DATA-OUT transfer has received all expected bytes."
  (declare (type scsi-target tgt))
  (when (and (= (scsi-target-is-block-io tgt) 1) (= (scsi-target-xfer-len tgt) 0))
    (when (> (scsi-target-buf-pos tgt) 0)
      (let ((pos (scsi-target-buf-pos tgt))
            (lim (min (scsi-target-buf-len tgt) +scsi-buf-size+)))
        (declare (type u32 pos lim))
        (loop while (< pos lim) do
          (setf (aref (scsi-target-buf tgt) pos) 0
                pos (+ pos 1))))
      (scsi-flush-cur-block tgt)
      (setf (scsi-target-buf-pos tgt) 0))
    (setf (scsi-target-dir tgt) +scsi-dir-none+))
  nil)
