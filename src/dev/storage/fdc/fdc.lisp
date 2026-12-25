;;;; fdc.lisp - Intel 82077AA / NEC uPD765 floppy disk controller: registers, FIFO, and command FSM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [82077AA] (Intel 82077AA CHMOS Single-Chip Floppy Disk Controller
;;;; Datasheet, order 290166):
;;;;
;;;;   0  SRA  (RO) Status Register A (PS/2 / Model 30)
;;;;   1  SRB  (RO) Status Register B
;;;;   2  DOR  (RW) Digital Output Register (DRV_SEL 1:0, nRESET 2, DMA_GATE 3, MOT_EN 7:4)
;;;;   3  TDR  (RW) Tape Drive Register (bits 1:0)
;;;;   4  MSR  (RO) Main Status Register (RQM 7, DIO 6, NON_DMA 5, CMD_BSY 4, DRV3..0_BSY 3:0)
;;;;   4  DSR  (WO) Data Rate Select Register (SW_RESET 7, POWER_DOWN 6, PRECOMP 4:2, DRATE 1:0)
;;;;   5  FIFO (RW) Data / 16-byte FIFO (command parameters, PIO execution data, result bytes)
;;;;   7  DIR  (RO) Digital Input Register (DSKCHG bit 7)
;;;;   7  CCR  (WO) Configuration Control Register (DRATE 1:0)
;;;;
;;;; Command state machine ([82077AA] Section 5.0):
;;;;   - Command phase: RQM=1, DIO=0; host writes opcode and parameter bytes.
;;;;   - Execution phase: read/write/format transfers sectors over DEV.STORAGE.BLK
;;;;     either via PIO (NON_DMA=1, FIFO reads/writes) or DMA (FDC-DMA-READ /
;;;;     FDC-DMA-WRITE, ended by FDC-TC or EOT).
;;;;   - Result phase: RQM=1, DIO=1; host reads result bytes (ST0..ST2, C, H, R, N).
;;;;
;;;; Commands described: Read Data (06h), Read Deleted Data (0Ch), Write Data
;;;; (05h), Write Deleted Data (09h), Read Track (02h), Read ID (0Ah), Format
;;;; Track (0Dh), Seek (0Fh), Relative Seek (8Fh/CFh), Recalibrate (07h),
;;;; Sense Interrupt Status (08h), Sense Drive Status (04h), Specify (03h),
;;;; Configure (13h), Version (10h -> 90h), Dumpreg (0Eh), Perpendicular Mode
;;;; (12h), Lock (14h/94h), Verify (16h), PartID (18h -> 41h).

(in-package :dev.storage.fdc)

(defconstant +fdc-drives+ 4)

;; FSM phases
(defconstant +fdc-phase-cmd+ 0)
(defconstant +fdc-phase-exec+ 1)
(defconstant +fdc-phase-res+ 2)

;; MSR bits ([82077AA] 3.1.4)
(defconstant +msr-rqm+ #x80)
(defconstant +msr-dio+ #x40)
(defconstant +msr-nondma+ #x20)
(defconstant +msr-cmdbsy+ #x10)

;; Command opcodes (low 5 bits, [82077AA] Table 5-1)
(defconstant +cmd-read-trk+ #x02)
(defconstant +cmd-specify+ #x03)
(defconstant +cmd-sense-drv+ #x04)
(defconstant +cmd-write-data+ #x05)
(defconstant +cmd-read-data+ #x06)
(defconstant +cmd-recal+ #x07)
(defconstant +cmd-sense-int+ #x08)
(defconstant +cmd-write-del+ #x09)
(defconstant +cmd-read-id+ #x0A)
(defconstant +cmd-read-del+ #x0C)
(defconstant +cmd-format-trk+ #x0D)
(defconstant +cmd-dumpreg+ #x0E)
(defconstant +cmd-seek+ #x0F)
(defconstant +cmd-version+ #x10)
(defconstant +cmd-perp+ #x12)
(defconstant +cmd-configure+ #x13)
(defconstant +cmd-lock+ #x14)
(defconstant +cmd-verify+ #x16)
(defconstant +cmd-partid+ #x18)

;; Refusal bits
(defconstant +rf-cmd+ 0)
(defconstant +rf-media+ 1)

(defmacro fdc-arr (type n init)
  `(make-array ,n :element-type ',type :initial-element ,init))

(defstruct (fdc (:include dev))
  ;; Declared register backing slots
  (dor 0 :type u8)
  (tdr 0 :type u8)
  (drate 0 :type u8)
  (precomp 0 :type u8)
  ;; Drive media and geometry (4 drives; default 1.44 MiB 80/2/18/512)
  (blk0 (make-blk) :type blk)
  (blk1 (make-blk) :type blk)
  (blk2 (make-blk) :type blk)
  (blk3 (make-blk) :type blk)
  (present (fdc-arr u8 4 0) :type (simple-array u8 (4)))
  (wp (fdc-arr u8 4 0) :type (simple-array u8 (4)))
  (dskchg (fdc-arr u8 4 0) :type (simple-array u8 (4)))
  (cyls (fdc-arr u32 4 80) :type (simple-array u32 (4)))
  (heads (fdc-arr u32 4 2) :type (simple-array u32 (4)))
  (spt (fdc-arr u32 4 18) :type (simple-array u32 (4)))
  (pcn (fdc-arr u8 4 0) :type (simple-array u8 (4)))        ; present cylinder number
  ;; Specify / Configure / Lock / Perpendicular state
  (srt-hut 0 :type u8)                                      ; step rate / head unload
  (hlt-nd 0 :type u8)                                       ; head load / bit 0 = NON_DMA
  (config #x20 :type u8)                                    ; EFIFO=1, POLL=0, EIS=0, FIFOTHR=0
  (pretrk 0 :type u8)
  (perp 0 :type u8)
  (lock 0 :type u8)
  ;; Interrupt & status registers
  (st0 0 :type u8)
  (st1 0 :type u8)
  (st2 0 :type u8)
  (st3 0 :type u8)
  (int-pending 0 :type u8)
  (reset-sense 0 :type u8)                                  ; 4..1: pending reset sense-int count
  (seek-busy 0 :type u8)                                    ; MSR bits 3:0
  ;; Command / Result / Sector FIFO state
  (phase 0 :type u8)                                        ; +fdc-phase-*+
  (cmd-buf (fdc-arr u8 16 0) :type (simple-array u8 (16)))
  (cmd-len 0 :type u32)
  (cmd-want 0 :type u32)
  (res-buf (fdc-arr u8 16 0) :type (simple-array u8 (16)))
  (res-pos 0 :type u32)
  (res-len 0 :type u32)
  ;; Active execution transfer state
  (cur-op 0 :type u8)                                       ; low 5 bits of command
  (cur-mt 0 :type u8)                                       ; multi-track bit 7
  (cur-drv 0 :type u8)
  (cur-c 0 :type u8)
  (cur-h 0 :type u8)
  (cur-r 0 :type u8)
  (cur-n 0 :type u8)
  (cur-eot 0 :type u8)
  (cur-dir 0 :type u8)                                      ; 0=host->fdc (write), 1=fdc->host (read)
  (sec-buf (fdc-arr u8 512 0) :type (simple-array u8 (512)))
  (sec-pos 0 :type u32)
  (sec-len 0 :type u32)
  (fmt-rem 0 :type u32)                                     ; sectors left in Format Track
  (fmt-fill #xF6 :type u8)
  (fmt-idx 0 :type u32)                                     ; byte index 0..3 within format ID tuple
  (stage-ea 0 :type u32))                                   ; 512-byte flat staging buffer for blk I/O

(defun fdc-drive-blk (f drv)
  (declare (type fdc f) (type u32 drv))
  (case (logand drv 3)
    (0 (fdc-blk0 f))
    (1 (fdc-blk1 f))
    (2 (fdc-blk2 f))
    (t (fdc-blk3 f))))

(defun fdc-update-irq (f)
  (declare (type fdc f))
  (setf (dev-irq f) (if (and (/= (fdc-int-pending f) 0) (logbitp 3 (fdc-dor f))) 1 0))
  nil)

(defun fdc-raise-irq (f)
  (declare (type fdc f))
  (setf (fdc-int-pending f) 1)
  (fdc-update-irq f)
  nil)

(defun fdc-clear-irq (f)
  (declare (type fdc f))
  (setf (fdc-int-pending f) 0)
  (fdc-update-irq f)
  nil)

(defun fdc-nondma-p (f)
  (declare (type fdc f))
  (logbitp 0 (fdc-hlt-nd f)))

(defun fdc-ensure-stage (f)
  (declare (type fdc f))
  (when (= (fdc-stage-ea f) 0)
    (setf (fdc-stage-ea f) (stage-alloc 512)))
  (fdc-stage-ea f))

(defun fdc-attach (f drv m cyls heads spt)
  "Attach block medium M to drive DRV (0..3) with CHS geometry."
  (declare (type fdc f) (type blk m) (type u32 drv cyls heads spt))
  (let ((d (logand drv 3)))
    (declare (type u32 d))
    (blk-share (fdc-drive-blk f d) m)
    (setf (aref (fdc-present f) d) (if (blk-present-p m) 1 0)
          (aref (fdc-cyls f) d) (max 1 cyls)
          (aref (fdc-heads f) d) (max 1 heads)
          (aref (fdc-spt f) d) (max 1 spt)
          (aref (fdc-dskchg f) d) 1))
  nil)

(defun fdc-detach (f drv)
  "Eject media from drive DRV (0..3)."
  (declare (type fdc f) (type u32 drv))
  (let ((d (logand drv 3)))
    (declare (type u32 d))
    (setf (aref (fdc-present f) d) 0 (aref (fdc-dskchg f) d) 1))
  nil)

(defun fdc-set-geom (f drv cyls heads spt)
  (declare (type fdc f) (type u32 drv cyls heads spt))
  (let ((d (logand drv 3)))
    (declare (type u32 d))
    (setf (aref (fdc-cyls f) d) (max 1 cyls)
          (aref (fdc-heads f) d) (max 1 heads)
          (aref (fdc-spt f) d) (max 1 spt)))
  nil)

(defun fdc-set-wp (f drv wp)
  (declare (type fdc f) (type u32 drv wp))
  (setf (aref (fdc-wp f) (logand drv 3)) (if (/= wp 0) 1 0))
  nil)

(defun fdc-chs-lba (f drv c h r)
  "Convert CHS (R is 1-based) to 512-byte LBA, or #xFFFFFFFF if out of bounds."
  (declare (type fdc f) (type u32 drv c h r))
  (let* ((d (logand drv 3))
         (cyls (aref (fdc-cyls f) d))
         (heads (aref (fdc-heads f) d))
         (spt (aref (fdc-spt f) d)))
    (declare (type u32 d cyls heads spt))
    (if (or (= (aref (fdc-present f) d) 0) (= r 0) (> r spt) (>= h heads) (>= c cyls))
        #xFFFFFFFF
        (+ (* (+ (* c heads) h) spt) (- r 1)))))

(defun fdc-load-sector (f)
  "Load current CHS sector from BLK into SEC-BUF -> 1 on success, 0 on error."
  (declare (type fdc f))
  (let* ((d (fdc-cur-drv f))
         (lba (fdc-chs-lba f d (fdc-cur-c f) (fdc-cur-h f) (fdc-cur-r f))))
    (declare (type u32 d lba))
    (if (= lba #xFFFFFFFF)
        (progn
          (setf (fdc-st0 f) (logior #x40 (ash (fdc-cur-h f) 2) d)
                (fdc-st1 f) #x04                                    ; No Data
                (fdc-st2 f) 0)
          0)
        (let ((ea (fdc-ensure-stage f)))
          (declare (type u32 ea))
          (blk-read (fdc-drive-blk f d) lba ea)
          (dotimes (k 512) (setf (aref (fdc-sec-buf f) k) (mem-read 8 (+ ea k))))
          (setf (fdc-sec-pos f) 0 (fdc-sec-len f) 512)
          1))))

(defun fdc-store-sector (f)
  "Write SEC-BUF to current CHS sector on BLK -> 1 on success, 0 on error."
  (declare (type fdc f))
  (let* ((d (fdc-cur-drv f))
         (m (fdc-drive-blk f d))
         (lba (fdc-chs-lba f d (fdc-cur-c f) (fdc-cur-h f) (fdc-cur-r f))))
    (declare (type u32 d lba))
    (cond ((or (/= (aref (fdc-wp f) d) 0) (not (blk-writable-p m)))
           (setf (fdc-st0 f) (logior #x40 (ash (fdc-cur-h f) 2) d)
                 (fdc-st1 f) #x02                                   ; Not Writable
                 (fdc-st2 f) 0)
           0)
          ((= lba #xFFFFFFFF)
           (setf (fdc-st0 f) (logior #x40 (ash (fdc-cur-h f) 2) d)
                 (fdc-st1 f) #x04
                 (fdc-st2 f) 0)
           0)
          (t
           (let ((ea (fdc-ensure-stage f)))
             (declare (type u32 ea))
             (dotimes (k 512) (mem-write 8 (+ ea k) (aref (fdc-sec-buf f) k)))
             (blk-write m lba ea)
             1)))))

(defun fdc-set-res (f n b0 b1 b2 b3 b4 b5 b6)
  (declare (type fdc f) (type u32 n b0 b1 b2 b3 b4 b5 b6))
  (setf (aref (fdc-res-buf f) 0) (logand b0 #xFF)
        (aref (fdc-res-buf f) 1) (logand b1 #xFF)
        (aref (fdc-res-buf f) 2) (logand b2 #xFF)
        (aref (fdc-res-buf f) 3) (logand b3 #xFF)
        (aref (fdc-res-buf f) 4) (logand b4 #xFF)
        (aref (fdc-res-buf f) 5) (logand b5 #xFF)
        (aref (fdc-res-buf f) 6) (logand b6 #xFF)
        (fdc-res-pos f) 0
        (fdc-res-len f) n
        (fdc-phase f) +fdc-phase-res+)
  nil)

(defun fdc-finish-rw (f raise-irq)
  "Enter 7-byte result phase for read/write/format/read-id commands."
  (declare (type fdc f) (type u32 raise-irq))
  (fdc-set-res f 7 (fdc-st0 f) (fdc-st1 f) (fdc-st2 f)
               (fdc-cur-c f) (fdc-cur-h f) (fdc-cur-r f) (fdc-cur-n f))
  (when (/= raise-irq 0) (fdc-raise-irq f))
  nil)

(defun fdc-advance-sector (f)
  "Advance CHS after completing a sector -> 1 to continue, 0 if EOT reached."
  (declare (type fdc f))
  (let ((d (fdc-cur-drv f)) (r (fdc-cur-r f)) (h (fdc-cur-h f)) (c (fdc-cur-c f)))
    (declare (type u32 d r h c))
    (cond ((< r (fdc-cur-eot f))
           (setf (fdc-cur-r f) (wrap 8 (+ r 1)))
           1)
          ((and (/= (fdc-cur-mt f) 0) (= h 0) (> (aref (fdc-heads f) d) 1))
           (setf (fdc-cur-h f) 1 (fdc-cur-r f) 1)
           1)
          (t
           (setf (fdc-cur-r f) 1
                 (fdc-cur-h f) (if (/= (fdc-cur-mt f) 0) 0 h)
                 (fdc-cur-c f) (wrap 8 (+ c 1))
                 (aref (fdc-pcn f) d) (fdc-cur-c f)
                 (fdc-st0 f) (logior (ash (fdc-cur-h f) 2) d)
                 (fdc-st1 f) #x80                                   ; End of Cylinder
                 (fdc-st2 f) 0)
           0))))

(defun fdc-tc (f)
  "Assert Terminal Count (TC) during execution phase."
  (declare (type fdc f))
  (when (= (fdc-phase f) +fdc-phase-exec+)
    (when (and (= (fdc-cur-dir f) 0) (> (fdc-sec-pos f) 0)
               (or (= (fdc-cur-op f) +cmd-write-data+) (= (fdc-cur-op f) +cmd-write-del+)))
      ;; [82077AA] 5.1.2: zero-pad remainder of sector when TC ends a write mid-sector
      (let ((pos (fdc-sec-pos f)))
        (declare (type u32 pos))
        (loop while (< pos 512) do
          (setf (aref (fdc-sec-buf f) pos) 0
                pos (+ pos 1))))
      (fdc-store-sector f))
    (setf (fdc-st0 f) (logior (ash (fdc-cur-h f) 2) (fdc-cur-drv f))
          (fdc-st1 f) 0
          (fdc-st2 f) 0)
    (fdc-finish-rw f 1))
  nil)

(defun fdc-dma-req-p (f)
  "1 when FDC is in execution phase with DMA enabled."
  (declare (type fdc f))
  (if (and (= (fdc-phase f) +fdc-phase-exec+) (not (fdc-nondma-p f)) (logbitp 3 (fdc-dor f))) 1 0))

(defun fdc-exec-read-byte (f)
  "Deliver one byte from FDC to host (read execution phase)."
  (declare (type fdc f))
  (let ((b (aref (fdc-sec-buf f) (logand (fdc-sec-pos f) 511))))
    (declare (type u8 b))
    (setf (fdc-sec-pos f) (+ (fdc-sec-pos f) 1))
    (when (>= (fdc-sec-pos f) (fdc-sec-len f))
      (if (= (fdc-advance-sector f) 1)
          (when (= (fdc-load-sector f) 0) (fdc-finish-rw f 1))
          (fdc-finish-rw f 1)))
    b))

(defun fdc-exec-write-byte (f v)
  "Accept one byte from host to FDC (write or format execution phase)."
  (declare (type fdc f) (type u32 v))
  (let ((b (logand v #xFF)))
    (declare (type u8 b))
    (cond ((= (fdc-cur-op f) +cmd-format-trk+)
           (let ((idx (fdc-fmt-idx f)))
             (declare (type u32 idx))
             (case idx
               (0 (setf (fdc-cur-c f) b))
               (1 (setf (fdc-cur-h f) (logand b 1)))
               (2 (setf (fdc-cur-r f) b))
               (t (setf (fdc-cur-n f) b)))
             (setf (fdc-fmt-idx f) (+ idx 1))
             (when (>= (fdc-fmt-idx f) 4)
               (setf (fdc-fmt-idx f) 0)
               (dotimes (k 512) (setf (aref (fdc-sec-buf f) k) (fdc-fmt-fill f)))
               (if (= (fdc-store-sector f) 0)
                   (fdc-finish-rw f 1)
                   (progn
                     (setf (fdc-fmt-rem f) (- (fdc-fmt-rem f) 1))
                     (when (= (fdc-fmt-rem f) 0)
                       (setf (fdc-st0 f) (logior (ash (fdc-cur-h f) 2) (fdc-cur-drv f))
                             (fdc-st1 f) 0 (fdc-st2 f) 0)
                       (fdc-finish-rw f 1)))))))
          (t
           (setf (aref (fdc-sec-buf f) (logand (fdc-sec-pos f) 511)) b
                 (fdc-sec-pos f) (+ (fdc-sec-pos f) 1))
           (when (>= (fdc-sec-pos f) (fdc-sec-len f))
             (if (= (fdc-store-sector f) 0)
                 (fdc-finish-rw f 1)
                 (progn
                   (setf (fdc-sec-pos f) 0)
                   (when (= (fdc-advance-sector f) 0)
                     (fdc-finish-rw f 1))))))))
  nil)

(defun fdc-dma-read (f)
  "DMA read one byte from FDC (during disk read)."
  (declare (type fdc f))
  (if (and (= (fdc-phase f) +fdc-phase-exec+) (= (fdc-cur-dir f) 1))
      (fdc-exec-read-byte f)
      #xFF))

(defun fdc-dma-write (f v)
  "DMA write one byte to FDC (during disk write or format)."
  (declare (type fdc f) (type u32 v))
  (when (and (= (fdc-phase f) +fdc-phase-exec+) (= (fdc-cur-dir f) 0))
    (fdc-exec-write-byte f v))
  nil)

;;; ---- Command decoding and execution -------------------------------------------------------

(defun fdc-cmd-params (op)
  "Total command phase byte length (including opcode byte) per [82077AA] Table 5-1."
  (declare (type u32 op))
  (case (logand op #x1F)
    ((#x02 #x05 #x06 #x09 #x0C #x16) 9)                     ; Read/Write/Verify
    (#x03 3)                                                ; Specify
    (#x04 2)                                                ; Sense Drive Status
    (#x07 2)                                                ; Recalibrate
    (#x08 1)                                                ; Sense Interrupt Status
    (#x0A 2)                                                ; Read ID
    (#x0D 6)                                                ; Format Track
    (#x0E 1)                                                ; Dumpreg
    (#x0F 3)                                                ; Seek / Relative Seek
    (#x10 1)                                                ; Version
    (#x12 2)                                                ; Perpendicular Mode
    (#x13 4)                                                ; Configure
    (#x14 1)                                                ; Lock / Unlock
    (#x18 1)                                                ; PartID
    (t 1)))                                                 ; Invalid

(defun fdc-start-rw (f op dir)
  (declare (type fdc f) (type u32 op dir))
  (let* ((cmd (aref (fdc-cmd-buf f) 0))
         (hd-drv (aref (fdc-cmd-buf f) 1))
         (drv (logand hd-drv 3))
         (c (aref (fdc-cmd-buf f) 2))
         (h (logand (aref (fdc-cmd-buf f) 3) 1))
         (r (aref (fdc-cmd-buf f) 4))
         (n (aref (fdc-cmd-buf f) 5))
         (eot (aref (fdc-cmd-buf f) 6)))
    (declare (type u32 cmd hd-drv drv c h r n eot))
    (setf (fdc-cur-op f) (logand op #x1F)
          (fdc-cur-mt f) (ldb (byte 1 7) cmd)
          (fdc-cur-drv f) drv
          (fdc-cur-c f) c
          (fdc-cur-h f) h
          (fdc-cur-r f) r
          (fdc-cur-n f) n
          (fdc-cur-eot f) (if (= eot 0) (wrap 8 (aref (fdc-spt f) drv)) eot)
          (fdc-cur-dir f) dir
          (fdc-st0 f) (logior (ash h 2) drv)
          (fdc-st1 f) 0
          (fdc-st2 f) 0)
    ;; Implied seek (Configure EIS bit 6)
    (when (logbitp 6 (fdc-config f))
      (setf (aref (fdc-pcn f) drv) c))
    (cond ((= dir 1)
           (if (= (fdc-load-sector f) 0)
               (fdc-finish-rw f 1)
               (setf (fdc-phase f) +fdc-phase-exec+)))
          (t
           (setf (fdc-sec-pos f) 0 (fdc-sec-len f) 512
                 (fdc-phase f) +fdc-phase-exec+))))
  nil)

(defun fdc-exec-cmd (f)
  "Dispatch a complete command in CMD-BUF."
  (declare (type fdc f))
  (let* ((raw (aref (fdc-cmd-buf f) 0))
         (op (logand raw #x1F))
         (b1 (aref (fdc-cmd-buf f) 1))
         (b2 (aref (fdc-cmd-buf f) 2))
         (b3 (aref (fdc-cmd-buf f) 3))
         (drv (logand b1 3)))
    (declare (type u32 raw op b1 b2 b3 drv))
    (setf (fdc-cmd-len f) 0 (fdc-cmd-want f) 0)
    (case op
      ((#x02 #x06 #x0C) (fdc-start-rw f op 1))
      ((#x05 #x09) (fdc-start-rw f op 0))
      (#x16                                                 ; Verify: validate sectors & finish
       (let ((c b2) (h (logand b3 1)) (r (aref (fdc-cmd-buf f) 4)) (n (aref (fdc-cmd-buf f) 5)))
         (declare (type u32 c h r n))
         (setf (fdc-cur-drv f) drv (fdc-cur-c f) c (fdc-cur-h f) h (fdc-cur-r f) r (fdc-cur-n f) n
               (fdc-st0 f) (logior (ash h 2) drv) (fdc-st1 f) 0 (fdc-st2 f) 0)
         (when (= (fdc-chs-lba f drv c h r) #xFFFFFFFF)
           (setf (fdc-st0 f) (logior #x40 (ash h 2) drv) (fdc-st1 f) #x04))
         (fdc-finish-rw f 1)))
      (#x0D                                                 ; Format Track
       (let ((h (ldb (byte 1 2) b1)) (n b2) (sc b3) (fill (aref (fdc-cmd-buf f) 5)))
         (declare (type u32 h n sc fill))
         (setf (fdc-cur-op f) +cmd-format-trk+
               (fdc-cur-drv f) drv
               (fdc-cur-c f) (aref (fdc-pcn f) drv)
               (fdc-cur-h f) h
               (fdc-cur-r f) 1
               (fdc-cur-n f) n
               (fdc-cur-dir f) 0
               (fdc-fmt-rem f) (max 1 sc)
               (fdc-fmt-fill f) fill
               (fdc-fmt-idx f) 0
               (fdc-phase f) +fdc-phase-exec+)))
      (#x0A                                                 ; Read ID
       (let ((h (ldb (byte 1 2) b1)) (c (aref (fdc-pcn f) drv)))
         (declare (type u32 h c))
         (setf (fdc-cur-drv f) drv (fdc-cur-c f) c (fdc-cur-h f) h (fdc-cur-r f) 1 (fdc-cur-n f) 2)
         (if (= (aref (fdc-present f) drv) 0)
             (setf (fdc-st0 f) (logior #x40 (ash h 2) drv) (fdc-st1 f) #x01 (fdc-st2 f) 0)
             (setf (fdc-st0 f) (logior (ash h 2) drv) (fdc-st1 f) 0 (fdc-st2 f) 0))
         (fdc-finish-rw f 1)))
      (#x07                                                 ; Recalibrate
       (setf (aref (fdc-pcn f) drv) 0
             (aref (fdc-dskchg f) drv) 0
             (fdc-st0 f) (logior #x20 drv)                  ; SE (Seek End)
             (fdc-seek-busy f) (logand (fdc-seek-busy f) (logxor #x0F (ash 1 drv)))
             (fdc-phase f) +fdc-phase-cmd+)
       (fdc-raise-irq f))
      (#x0F                                                 ; Seek / Relative Seek
       (let ((ncn (if (logbitp 7 raw)
                      (if (logbitp 6 raw)
                          (min 255 (+ (aref (fdc-pcn f) drv) b2))
                          (if (> (aref (fdc-pcn f) drv) b2) (- (aref (fdc-pcn f) drv) b2) 0))
                      b2)))
         (declare (type u32 ncn))
         (setf (aref (fdc-pcn f) drv) (logand ncn #xFF)
               (aref (fdc-dskchg f) drv) 0
               (fdc-st0 f) (logior #x20 (ash (ldb (byte 1 2) b1) 2) drv)
               (fdc-phase f) +fdc-phase-cmd+)
         (fdc-raise-irq f)))
      (#x08                                                 ; Sense Interrupt Status
       (cond ((> (fdc-reset-sense f) 0)
              (let ((d (- 4 (fdc-reset-sense f))))
                (declare (type u32 d))
                (setf (fdc-reset-sense f) (- (fdc-reset-sense f) 1))
                (when (= (fdc-reset-sense f) 0) (fdc-clear-irq f))
                (fdc-set-res f 2 (logior #xC0 d) (aref (fdc-pcn f) d) 0 0 0 0 0)))
             ((/= (fdc-int-pending f) 0)
              (let ((d (logand (fdc-st0 f) 3)))
                (declare (type u32 d))
                (fdc-clear-irq f)
                (fdc-set-res f 2 (fdc-st0 f) (aref (fdc-pcn f) d) 0 0 0 0 0)))
             (t
              (fdc-set-res f 1 #x80 0 0 0 0 0 0))))
      (#x04                                                 ; Sense Drive Status
       (let* ((h (ldb (byte 1 2) b1))
              (s3 (logior #x28                              ; Ready (5) + Two-Sided (3)
                          (if (= (aref (fdc-wp f) drv) 1) #x40 0)
                          (if (= (aref (fdc-pcn f) drv) 0) #x10 0)
                          (ash h 2) drv)))
         (declare (type u32 h s3))
         (setf (fdc-st3 f) s3)
         (fdc-set-res f 1 s3 0 0 0 0 0 0)))
      (#x03                                                 ; Specify
       (setf (fdc-srt-hut f) b1 (fdc-hlt-nd f) b2 (fdc-phase f) +fdc-phase-cmd+))
      (#x13                                                 ; Configure
       (setf (fdc-config f) b2 (fdc-pretrk f) b3 (fdc-phase f) +fdc-phase-cmd+))
      (#x12                                                 ; Perpendicular Mode
       (setf (fdc-perp f) (logand b1 #x7F) (fdc-phase f) +fdc-phase-cmd+))
      (#x14                                                 ; Lock / Unlock
       (setf (fdc-lock f) (ldb (byte 1 7) raw))
       (fdc-set-res f 1 (ash (fdc-lock f) 4) 0 0 0 0 0 0))
      (#x10                                                 ; Version -> 90h (82077AA)
       (fdc-set-res f 1 #x90 0 0 0 0 0 0))
      (#x18                                                 ; PartID -> 41h
       (fdc-set-res f 1 #x41 0 0 0 0 0 0))
      (#x0E                                                 ; Dumpreg (10 bytes; report first 7 + 3)
       (setf (aref (fdc-res-buf f) 0) (aref (fdc-pcn f) 0)
             (aref (fdc-res-buf f) 1) (aref (fdc-pcn f) 1)
             (aref (fdc-res-buf f) 2) (aref (fdc-pcn f) 2)
             (aref (fdc-res-buf f) 3) (aref (fdc-pcn f) 3)
             (aref (fdc-res-buf f) 4) (fdc-srt-hut f)
             (aref (fdc-res-buf f) 5) (fdc-hlt-nd f)
             (aref (fdc-res-buf f) 6) (fdc-cur-eot f)
             (aref (fdc-res-buf f) 7) (logior (ash (fdc-lock f) 7) (logand (fdc-perp f) #x7F))
             (aref (fdc-res-buf f) 8) (fdc-config f)
             (aref (fdc-res-buf f) 9) (fdc-pretrk f)
             (fdc-res-pos f) 0 (fdc-res-len f) 10
             (fdc-phase f) +fdc-phase-res+))
      (t
       (dev-refuse f +rf-cmd+ "fdc: unknown command " (hex raw 2))
       (fdc-set-res f 1 #x80 0 0 0 0 0 0))))
  nil)

;;; ---- Soft reset (DOR nRESET / DSR SW_RESET) and registers ---------------------------------

(defun fdc-soft-reset (f)
  "Controller software reset: clears FSM, keeps Configure/Perp if LOCK=1 ([82077AA] 5.2.9)."
  (declare (type fdc f))
  (setf (fdc-phase f) +fdc-phase-cmd+
        (fdc-cmd-len f) 0 (fdc-cmd-want f) 0
        (fdc-res-pos f) 0 (fdc-res-len f) 0
        (fdc-seek-busy f) 0
        (fdc-st0 f) #xC0 (fdc-st1 f) 0 (fdc-st2 f) 0)
  (when (= (fdc-lock f) 0)
    (setf (fdc-config f) #x20 (fdc-pretrk f) 0 (fdc-perp f) 0))
  ;; Polling enabled (Configure bit 4 == 0) queues 4 sense-interrupt notifications
  (if (logbitp 4 (fdc-config f))
      (setf (fdc-reset-sense f) 0)
      (progn
        (setf (fdc-reset-sense f) 4)
        (fdc-raise-irq f)))
  nil)

(defun fdc-dor-write (f old v)
  (declare (type fdc f) (type u8 old v))
  (when (and (not (logbitp 2 old)) (logbitp 2 v))
    (fdc-soft-reset f))
  (when (not (logbitp 2 v))
    (setf (fdc-phase f) +fdc-phase-cmd+ (fdc-cmd-len f) 0 (fdc-res-len f) 0)
    (fdc-clear-irq f))
  (fdc-update-irq f)
  nil)

(defun fdc-dsr-write (f v)
  (declare (type fdc f) (type u8 v))
  (setf (fdc-drate f) (logand v 3)
        (fdc-precomp f) (ldb (byte 3 2) v))
  (when (logbitp 7 v)
    (fdc-soft-reset f))
  nil)

(defun fdc-sra-read (f)
  (declare (type fdc f))
  (let ((d (logand (fdc-dor f) 3)))
    (declare (type u32 d))
    (logior (if (/= (fdc-int-pending f) 0) #x80 0)
            (if (= (aref (fdc-pcn f) d) 0) #x10 0)
            (if (= (fdc-cur-h f) 0) #x04 0))))

(defun fdc-srb-read (f)
  (declare (type fdc f))
  (let ((dor (fdc-dor f)))
    (declare (type u32 dor))
    (logior #xC0 (ldb (byte 2 4) dor) (ash (logand dor 1) 5))))

(defun fdc-msr-read (f)
  (declare (type fdc f))
  (if (not (logbitp 2 (fdc-dor f)))
      0
      (let ((p (fdc-phase f)) (base (logand (fdc-seek-busy f) #x0F)))
        (declare (type u32 p base))
        (cond ((= p +fdc-phase-cmd+)
               (logior base +msr-rqm+ (if (> (fdc-cmd-len f) 0) +msr-cmdbsy+ 0)))
              ((= p +fdc-phase-exec+)
               (logior base +msr-cmdbsy+
                       (if (fdc-nondma-p f)
                           (logior +msr-rqm+ +msr-nondma+ (if (= (fdc-cur-dir f) 1) +msr-dio+ 0))
                           0)))
              (t (logior base +msr-rqm+ +msr-dio+ +msr-cmdbsy+))))))

(defun fdc-fifo-read (f)
  (declare (type fdc f))
  (cond ((= (fdc-phase f) +fdc-phase-res+)
         (let ((b (aref (fdc-res-buf f) (logand (fdc-res-pos f) 15))))
           (declare (type u8 b))
           ;; [82077AA] 4.1.2: reading result bytes lowers INT (keep reset-polling IRQ until all 4 drives sensed)
           (when (= (fdc-reset-sense f) 0)
             (fdc-clear-irq f))
           (setf (fdc-res-pos f) (+ (fdc-res-pos f) 1))
           (when (>= (fdc-res-pos f) (fdc-res-len f))
             (setf (fdc-phase f) +fdc-phase-cmd+ (fdc-res-pos f) 0 (fdc-res-len f) 0))
           b))
        ((and (= (fdc-phase f) +fdc-phase-exec+) (fdc-nondma-p f) (= (fdc-cur-dir f) 1))
         (fdc-exec-read-byte f))
        (t 0)))

(defun fdc-fifo-write (f v)
  (declare (type fdc f) (type u8 v))
  (cond ((not (logbitp 2 (fdc-dor f))) nil)
        ((= (fdc-phase f) +fdc-phase-cmd+)
         (let ((pos (fdc-cmd-len f)))
           (declare (type u32 pos))
           (when (= pos 0)
             (setf (fdc-cmd-want f) (fdc-cmd-params v)))
           (when (< pos 16)
             (setf (aref (fdc-cmd-buf f) pos) v
                   (fdc-cmd-len f) (+ pos 1)))
           (when (>= (fdc-cmd-len f) (fdc-cmd-want f))
             (fdc-exec-cmd f))))
        ((and (= (fdc-phase f) +fdc-phase-exec+) (fdc-nondma-p f) (= (fdc-cur-dir f) 0))
         (fdc-exec-write-byte f v)))
  nil)

(defun fdc-dir-read (f)
  (declare (type fdc f))
  (let ((d (logand (fdc-dor f) 3)))
    (declare (type u32 d))
    (if (and (logbitp (+ 4 d) (fdc-dor f))
             (or (= (aref (fdc-present f) d) 0) (/= (aref (fdc-dskchg f) d) 0)))
        #x80
        0)))

(defdevice fdc :size 8 :width 8 :state (fdc f :declared t) :rest #xFF)
(defdevreg fdc sra  0 :access :ro :read (fdc-sra-read f))
(defdevreg fdc srb  1 :access :ro :read (fdc-srb-read f))
(defdevreg fdc dor  2 :reset 0 :write ((fdc-dor-write f old v)))
(defdevreg fdc tdr  3 :reset 0 :keep #x03)
(defdevreg fdc msr  4 :access :ro :read (fdc-msr-read f))
(defdevreg fdc dsr  4 :access :wo :keep 0 :write ((fdc-dsr-write f v)))
(defdevreg fdc fifo 5 :keep 0 :read (fdc-fifo-read f) :read-acts t :write ((fdc-fifo-write f v)))
(defdevreg fdc dir  7 :access :ro :read (fdc-dir-read f))
(defdevreg fdc ccr  7 :access :wo :keep 0 :write ((setf (fdc-drate f) (logand v 3))))

(define-device-access fdc)

(defun fdc-reset (f)
  (declare (type fdc f))
  (dev-reset f)
  (fdc-registers-reset f)
  (setf (fdc-drate f) 0 (fdc-precomp f) 0 (fdc-srt-hut f) 0 (fdc-hlt-nd f) 0
        (fdc-config f) #x20 (fdc-pretrk f) 0 (fdc-perp f) 0 (fdc-lock f) 0
        (fdc-st0 f) 0 (fdc-st1 f) 0 (fdc-st2 f) 0 (fdc-st3 f) 0
        (fdc-int-pending f) 0 (fdc-reset-sense f) 0 (fdc-seek-busy f) 0
        (fdc-phase f) +fdc-phase-cmd+ (fdc-cmd-len f) 0 (fdc-cmd-want f) 0
        (fdc-res-pos f) 0 (fdc-res-len f) 0 (fdc-sec-pos f) 0 (fdc-sec-len f) 0)
  (dotimes (i +fdc-drives+)
    (setf (aref (fdc-pcn f) i) 0))
  nil)
