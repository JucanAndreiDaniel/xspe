;;;; ata.lisp - an ATA channel: its task file, two devices, the PIO and DMA data phases, an ATA disk over an image file.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [ATA6] (T13/1410D revision 3a, ATA/ATAPI-6), the sections named below;
;;;; IDENTIFY DEVICE's words were checked against [FBSDATA] (sys/ata.h's
;;;; struct ata_params). Where the standard leaves a value to the device
;;;; this description names its choice, and [QEMU]'s (hw/ide/core.c) where
;;;; it took it from there.
;;;;
;;;; A channel (the cable) holds Device 0 and Device 1, each absent, an ATA
;;;; disk (here) or an ATAPI drive (atapi.lisp). The channel derives from the
;;;; baseline device (src/dev/dev): its line 0 is INTRQ, its register words 0
;;;; and 1 are the bus master's (bmdma.lisp). A machine maps the registers
;;;; by their offset (ATA-READ, ATA-WRITE, an access of SIZE bytes):
;;;;
;;;;   0      Data (16 bits; a 32-bit access is two, the low first)
;;;;   1      Error (read), Features (write)
;;;;   2      Sector Count     3  LBA Low     4  LBA Mid     5  LBA High
;;;;   6      Device
;;;;   7      Status (read), Command (write)
;;;;   8      Alternate Status (read), Device Control (write)
;;;;
;;;; (a PC's legacy ports: 1F0h-1F7h and 3F6h; the PS2's SPEED: its base
;;;; + 40h + 2 x offset and + 5Ch, [PCSX2] DEV9.h). Registers 1 to 8 take
;;;; 8-bit accesses; any other size, and offset 9 (the obsolete Device
;;;; Address register), is refused by name.
;;;;
;;;; - Addressing (7.1). A write of registers 1 to 6 goes to both devices; a
;;;;   device takes it unless it is busy, or is the selected one with DRQ set
;;;;   (tables 15, 16: "a malfunction of the host", said once, the write
;;;;   dropped). A Device write that the selected device drops leaves the
;;;;   selection as it was. A write of a command block register clears HOB.
;;;;   The selected device answers reads; while it is busy, registers 1 to 6
;;;;   read its Status (table 16). Device 1 selected and absent with Device
;;;;   0 present: Device 0 answers (9.16.1, table 18): Status and Alternate
;;;;   Status 00h, the others Device 0's (Device with DEV set), or 00h when
;;;;   Device 0 is an ATAPI drive; the Command register is dropped but for
;;;;   EXECUTE DEVICE DIAGNOSTIC. Any other register no device drives reads
;;;;   00h (the floating bus is the host's: *(this description's choice:
;;;;   [QEMU] reads 0)*).
;;;; - The 48-bit FIFO (6.20): Features, Sector Count and the LBA registers
;;;;   keep their previous content, read with HOB set.
;;;; - INTRQ (6.3, 7.8.6): the selected device's pending interrupt with
;;;;   nIEN clear. A device enters the pending state at each event of 6.3,
;;;;   and leaves it when its Status register is read (not the Alternate
;;;;   Status), when a command is written, and at SRST and a reset; a change
;;;;   of DEV does not change it.
;;;; - Status (7.15). The disk reads 50h when ready: bit 4, formerly DSC, is
;;;;   left set *(this description's choice, as [QEMU]'s READY_STAT |
;;;;   SEEK_STAT: there is no seek to wait for)*; an error 51h; a PIO or DMA
;;;;   data phase 58h. BSY is set only between SRST's set and its clear:
;;;;   every command completes in the access that starts it (the device's
;;;;   time is not described), so a driver that polls BSY reads it clear.
;;;; - Resets (9.1, 9.2, 9.12). A hardware reset (ATA-RESET) and SRST's
;;;;   clear leave each device with its signature (Sector Count 01h, LBA Low
;;;;   01h, LBA Mid and High 00h for the disk, 14h and EBh for the drive,
;;;;   Device 00h), the diagnostic code 01h in Error (both pass), the disk's
;;;;   Status 50h, the drive's 00h (DRDY clear), DEV 0, Sleep left. A
;;;;   hardware reset also restores the power-on settings (the multiple
;;;;   count off, no DMA mode selected, the power mode Active); SRST keeps
;;;;   the disk's, as SET FEATURES' reverting to defaults (66h, CCh) is not
;;;;   implemented.
;;;; - EXECUTE DEVICE DIAGNOSTIC (8.11, 9.10): both devices, whichever is
;;;;   selected, as a reset; DEV 0; Device 0 alone enters the pending state.
;;;; - Data phases (9.5, 9.6, 9.7). Data moves through the device's buffer
;;;;   (2048 bytes in the flat space, staging), a block of the medium at a
;;;;   time. A PIO data-in command sets DRQ and the pending interrupt for
;;;;   each DRQ block and ends with no interrupt after the last; a PIO
;;;;   data-out command takes its first block with no interrupt, each later
;;;;   one and its end with one. A DMA command sets DRQ and waits for a DMA
;;;;   engine: the bus master (bmdma.lisp), or a machine's own through
;;;;   ATA-DMA-DIR, ATA-DMA-LEFT, ATA-DMA-IN and ATA-DMA-OUT, or a byte at
;;;;   a time through ATA-DMA-GET8 and ATA-DMA-PUT8 (an engine that
;;;;   asks for more than the phase has gets what it has: the device drops
;;;;   DMARQ); at its last byte it completes with the pending interrupt. A read of the Data
;;;;   register with no data phase reads 0 and a write is dropped, each
;;;;   said once; an 8-bit access of it is refused.
;;;; - The disk (6.4.1, the commands of 8): IDENTIFY DEVICE, READ SECTOR(S),
;;;;   READ MULTIPLE, READ DMA, WRITE SECTOR(S), WRITE MULTIPLE, WRITE DMA,
;;;;   their EXT forms (6.20), READ VERIFY SECTOR(S) (EXT), SEEK, SET
;;;;   MULTIPLE MODE (1, 2, 4, 8, 16 sectors, 0 to turn it off), SET FEATURES
;;;;   (03h only: PIO modes 0-4, Multiword DMA 0-2, Ultra DMA 0-5; another
;;;;   subcommand is aborted, said once), FLUSH CACHE (EXT) (no cache: done
;;;;   at once), EXECUTE DEVICE DIAGNOSTIC, NOP (aborted, 8.22), DEVICE
;;;;   RESET, PACKET and IDENTIFY PACKET DEVICE (aborted: the PACKET set's,
;;;;   as a device without it answers, 8.9.6, 8.16.6), the Power
;;;;   Management set (6.11: CHECK POWER MODE, IDLE, IDLE IMMEDIATE, STANDBY,
;;;;   STANDBY IMMEDIATE, SLEEP), INITIALIZE DEVICE PARAMETERS, and
;;;;   RECALIBRATE (10h, [ATA3] 7.20: optional, obsolete since; its function
;;;;   is vendor specific and the disk has no head to move, so it completes
;;;;   at once with the normal outputs: cylinder 0, head 0, sector 1 with
;;;;   the LBA bit clear, an LBA of 0 with it set).
;;;; - CHS translation. [ATA6] 6.2 makes it obsolete, "but [it] may be
;;;;   implemented as defined in ATA/ATAPI-5": the disk does, from [ATA5]
;;;;   6.2, 6.2.1, 6.2.2 and 8.16, for the BIOSes that address a disk by
;;;;   cylinder, head and sector. The default translation (words 1, 3, 6)
;;;;   is 63 sectors a track and 16 heads, or fewer for a disk of fewer
;;;;   than 1008 sectors, and the cylinders the capacity fills, at most
;;;;   16,383 (C.2.1) *(this description's choice: the device chooses)*.
;;;;   A hardware reset restores it as the current translation (words 53
;;;;   bit 0, 54-58); SRST keeps the current one. INITIALIZE DEVICE
;;;;   PARAMETERS selects any translation of 1 to 255 sectors a track and 1
;;;;   to 16 heads that gives at least one cylinder, the cylinders computed
;;;;   from the capacity (at most 16,514,064 sectors and 65,535 cylinders);
;;;;   another is aborted, word 53 bit 0 is cleared and each media access
;;;;   command ends with IDNF until a valid one is selected (8.16.8). With the
;;;;   Device register's LBA bit clear, a 28-bit command's address is
;;;;   cylinder (LBA High, LBA Mid), head (Device bits 3:0) and sector (LBA
;;;;   Low), LBA = (cylinder x heads + head) x sectors + sector - 1; an
;;;;   address outside the current translation ends with IDNF (6.2.2). A
;;;;   48-bit command with the LBA bit clear is aborted, said once: [ATA6]
;;;;   gives such a command an LBA only.
;;;; - A range past the capacity (words 61:60 for a 28-bit command, 103:100
;;;;   for a 48-bit one) ends with IDNF before any data (6.2.2). Any other
;;;;   command is aborted (ABRT), said once with its code. The Standby
;;;;   timer is not described (the device has no clock): IDLE and STANDBY
;;;;   take its value and it never expires, said once. Sleep drops every
;;;;   command until a reset, said once.
;;;; - The medium: a block medium of src/dev/storage/blk (a raw or an Android sparse
;;;;   image under a write overlay in the wide space from the base the
;;;;   machine gives, ATA-SET-OVERLAY), in blocks of 512 bytes for the disk
;;;;   (its capacity whole sectors, zeros past a raw image's end) and of 2048
;;;;   for the drive. Nothing reaches the host's disk. Without an overlay a
;;;;   write command is aborted before its data, said once; a disk over 128
;;;;   GiB takes none.

(in-package :dev.storage.ata)

(defconstant +ata-none+ 0)
(defconstant +ata-disk+ 1)
(defconstant +ata-drive+ 2)

(defconstant +ata-dma-none+ 0)
(defconstant +ata-dma-in+ 1)      ; device to memory
(defconstant +ata-dma-out+ 2)     ; memory to device

;; a device's phase
(defconstant +ph-idle+ 0)
(defconstant +ph-in+ 1)           ; PIO data to the host
(defconstant +ph-out+ 2)          ; PIO data from the host
(defconstant +ph-packet+ 3)       ; the command packet from the host (atapi.lisp)
(defconstant +ph-dma-in+ 4)
(defconstant +ph-dma-out+ 5)

;; Status ([ATA6] 7.15), Error (7.9), Device Control (7.8)
(defconstant +st-bsy+ #x80)
(defconstant +st-drdy+ #x40)
(defconstant +st-dsc+ #x10)
(defconstant +st-drq+ #x08)
(defconstant +st-err+ #x01)
(defconstant +er-abrt+ #x04)
(defconstant +er-idnf+ #x10)
(defconstant +ctl-nien+ #x02)
(defconstant +ctl-srst+ #x04)
(defconstant +ctl-hob+ #x80)

(defconstant +buf-size+ 2048)
(defconstant +max-mult+ 16)               ; IDENTIFY DEVICE word 47
(defconstant +lba28-max+ #x0FFFFFFF)       ; words 61:60 at most ([ATA6] 6.2.1)
(defconstant +chs-max+ 16514064)           ; the sectors a CHS translation reaches at most ([ATA5] 6.2.1)
(defconstant +chs-def-cyl+ 16383)          ; word 1 at most ([ATA5] 6.2.1, C.2.1)

;; the reasons refused, a bit each of the channel's DEV-REFUSED
(defconstant +rf-data8+ 0)
(defconstant +rf-data-read+ 1)
(defconstant +rf-tf-busy+ 2)
(defconstant +rf-cmd-busy+ 3)
(defconstant +rf-disk-cmd+ 4)
(defconstant +rf-chs+ 5)
(defconstant +rf-no-overlay+ 6)
(defconstant +rf-timer+ 7)
(defconstant +rf-reg+ 8)
(defconstant +rf-drive-cmd+ 9)
(defconstant +rf-packet-cmd+ 10)
(defconstant +rf-ovl+ 11)
(defconstant +rf-bm-dir+ 12)
(defconstant +rf-bm-64k+ 13)
(defconstant +rf-power-cond+ 14)
(defconstant +rf-sleep+ 15)
(defconstant +rf-data-write+ 16)
(defconstant +rf-features+ 17)
(defconstant +rf-big-overlay+ 18)
(defconstant +rf-gesn-async+ 19)
(defconstant +rf-mode-pf+ 20)
(defconstant +rf-mode-long+ 21)
(defconstant +rf-mode-page+ 22)
(defconstant +rf-mode-vendor+ 23)

(defstruct (atad (:conc-name ad-))
  (kind 0 :type u32)                       ; +ata-none+, +ata-disk+, +ata-drive+
  (unit 0 :type u32)                       ; 0 or 1
  (med (make-blk) :type blk)               ; the medium (src/dev/storage/blk)
  (blocks 0 :type u64)                     ; the medium's capacity in blocks of BS bytes
  (bs 512 :type u32)                       ; the block size: 512 for the disk, 2048 for the drive
  (buf 0 :type u32)                        ; the buffer: 2048 bytes in the flat space, 0 until attached
  ;; the task file: each register and its previous content ([ATA6] 6.20)
  (feat 0 :type u32) (featp 0 :type u32)
  (count 0 :type u32) (countp 0 :type u32)
  (lba0 0 :type u32) (lba0p 0 :type u32)
  (lba1 0 :type u32) (lba1p 0 :type u32)
  (lba2 0 :type u32) (lba2p 0 :type u32)
  (devr 0 :type u32)
  (status 0 :type u32)
  (err 0 :type u32)
  (intpend 0 :type u32)                    ; 1: the interrupt pending state ([ATA6] 6.3)
  ;; the command under way
  (cmd 0 :type u32)
  (phase 0 :type u32)
  (lba 0 :type u64)                        ; the medium's next block
  (left 0 :type u64)                       ; bytes the command still moves
  (block 512 :type u32)                    ; bytes of a full PIO DRQ block
  (drq 0 :type u32)                        ; bytes left in the PIO DRQ block
  (pos 0 :type u32)                        ; the next byte of the buffer
  (fill 0 :type u32)                       ; the bytes the buffer holds
  (src 0 :type u32)                        ; 1: the buffer refills from the medium at LBA
  ;; settings
  (mult 0 :type u32)                       ; sectors per DRQ block of READ/WRITE MULTIPLE, 0 off
  (mdma 0 :type u32)                       ; the Multiword DMA mode selected: word 63 bits 10:8
  (udma 0 :type u32)                       ; the Ultra DMA mode selected: word 88 bits 13:8
  (power #xFF :type u32)                   ; CHECK POWER MODE's answer: FFh Active, 80h Idle, 00h Standby
  (sleep 0 :type u32)                      ; 1: Sleep, until a reset
  (heads 0 :type u32)                      ; the current CHS translation's heads ([ATA5] word 55)
  (spt 0 :type u32)                        ; and its sectors a track (word 56)
  (chs 0 :type u32)                        ; 1: it is valid (word 53 bit 0)
  ;; the ATAPI drive's (atapi.lisp)
  (cdb (make-array 12 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (12)))
  (dma 0 :type u32)                        ; 1: the PACKET command's data by DMA
  (bcl 0 :type u32)                        ; the byte count limit
  (bcl0 0 :type u32)                       ; IDENTIFY PACKET DEVICE word 125: the limit a limit of 0 takes, 0 none
  (vpage 0 :type u32)                      ; the vendor page a PF 0 MODE SELECT list may hold, 0 none (atapi.lisp)
  (vlen 0 :type u32)                       ; its page length
  (vkept (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (16)))   ; its parameters, as the last list sent them
  (sense 0 :type u32) (asc 0 :type u32) (ascq 0 :type u32)
  (ua 0 :type u32)                         ; a unit attention's ASC pending, 0 none
  (prevent 0 :type u32)                    ; 1: medium removal prevented
  (tray 0 :type u32)                       ; 1: the tray open
  (mev 0 :type u32))                       ; the media event GET EVENT STATUS NOTIFICATION reports next, 0 none

(defstruct (ata (:include dev) (:conc-name ata-))
  (d0 (make-atad) :type atad)
  (d1 (make-atad) :type atad)
  (sel 0 :type u32)                        ; the DEV bit: the device selected
  (ctl 0 :type u32)                        ; Device Control: HOB, SRST, nIEN
  (prd 0 :type u32)                        ; the bus master: the descriptor it is at
  (prdoff 0 :type u32)                     ; and the bytes of its region moved
  (mem 0 :type u32)                        ; the flat address of bus address 0
  (mask 0 :type u32)                       ; a bus address's bits that select a byte of memory
  (limit 0 :type u64)                      ; the bus addresses below this are memory
  (unknown 0 :type u32))                   ; commands refused as not described, all reasons

(defun dv (c u)
  "device U of channel C"
  (declare (type ata c) (type u32 u))
  (if (= u 0) (ata-d0 c) (ata-d1 c)))

(defun ready (d)
  "the device's Status at rest: 50h for the disk, 40h for the drive"
  (declare (type atad d))
  (if (= (ad-kind d) +ata-disk+) (logior +st-drdy+ +st-dsc+) +st-drdy+))

(defun busy-p (d) (declare (type atad d)) (/= (logand (ad-status d) +st-bsy+) 0))
(defun drq-p (d) (declare (type atad d)) (/= (logand (ad-status d) +st-drq+) 0))

;;; ---- the medium -------------------------------------------------------------------------------

(defun media-open (d path len bs)
  "the host image named by the LEN bytes at flat PATH as the medium, in blocks of BS bytes -> 1, 0 when it cannot be
   opened or is empty (no medium then)"
  (declare (type atad d) (type u32 path len bs))
  (blk-close (ad-med d))
  (setf (ad-blocks d) 0 (ad-bs d) bs)
  (when (= (ad-buf d) 0) (setf (ad-buf d) (stage-alloc +buf-size+)))
  (if (or (= len 0) (= (blk-open (ad-med d) path len bs) 0))
      0
      (progn (setf (ad-blocks d) (floor (+ (blk-bytes (ad-med d)) (- bs 1)) bs))
             1)))

;;; ---- the interrupt -----------------------------------------------------------------------------

(defun irq-update (c)
  "INTRQ: the selected device's pending interrupt, with nIEN clear ([ATA6] 6.3, 7.8.6). Its rising edge sets the
   bus master's Interrupt bit ([BMIDE] 2.2: status bit 2, the register word's bit 18)"
  (declare (type ata c))
  (let* ((d (dv c (ata-sel c)))
         (up (if (and (/= (ad-kind d) +ata-none+) (= (ad-intpend d) 1) (= (logand (ata-ctl c) +ctl-nien+) 0)) 1 0)))
    (declare (type u32 up))
    (when (and (= up 1) (= (dev-irq c) 0))
      (dev-set-bits c 0 #x40000))
    (setf (dev-irq c) up))
  nil)

(defun ata-line (c)
  "INTRQ: 1 while it is asserted"
  (declare (type ata c))
  (dev-irq c))

(defun done (c d st)
  "command completion: Status ST and the pending interrupt"
  (declare (type ata c) (type atad d) (type u32 st))
  (setf (ad-phase d) +ph-idle+ (ad-status d) st (ad-intpend d) 1)
  (irq-update c))

(defun fail (c d e)
  "command completion with an error: Error E, ERR"
  (declare (type ata c) (type atad d) (type u32 e))
  (setf (ad-err d) e)
  (done c d (logior (ready d) +st-err+)))

;;; ---- CHS translation ([ATA5] 6.2) --------------------------------------------------------------

(defun chs-sectors (d)
  "the sectors a CHS translation can reach: the capacity, at most 16,514,064 ([ATA5] 6.2.1 items 4, 8)"
  (declare (type atad d))
  (min (ad-blocks d) +chs-max+))

(defun chs-def-spt (d)
  "word 6: the default translation's sectors a track, 63, or the capacity when it is smaller; 0 with no capacity"
  (declare (type atad d))
  (min 63 (chs-sectors d)))

(defun chs-def-heads (d)
  "word 3: the default translation's heads, 16, or fewer for a disk of fewer than 16 tracks"
  (declare (type atad d))
  (let ((s (chs-def-spt d)))
    (declare (type u32 s))
    (if (= s 0) 0 (min 16 (floor (chs-sectors d) s)))))

(defun chs-cyls (d h s)
  "the cylinders of the translation of H heads and S sectors a track: the whole ones the capacity fills, at most
   65,535 ([ATA5] 6.2: the device computes them; 6.2.1 items 5, 8)"
  (declare (type atad d) (type u32 h s))
  (if (or (= h 0) (= s 0)) 0 (min 65535 (floor (chs-sectors d) (* h s)))))

(defun chs-def-cyls (d)
  "word 1: the default translation's cylinders, at most 16,383 ([ATA5] 6.2.1 item 1, C.2.1)"
  (declare (type atad d))
  (min +chs-def-cyl+ (chs-cyls d (chs-def-heads d) (chs-def-spt d))))

(defun chs-cur-cyls (d)
  "word 54: the current translation's cylinders, 0 when it is not valid"
  (declare (type atad d))
  (if (= (ad-chs d) 0) 0 (chs-cyls d (ad-heads d) (ad-spt d))))

;;; ---- resets ------------------------------------------------------------------------------------

(defun signature (d)
  "the signature ([ATA6] 9.12), the diagnostic code 01h, the Status after a reset, no command"
  (declare (type atad d))
  (setf (ad-count d) 1 (ad-lba0 d) 1 (ad-countp d) 0 (ad-lba0p d) 0 (ad-lba1p d) 0 (ad-lba2p d) 0
        (ad-feat d) 0 (ad-featp d) 0 (ad-err d) 1 (ad-phase d) +ph-idle+ (ad-intpend d) 0 (ad-sleep d) 0)
  (if (= (ad-kind d) +ata-drive+)
      (setf (ad-lba1 d) #x14 (ad-lba2 d) #xEB (ad-status d) 0)
      (setf (ad-lba1 d) 0 (ad-lba2 d) 0 (ad-status d) (ready d)))
  nil)

(defun reset-done (d hard)
  "a device after SRST's clear (HARD 0) or a hardware reset (1): its signature with DEV 0; a hardware reset also
   restores the power-on settings. The drive takes both as a hard reset ([MMC5] 4.1.5.3: its modes, Prevent,
   and the unit attention of a power-on, 29h)"
  (declare (type atad d) (type u32 hard))
  (signature d)
  (setf (ad-devr d) 0)
  (when (or (= hard 1) (= (ad-kind d) +ata-drive+))
    (setf (ad-mult d) 0 (ad-mdma d) 0 (ad-udma d) 0 (ad-power d) #xFF))
  (when (and (= hard 1) (= (ad-kind d) +ata-disk+))  ; the default CHS translation ([ATA5] 6.2, 6.2.1 items 5-7)
    (setf (ad-spt d) (chs-def-spt d) (ad-heads d) (chs-def-heads d) (ad-chs d) (if (= (ad-spt d) 0) 0 1)))
  (when (= (ad-kind d) +ata-drive+)
    (setf (ad-ua d) #x29 (ad-prevent d) 0 (ad-sense d) 0 (ad-asc d) 0 (ad-ascq d) 0))
  nil)

(defun ata-reset (c)
  "a hardware reset of the channel: its devices, Device Control 0, the bus master's registers 0"
  (declare (type ata c))
  (dev-reset c)
  (setf (ata-sel c) 0 (ata-ctl c) 0 (ata-prd c) 0 (ata-prdoff c) 0)
  (dotimes (u 2)
    (let ((d (dv c u)))
      (unless (= (ad-kind d) +ata-none+) (reset-done d 1))))
  (irq-update c))

(defun srst (c v old)
  "Device Control's SRST from bit 2 of OLD to bit 2 of V: set, both devices busy; cleared, both reset ([ATA6] 9.2)"
  (declare (type ata c) (type u32 v old))
  (cond ((and (logbitp 2 v) (not (logbitp 2 old)))
         (dotimes (u 2)
           (let ((d (dv c u)))
             (unless (= (ad-kind d) +ata-none+)
               (setf (ad-status d) +st-bsy+ (ad-phase d) +ph-idle+ (ad-intpend d) 0 (ad-err d) 0)))))
        ((and (not (logbitp 2 v)) (logbitp 2 old))
         (dotimes (u 2)
           (let ((d (dv c u)))
             (unless (= (ad-kind d) +ata-none+) (reset-done d 0))))
         (setf (ata-sel c) 0)))
  nil)

(defun diagnose (c)
  "EXECUTE DEVICE DIAGNOSTIC ([ATA6] 8.11, 9.10): both devices as at a reset, DEV 0, Device 0's interrupt"
  (declare (type ata c))
  (dotimes (u 2)
    (let ((d (dv c u)))
      (unless (= (ad-kind d) +ata-none+)
        (signature d)
        (setf (ad-devr d) 0))))
  (setf (ata-sel c) 0)
  (unless (= (ad-kind (ata-d0 c)) +ata-none+) (setf (ad-intpend (ata-d0 c)) 1))
  (irq-update c))

(defun power-on (d u kind)
  "device D attached as unit U, of KIND: its power-on state"
  (declare (type atad d) (type u32 u kind))
  (setf (ad-kind d) kind (ad-unit d) u (ad-tray d) 0 (ad-ua d) 0)
  (reset-done d 1)
  nil)

;;; ---- attaching ---------------------------------------------------------------------------------

(defun ata-set-disk (c u path len)
  "an ATA disk at unit U over the host image named by the LEN bytes at flat PATH -> 1; 0 when the image cannot be
   opened or is empty: no device at U then. Its writes are refused until ATA-SET-OVERLAY gives it an overlay"
  (declare (type ata c) (type u32 u path len))
  (let ((d (dv c u)))
    (blk-set-overlay (ad-med d) 0)
    (setf (blk-written (ad-med d)) 0)
    (if (= (media-open d path len 512) 1)
        (progn (power-on d u +ata-disk+) (irq-update c) 1)
        (progn (setf (ad-kind d) +ata-none+) (irq-update c) 0))))

(defun ata-set-drive (c u path len)
  "an ATAPI DVD-ROM drive at unit U, its disc the ISO named by the LEN bytes at flat PATH, or none for LEN 0 -> 1, 0
   when the image cannot be opened or is empty (the drive then has no disc). A drive already there changes its disc:
   the next command reports the unit attention 28h ([MMC5] F.1)"
  (declare (type ata c) (type u32 u path len))
  (let* ((d (dv c u)) (was (ad-kind d)) (ok (media-open d path len 2048)))
    (declare (type u32 was ok))
    (if (= was +ata-drive+)
        (when (= ok 1) (setf (ad-ua d) #x28 (ad-tray d) 0 (ad-mev d) 2))
        (power-on d u +ata-drive+))
    (irq-update c)
    (if (or (= ok 1) (= len 0)) 1 0)))

(defun ata-set-bcl0 (c u n)
  "the drive at unit U reports N in IDENTIFY PACKET DEVICE word 125 ([ATA6] 8.16.46): a PACKET command with a byte
   count limit of 0 then takes N as its limit; 0 (the default) aborts it. A machine's drive model, set before its
   first command and kept across resets"
  (declare (type ata c) (type u32 u n))
  (setf (ad-bcl0 (dv c u)) (logand n #xFFFE))
  nil)

(defun ata-set-vendor-page (c u page len)
  "the drive at unit U takes vendor page PAGE (1-3Fh) of LEN parameter bytes (at most 16) in a MODE SELECT (10) list
   with PF 0, and keeps its parameters; 0 (the default) refuses each PF 0 list. A machine's drive model, kept across
   resets"
  (declare (type ata c) (type u32 u page len))
  (let ((d (dv c u)))
    (setf (ad-vpage d) (logand page #x3F) (ad-vlen d) (min len 16)))
  nil)

(defun ata-set-overlay (c u base)
  "the write overlay of the disk at unit U at BASE in the wide space (sparse: nothing taken until written); 0: writes
   refused"
  (declare (type ata c) (type u32 u) (type u64 base))
  (let ((d (dv c u)))
    (if (> (* (ad-blocks d) (ad-bs d)) +blk-overlay-max+)
        (dev-refuse c +rf-big-overlay+ "ata: the disk at unit " (udec u) " is over 128 GiB and takes no write overlay:"
                    " its writes are aborted")
        (blk-set-overlay (ad-med d) base)))
  nil)

(defun ata-store (c u k path len rw)
  "where the writes of the disk at unit U go, after ATA-SET-OVERLAY: disk K (--hda 0) over the image named by the LEN
   bytes at flat PATH; RW 1 (--hdX-rw) in place, else its overlay's file (src/dev/storage/blk) -> BLK-STORE's answer"
  (declare (type ata c) (type u32 u k path len rw))
  (blk-disk-store (ad-med (dv c u)) k path len rw))

(defun ata-kind (c u)
  "what is at unit U: +ata-none+, +ata-disk+, +ata-drive+"
  (declare (type ata c) (type u32 u))
  (ad-kind (dv c u)))

(defun ata-written (c u)
  "the blocks the device at unit U has written to its overlay"
  (declare (type ata c) (type u32 u))
  (blk-written (ad-med (dv c u))))

;;; ---- the data phases ---------------------------------------------------------------------------

(defun take8 (d)
  "the next byte of the data to the host; LEFT is above 0"
  (declare (type atad d))
  (when (and (>= (ad-pos d) (ad-fill d)) (= (ad-src d) 1))
    (blk-read (ad-med d) (ad-lba d) (ad-buf d))
    (setf (ad-lba d) (+ (ad-lba d) 1) (ad-pos d) 0 (ad-fill d) (ad-bs d)))
  (let ((b (if (< (ad-pos d) (ad-fill d)) (mem-read 8 (+ (ad-buf d) (ad-pos d))) 0)))
    (declare (type u32 b))
    (setf (ad-pos d) (+ (ad-pos d) 1) (ad-left d) (- (ad-left d) 1))
    b))

(defun put8 (d b)
  "the next byte of the data from the host, a block to the medium at each BS when the data is the medium's (SRC 1);
   else (a PACKET command's parameter list, atapi.lisp) the buffer keeps it; LEFT is above 0"
  (declare (type atad d) (type u32 b))
  (mem-write 8 (+ (ad-buf d) (ad-pos d)) b)
  (setf (ad-pos d) (+ (ad-pos d) 1) (ad-left d) (- (ad-left d) 1))
  (when (and (= (ad-pos d) (ad-bs d)) (= (ad-src d) 1))
    (blk-write (ad-med d) (ad-lba d) (ad-buf d))
    (setf (ad-lba d) (+ (ad-lba d) 1) (ad-pos d) 0))
  nil)

(defun next-drq (d)
  "the next PIO DRQ block: a full one or the rest; a PACKET command's byte count to LBA Mid and High"
  (declare (type atad d))
  (setf (ad-drq d) (min (ad-block d) (ad-left d)))
  (when (= (ad-cmd d) #xA0)
    (setf (ad-lba1 d) (logand (ad-drq d) #xFF) (ad-lba2 d) (ash (ad-drq d) -8)
          (ad-count d) (if (= (ad-phase d) +ph-in+) 2 0)))
  nil)

(defun start-in (c d)
  "a PIO data-in phase of LEFT bytes: the first DRQ block, its interrupt ([ATA6] 9.5)"
  (declare (type ata c) (type atad d))
  (setf (ad-phase d) +ph-in+)
  (next-drq d)
  (setf (ad-status d) (logior (ready d) +st-drq+) (ad-intpend d) 1)
  (irq-update c))

(defun start-out (c d)
  "a PIO data-out phase of LEFT bytes: the first DRQ block, with no interrupt ([ATA6] 9.6)"
  (declare (type ata c) (type atad d))
  (setf (ad-phase d) +ph-out+ (ad-pos d) 0)
  (next-drq d)
  (setf (ad-status d) (logior (ready d) +st-drq+)))

(defun start-dma (c d dir)
  "a DMA phase of LEFT bytes, DIR +ata-dma-in+ or +ata-dma-out+: DRQ set, the DMA engine's turn ([ATA6] 9.7)"
  (declare (type ata c) (type atad d) (type u32 dir))
  (setf (ad-phase d) (if (= dir +ata-dma-in+) +ph-dma-in+ +ph-dma-out+)
        (ad-status d) (logior (ready d) +st-drq+))
  (when (= dir +ata-dma-out+) (setf (ad-pos d) 0))
  (bm-run c))

(defun data-end (c d)
  "LEFT reached 0: the command's end. A PIO data-in command ends with no interrupt ([ATA6] 6.3)"
  (declare (type ata c) (type atad d))
  (cond ((= (ad-cmd d) #xA0) (packet-end c d))
        ((= (ad-phase d) +ph-in+) (setf (ad-phase d) +ph-idle+ (ad-status d) (ready d)))
        (t (done c d (ready d))))
  nil)

(defun block-done (c d)
  "a PIO DRQ block moved: the next one with its interrupt, or the command's end"
  (declare (type ata c) (type atad d))
  (if (> (ad-left d) 0)
      (progn (next-drq d) (setf (ad-intpend d) 1) (irq-update c))
      (data-end c d))
  nil)

(defun data-read (c d)
  "a 16-bit read of the Data register: the next two bytes of the DRQ block (the odd last byte of a PACKET
   command's data with a pad of 0 above it)"
  (declare (type ata c) (type atad d))
  (if (/= (ad-phase d) +ph-in+)
      (progn (dev-refuse c +rf-data-read+ "ata: a read of the Data register with no data to the host (DRQ clear): it"
                         " reads 0")
             0)
      (let ((lo (take8 d)) (hi 0))
        (declare (type u32 lo hi))
        (setf (ad-drq d) (- (ad-drq d) 1))
        (when (> (ad-drq d) 0)
          (setq hi (take8 d))
          (setf (ad-drq d) (- (ad-drq d) 1)))
        (when (= (ad-drq d) 0) (block-done c d))
        (logior lo (ash hi 8)))))

(defun data-write (c d v)
  "a 16-bit write of the Data register: two bytes of the DRQ block or of the command packet"
  (declare (type ata c) (type atad d) (type u32 v))
  (cond ((= (ad-phase d) +ph-packet+)
         (setf (aref (ad-cdb d) (ad-pos d)) (logand v #xFF)
               (aref (ad-cdb d) (+ (ad-pos d) 1)) (logand (ash v -8) #xFF)
               (ad-pos d) (+ (ad-pos d) 2))
         (when (>= (ad-pos d) 12) (packet-run c d)))
        ((= (ad-phase d) +ph-out+)
         ;; two bytes, or one for a PACKET command's odd last byte (its pad above dropped), as DATA-READ
         (put8 d (logand v #xFF))
         (setf (ad-drq d) (- (ad-drq d) 1))
         (when (> (ad-drq d) 0)
           (put8 d (logand (ash v -8) #xFF))
           (setf (ad-drq d) (- (ad-drq d) 1)))
         (when (= (ad-drq d) 0) (block-done c d)))
        (t (dev-refuse c +rf-data-write+ "ata: a write of the Data register with no data from the host (DRQ clear):"
                       " dropped")))
  nil)

;;; ---- DMA: the engine's side of the device's data phase -----------------------------------------

(defun ata-dma-dir (c)
  "the selected device's DMA phase: +ata-dma-in+ (to memory), +ata-dma-out+ (from memory) or +ata-dma-none+"
  (declare (type ata c))
  (let ((d (dv c (ata-sel c))))
    (cond ((= (ad-phase d) +ph-dma-in+) +ata-dma-in+)
          ((= (ad-phase d) +ph-dma-out+) +ata-dma-out+)
          (t +ata-dma-none+))))

(defun ata-dma-left (c)
  "the bytes the selected device's DMA phase still moves (0 with none)"
  (declare (type ata c))
  (let ((d (dv c (ata-sel c))))
    (if (= (ata-dma-dir c) +ata-dma-none+) 0 (ad-left d))))

(defun dma-end (c d)
  (declare (type ata c) (type atad d))
  (when (= (ad-left d) 0)
    (if (= (ad-cmd d) #xA0) (packet-end c d) (done c d (ready d))))
  nil)

(defun ata-dma-in (c ea n)
  "up to N bytes of the selected device's DMA data-in phase to the flat space at EA -> the bytes moved: N, or what
   the phase still had (the device drops DMARQ after its last byte, which completes the command), 0 with no such
   phase"
  (declare (type ata c) (type u32 ea n))
  (let* ((d (dv c (ata-sel c))) (k (if (= (ad-phase d) +ph-dma-in+) (min n (ad-left d)) 0)))
    (declare (type u32 k))
    (dotimes (i k) (mem-write 8 (+ ea i) (take8 d)))
    (when (> k 0) (dma-end c d))
    k))

(defun ata-dma-out (c ea n)
  "up to N bytes at flat EA to the selected device's DMA data-out phase -> the bytes moved, as ATA-DMA-IN"
  (declare (type ata c) (type u32 ea n))
  (let* ((d (dv c (ata-sel c))) (k (if (= (ad-phase d) +ph-dma-out+) (min n (ad-left d)) 0)))
    (declare (type u32 k))
    (dotimes (i k) (put8 d (mem-read 8 (+ ea i))))
    (when (> k 0) (dma-end c d))
    k))

(defconstant +ata-no-byte+ #xFFFFFFFF)

;; a byte at a time, for a machine whose memory is not the flat space (the PS3's XDR, behind its IOC): the engine
;; places each byte itself
(defun ata-dma-get8 (c)
  "the next byte of the selected device's DMA data-in phase -> the byte, or +ata-no-byte+ with no such phase (nothing
   moved); its last byte completes the command, as ATA-DMA-IN's"
  (declare (type ata c))
  (let ((d (dv c (ata-sel c))))
    (if (and (= (ad-phase d) +ph-dma-in+) (> (ad-left d) 0))
        (let ((b (take8 d)))
          (declare (type u32 b))
          (dma-end c d)
          b)
        +ata-no-byte+)))

(defun ata-dma-put8 (c v)
  "byte V to the selected device's DMA data-out phase -> 1, or 0 with no such phase (dropped); its last byte
   completes the command, as ATA-DMA-OUT's"
  (declare (type ata c) (type u32 v))
  (let ((d (dv c (ata-sel c))))
    (if (and (= (ad-phase d) +ph-dma-out+) (> (ad-left d) 0))
        (progn (put8 d (logand v #xFF)) (dma-end c d) 1)
        0)))

;;; ---- IDENTIFY ----------------------------------------------------------------------------------

(defun id-put (d w v)
  "word W of the identify data, as the Data register gives it: its low byte first"
  (declare (type atad d) (type u32 w v))
  (mem-write 16 (+ (ad-buf d) (* 2 w)) v :le)
  nil)

(defmacro id-ascii (d w s n)
  "the ASCII string S, padded with spaces to N characters (N even), at words W on: each word's first character in
   bits 15:8 ([ATA6] 3.2.9)"
  (let ((forms nil))
    (dotimes (k (floor n 2))
      (let ((hi (if (< (* 2 k) (length s)) (char-code (char s (* 2 k))) 32))
            (lo (if (< (+ (* 2 k) 1) (length s)) (char-code (char s (+ (* 2 k) 1))) 32)))
        (push `(id-put ,d ,(+ w k) ,(+ (* 256 hi) lo)) forms)))
    `(progn ,@(nreverse forms) nil)))

(defun id-start (d)
  "the identify data: 256 words of 0"
  (declare (type atad d))
  (dotimes (i 512) (mem-write 8 (+ (ad-buf d) i) 0))
  nil)

(defun id-end (c d)
  "the integrity word ([ATA6] 8.15.61: signature A5h, the checksum that makes the 512 bytes sum to 0), then the 512
   bytes as a PIO data-in phase"
  (declare (type ata c) (type atad d))
  (let ((sum #xA5))
    (declare (type u32 sum))
    (dotimes (i 510) (setq sum (logand (+ sum (mem-read 8 (+ (ad-buf d) i))) #xFF)))
    (id-put d 255 (logior #xA5 (ash (logand (- 256 sum) #xFF) 8))))
  (setf (ad-left d) 512 (ad-pos d) 0 (ad-fill d) 512 (ad-src d) 0 (ad-block d) 512)
  (start-in c d))

(defun id-reset-result (c d)
  "word 93 ([ATA6] 8.15.49): bits 15:13 011b (an 80-conductor cable: hosts may use Ultra DMA above 2); Device 0's
   result in bits 7:0 (a jumper, diagnostics passed, Device 1's PDIAG- and DASP- seen when it is there, answering
   for it when it is not), Device 1's in bits 12:8 (a jumper, PDIAG- asserted)"
  (declare (type ata c) (type atad d))
  (if (= (ad-unit d) 0)
      (logior #x600B (if (= (ad-kind (ata-d1 c)) +ata-none+) #x40 #x30))
      #x6B00))

(defun id-modes (d)
  "words 53 and 62-68, 88: the transfer modes (PIO 3 and 4, Multiword DMA 0-2, Ultra DMA 0-5) and the ones selected"
  (declare (type atad d))
  (id-put d 53 #x0006)                       ; words 64-70 and 88 valid
  (id-put d 63 (logior #x0007 (ad-mdma d)))
  (id-put d 64 #x0003)
  (id-put d 65 120) (id-put d 66 120) (id-put d 67 120) (id-put d 68 120)
  (id-put d 80 #x0078)                       ; ATA-3 to ATA/ATAPI-6
  (id-put d 81 #x0019)                       ; ATA/ATAPI-6 T13 1410D revision 3a
  (id-put d 88 (logior #x003F (ad-udma d)))
  nil)

(defun identify-disk (c d)
  "IDENTIFY DEVICE ([ATA6] 8.15, table 27)"
  (declare (type ata c) (type atad d))
  (id-start d)
  ;; word 0: an ATA device, fixed
  (if (= (ad-unit d) 0) (id-ascii d 10 "XSPE-ATA-0" 20) (id-ascii d 10 "XSPE-ATA-1" 20))
  (id-ascii d 23 "1.0" 8)
  (id-ascii d 27 "xspe ATA disk" 40)
  (id-put d 47 (logior #x8000 +max-mult+))
  (id-put d 49 #x0B00)                       ; IORDY, LBA, DMA
  (id-put d 50 #x4000)
  (id-put d 59 (if (= (ad-mult d) 0) 0 (logior #x100 (ad-mult d))))
  (let ((n28 (min (ad-blocks d) +lba28-max+)))
    (id-put d 60 (logand n28 #xFFFF))
    (id-put d 61 (ash n28 -16)))
  (id-modes d)
  ;; CHS ([ATA5] 6.2.1): the default translation in words 1, 3, 6; the current one in words 53 bit 0, 54-58
  (id-put d 1 (chs-def-cyls d)) (id-put d 3 (chs-def-heads d)) (id-put d 6 (chs-def-spt d))
  (when (= (ad-chs d) 1)
    (let ((n (* (chs-cur-cyls d) (ad-heads d) (ad-spt d))))
      (declare (type u32 n))
      (id-put d 53 #x0007)
      (id-put d 54 (chs-cur-cyls d)) (id-put d 55 (ad-heads d)) (id-put d 56 (ad-spt d))
      (id-put d 57 (logand n #xFFFF)) (id-put d 58 (ash n -16))))
  (id-put d 82 #x4008) (id-put d 85 #x4008)  ; NOP, Power Management
  (id-put d 83 #x7400) (id-put d 86 #x3400)  ; FLUSH CACHE EXT, FLUSH CACHE, 48-bit
  (id-put d 84 #x4000) (id-put d 87 #x4000)
  (id-put d 93 (id-reset-result c d))
  (dotimes (k 4) (id-put d (+ 100 k) (logand (ash (ad-blocks d) (* -16 k)) #xFFFF)))
  (id-end c d))

;;; ---- the disk's commands -----------------------------------------------------------------------

(defun cmd-lba (d ext)
  "the command's LBA: 28 bits (EXT 0), or 48 from the FIFO (1)"
  (declare (type atad d) (type u32 ext))
  (if (= ext 1)
      (logior (ash (ad-lba2p d) 40) (ash (ad-lba1p d) 32) (ash (ad-lba0p d) 24)
              (ash (ad-lba2 d) 16) (ash (ad-lba1 d) 8) (ad-lba0 d))
      (logior (ash (logand (ad-devr d) 15) 24) (ash (ad-lba2 d) 16) (ash (ad-lba1 d) 8) (ad-lba0 d))))

(defun cmd-count (d ext)
  "the command's sector count: 0 is 256 (EXT 0) or 65536 (EXT 1)"
  (declare (type atad d) (type u32 ext))
  (let ((n (if (= ext 1) (logior (ash (ad-countp d) 8) (ad-count d)) (ad-count d))))
    (declare (type u32 n))
    (if (= n 0) (if (= ext 1) 65536 256) n)))

(defun range-ok (d lba n ext)
  "sectors LBA to LBA + N - 1 within the capacity a 28-bit (EXT 0) or 48-bit command reaches ([ATA6] 6.2.2)"
  (declare (type atad d) (type u64 lba n) (type u32 ext))
  (<= (+ lba n) (if (= ext 1) (ad-blocks d) (min (ad-blocks d) +lba28-max+))))

(defun lba-mode-p (d)
  "the Device register's LBA bit: set, the command's address is an LBA; clear, a CHS address ([ATA5] 6.2)"
  (declare (type atad d))
  (logbitp 6 (ad-devr d)))

(defun chs-ok (d)
  "the CHS address in the task file within the current translation ([ATA5] 6.2.2 item 2)"
  (declare (type atad d))
  (let ((cyl (logior (ash (ad-lba2 d) 8) (ad-lba1 d))) (h (logand (ad-devr d) 15)) (s (ad-lba0 d)))
    (declare (type u32 cyl h s))
    (and (< cyl (chs-cur-cyls d)) (< h (ad-heads d)) (>= s 1) (<= s (ad-spt d)))))

(defun chs-lba (d)
  "the LBA of the CHS address in the task file: ((cylinder x heads) + head) x sectors + sector - 1 ([ATA5] 6.2); 0
   for an address outside the current translation, which the command refuses (CHS-OK)"
  (declare (type atad d))
  (let ((cyl (logior (ash (ad-lba2 d) 8) (ad-lba1 d))) (h (logand (ad-devr d) 15)) (s (ad-lba0 d)))
    (declare (type u32 cyl h s))
    (if (chs-ok d) (- (+ (* (+ (* cyl (ad-heads d)) h) (ad-spt d)) s) 1) 0)))

(defun recalibrate (c d)
  "RECALIBRATE ([ATA3] 7.20): no seek to do; the normal outputs: cylinder 0, head 0 and sector 1 in CHS addressing,
   all 0 in LBA addressing"
  (declare (type ata c) (type atad d))
  (setf (ad-lba2 d) 0 (ad-lba1 d) 0 (ad-lba0 d) (if (lba-mode-p d) 0 1)
        (ad-devr d) (logand (ad-devr d) #xF0))
  (done c d (ready d)))

(defun init-params (c d)
  "INITIALIZE DEVICE PARAMETERS ([ATA5] 8.16): Sector Count the sectors a track, Device bits 3:0 the last head. A
   translation with no whole cylinder is aborted: word 53 bit 0 cleared, media access ends with IDNF (8.16.8)"
  (declare (type ata c) (type atad d))
  (let ((s (ad-count d)) (h (+ (logand (ad-devr d) 15) 1)))
    (declare (type u32 s h))
    (setf (ad-spt d) s (ad-heads d) h)
    (if (= (chs-cyls d h s) 0)
        (progn (setf (ad-chs d) 0) (fail c d +er-abrt+))
        (progn (setf (ad-chs d) 1) (done c d (ready d)))))
  nil)

(defmacro one-of (v &rest codes)
  "1 when V is one of CODES, else 0"
  `(if (or ,@(mapcar (lambda (k) `(= ,v ,k)) codes)) 1 0))

(defun disk-rw (c d v)
  "READ/WRITE SECTOR(S), MULTIPLE, DMA and their EXT forms, READ VERIFY SECTOR(S) (EXT), SEEK"
  (declare (type ata c) (type atad d) (type u32 v))
  (let* ((ext (one-of v #x24 #x29 #x25 #x34 #x39 #x35 #x42))
         (multiple (one-of v #xC4 #x29 #xC5 #x39))
         (out (one-of v #x30 #x34 #xC5 #x39 #xCA #x35))
         (dma (one-of v #xC8 #x25 #xCA #x35))
         (nodata (one-of v #x40 #x42 #x70))
         (chs (if (lba-mode-p d) 0 1))
         (lba (if (= chs 1) (chs-lba d) (cmd-lba d ext)))
         (n (if (= v #x70) 1 (cmd-count d ext))))
    (declare (type u32 ext multiple out dma nodata chs) (type u64 lba n))
    (cond ((and (= chs 1) (= ext 1))
           (dev-refuse c +rf-chs+ "ata: a 48-bit command with the Device register's LBA bit clear is aborted: [ATA6]"
                       " gives it an LBA only")
           (fail c d +er-abrt+))
          ((and (= multiple 1) (= (ad-mult d) 0)) (fail c d +er-abrt+))   ; [ATA6] 8.30.8
          ((= (ad-chs d) 0) (fail c d +er-idnf+))                         ; no valid translation ([ATA5] 8.16.8)
          ((and (= chs 1) (not (chs-ok d))) (fail c d +er-idnf+))         ; [ATA5] 6.2.2 item 2
          ((not (range-ok d lba n ext)) (fail c d +er-idnf+))
          ((and (= out 1) (not (blk-writable-p (ad-med d))))
           (dev-refuse c +rf-no-overlay+ "ata: a write to the disk at unit " (udec (ad-unit d))
                       " with no write overlay (ATA-SET-OVERLAY) is aborted")
           (fail c d +er-abrt+))
          (t
           (setf (ad-power d) #xFF (ad-lba d) lba (ad-left d) (* n 512) (ad-pos d) 0 (ad-fill d) 0 (ad-src d) 1
                 (ad-block d) (* 512 (if (= multiple 1) (ad-mult d) 1)))
           (cond ((= nodata 1) (done c d (ready d)))
                 ((= dma 1) (start-dma c d (if (= out 1) +ata-dma-out+ +ata-dma-in+)))
                 ((= out 1) (start-out c d))
                 (t (start-in c d))))))
  nil)

(defun set-multiple (c d)
  "SET MULTIPLE MODE ([ATA6] 8.49): 0 turns READ/WRITE MULTIPLE off; 1, 2, 4, 8 or 16 sectors a block"
  (declare (type ata c) (type atad d))
  (let ((n (ad-count d)))
    (declare (type u32 n))
    (if (and (<= n +max-mult+) (= (logand n (- n 1)) 0))
        (progn (setf (ad-mult d) n) (done c d (ready d)))
        (fail c d +er-abrt+)))
  nil)

(defun set-features (c d)
  "SET FEATURES ([ATA6] 8.46): 03h, the transfer mode of table 45; another subcommand is aborted, said once"
  (declare (type ata c) (type atad d))
  (let ((f (ad-feat d)) (m (ad-count d)))
    (declare (type u32 f m))
    (cond ((/= f 3)
           (dev-refuse c +rf-features+ "ata: SET FEATURES subcommand " (hex f 2) "h is not implemented: aborted (only"
                       " 03h, the transfer mode, is)")
           (fail c d +er-abrt+))
          ((or (<= m 1) (and (>= m 8) (<= m 12))) (done c d (ready d)))            ; PIO default, PIO 0-4
          ((and (>= m #x20) (<= m #x22))                                            ; Multiword DMA 0-2
           (setf (ad-mdma d) (ash #x100 (- m #x20)) (ad-udma d) 0)
           (done c d (ready d)))
          ((and (>= m #x40) (<= m #x45))                                            ; Ultra DMA 0-5
           (setf (ad-udma d) (ash #x100 (- m #x40)) (ad-mdma d) 0)
           (done c d (ready d)))
          (t (fail c d +er-abrt+))))
  nil)

(defun power-cmd (c d v)
  "the Power Management commands ([ATA6] 6.11, 8.7, 8.17, 8.18, 8.50, 8.52, 8.53)"
  (declare (type ata c) (type atad d) (type u32 v))
  (when (and (or (= v #xE2) (= v #xE3)) (/= (ad-count d) 0))
    (dev-refuse c +rf-timer+ "ata: the Standby timer (" (udec (ad-count d)) ") is kept and never expires: the"
                " device's time is not described"))
  (case v
    ((#xE0 #xE2) (setf (ad-power d) 0) (done c d (ready d)))           ; STANDBY (IMMEDIATE)
    ((#xE1 #xE3) (setf (ad-power d) #x80) (done c d (ready d)))        ; IDLE (IMMEDIATE)
    (#xE5 (setf (ad-count d) (ad-power d)) (done c d (ready d)))       ; CHECK POWER MODE
    (t (done c d (ready d)) (setf (ad-sleep d) 1)))                    ; SLEEP
  nil)

(defun not-described (c d v bit)
  "a command the device does not describe: aborted, said once with its code"
  (declare (type ata c) (type atad d) (type u32 v bit))
  (setf (ata-unknown c) (+ (ata-unknown c) 1))
  (when (= bit +rf-disk-cmd+)
    (dev-refuse c +rf-disk-cmd+ "ata: the disk's command " (hex v 2) "h is not described: aborted (ABRT); later"
                " ones counted"))
  (when (= bit +rf-drive-cmd+)
    (dev-refuse c +rf-drive-cmd+ "ata: the drive's ATA command " (hex v 2) "h is not described: aborted (ABRT);"
                " later ones counted"))
  (fail c d +er-abrt+))

(defun disk-command (c d v)
  "the disk's commands ([ATA6] 6.4.1, clause 8)"
  (declare (type ata c) (type atad d) (type u32 v))
  (case v
    ((#x20 #x24 #xC4 #x29 #x30 #x34 #xC5 #x39 #xC8 #x25 #xCA #x35 #x40 #x42 #x70) (disk-rw c d v))
    (#xEC (identify-disk c d))
    (#xEF (set-features c d))
    (#xC6 (set-multiple c d))
    ((#xE7 #xEA) (done c d (ready d)))                                  ; FLUSH CACHE (EXT): no cache
    ((#xE0 #xE1 #xE2 #xE3 #xE5 #xE6) (power-cmd c d v))
    (#x00 (fail c d +er-abrt+))                                         ; NOP: always aborted ([ATA6] 8.22)
    ((#x08 #xA0 #xA1) (fail c d +er-abrt+))       ; the PACKET set's: aborted by a device without it (8.9.6, 8.16.6)
    (#x91 (init-params c d))                                            ; INITIALIZE DEVICE PARAMETERS ([ATA5] 8.16)
    (#x10 (recalibrate c d))                                            ; RECALIBRATE ([ATA3] 7.20)
    (t (not-described c d v +rf-disk-cmd+)))
  nil)

;;; ---- the registers -----------------------------------------------------------------------------

(defun dropping-p (c)
  "is the selected device there and busy, or with DRQ set: a write of the task file is lost ([ATA6] table 16)"
  (declare (type ata c))
  (let ((d (dv c (ata-sel c))))
    (and (/= (ad-kind d) +ata-none+) (or (busy-p d) (drq-p d)))))

(defun answering (c)
  "the device that a read of registers 1-6 is answered by: the selected one, Device 0's disk for an absent Device 1
   ([ATA6] 9.16.1, table 18)"
  (declare (type ata c))
  (if (and (= (ata-sel c) 1) (= (ad-kind (ata-d1 c)) +ata-none+) (= (ad-kind (ata-d0 c)) +ata-disk+))
      (ata-d0 c)
      (dv c (ata-sel c))))

(defun tf-answer (c v)
  "V, what the answering device's register holds, or its Status while it is busy ([ATA6] table 16), 0 where there is none"
  (declare (type ata c) (type u32 v))
  (let ((d (answering c)))
    (cond ((= (ad-kind d) +ata-none+) 0) ((busy-p d) (ad-status d)) (t v))))

(defun device-answer (c)
  "the Device register; Device 0 gives an absent Device 1's, busy or not"
  (declare (type ata c))
  (let ((d (answering c)))
    (if (= (ad-kind (dv c (ata-sel c))) (ad-kind d)) (tf-answer c (ad-devr d)) (logior (ad-devr d) #x10))))

(defun status-answer (c)
  "the selected device's Status, 0 where there is none"
  (declare (type ata c))
  (let ((d (dv c (ata-sel c))))
    (if (= (ad-kind d) +ata-none+) 0 (ad-status d))))

(defun status-take (c)
  "a read of Status: it ends the pending interrupt of a device that is not busy ([ATA6] 7.15)"
  (declare (type ata c))
  (let ((d (dv c (ata-sel c))))
    (unless (or (= (ad-kind d) +ata-none+) (busy-p d))
      (setf (ad-intpend d) 0)
      (irq-update c)))
  (status-answer c))

(defun tf-takers (c reg)
  "the devices that take a write of register REG (1-6), a bit each: those there, unless busy or, selected, with DRQ set
   ([ATA6] 7.1, tables 15 and 16). What the selected one loses is refused; HOB goes to 0"
  (declare (type ata c) (type u32 reg))
  (setf (ata-ctl c) (logand (ata-ctl c) (lognot +ctl-hob+)))
  (let ((takers 0))
    (declare (type u32 takers))
    (dotimes (u 2)
      (let ((d (dv c u)))
        (unless (or (= (ad-kind d) +ata-none+) (busy-p d) (and (= u (ata-sel c)) (drq-p d)))
          (setq takers (logior takers (ash 1 u))))))
    (when (dropping-p c)
      (dev-refuse c +rf-tf-busy+ "ata: a write of register " (udec reg) " while the selected device is busy or has"
                  " DRQ set is dropped ([ATA6] table 16: a malfunction of the host)"))
    takers))

(defmacro tf-held (now before)
  "register NOW of the answering device, or its previous content BEFORE while HOB is set ([ATA6] 6.20)"
  `(tf-answer c (if (logbitp 7 (ata-ctl c)) (,before (answering c)) (,now (answering c)))))

(defmacro tf-store (reg now before)
  "V to register NOW, number REG, of each device that takes it, what it held to BEFORE"
  `(let ((takers (tf-takers c ,reg)))
     (declare (type u32 takers))
     (dotimes (u 2)
       (when (logbitp u takers)
         (let ((d (dv c u))) (setf (,before d) (,now d) (,now d) v))))))

(defun command-write (c v)
  "a write of the Command register ([ATA6] 7.4): the selected device's command, EXECUTE DEVICE DIAGNOSTIC both's"
  (declare (type ata c) (type u32 v))
  (setf (ata-ctl c) (logand (ata-ctl c) (lognot +ctl-hob+)))
  (let ((d (dv c (ata-sel c))))
    (cond ((and (= (ad-kind d) +ata-none+) (/= v #x90)) nil)               ; no device takes it ([ATA6] 9.16.1)
          ((and (= (ad-kind d) +ata-drive+) (= v #x08)) (device-reset c d)) ; taken busy or asleep (8.9.7)
          ((and (/= (ad-kind d) +ata-none+) (or (busy-p d) (drq-p d)))
           (dev-refuse c +rf-cmd-busy+ "ata: a command (" (hex v 2) "h) written while the device is busy or has DRQ"
                       " set is dropped ([ATA6] 7.4.3)"))
          ((and (/= (ad-kind d) +ata-none+) (= (ad-sleep d) 1))
           (dev-refuse c +rf-sleep+ "ata: a command (" (hex v 2) "h) to a device in Sleep is dropped: a reset wakes"
                       " it ([ATA6] 6.11.1)"))
          ((= v #x90) (diagnose c))
          (t (setf (ad-intpend d) 0 (ad-err d) 0 (ad-cmd d) v
                   (ad-status d) (logand (ad-status d) (lognot +st-err+)))
             (irq-update c)
             (if (= (ad-kind d) +ata-disk+) (disk-command c d v) (drive-command c d v)))))
  nil)

;; the 8-bit registers of the channel; the Data register's 16 bits stand below
(defdevice ata :size 16 :width 8 :state (ata c :declared t))
(defdevreg ata err 1 :access :ro :read (tf-answer c (ad-err (answering c))))
(defdevreg ata feat 1 :access :wo :keep 0 :write ((tf-store 1 ad-feat ad-featp)))
(defdevreg ata count 2 :keep 0 :read (tf-held ad-count ad-countp) :write ((tf-store 2 ad-count ad-countp)))
(defdevreg ata lba0 3 :keep 0 :read (tf-held ad-lba0 ad-lba0p) :write ((tf-store 3 ad-lba0 ad-lba0p)))
(defdevreg ata lba1 4 :keep 0 :read (tf-held ad-lba1 ad-lba1p) :write ((tf-store 4 ad-lba1 ad-lba1p)))
(defdevreg ata lba2 5 :keep 0 :read (tf-held ad-lba2 ad-lba2p) :write ((tf-store 5 ad-lba2 ad-lba2p)))
;; a write that the selected device takes moves the selection
(defdevreg ata device 6 :keep 0 :read (device-answer c)
  :write ((tf-store 6 ad-devr ad-devr)
          (unless (dropping-p c)
            (setf (ata-sel c) (ldb (byte 1 4) v))
            (irq-update c))))
(defdevreg ata status 7 :access :ro :read (status-take c) :read-acts t)
(defdevreg ata command 7 :access :wo :keep 0 :write ((command-write c v)))
(defdevreg ata altstatus 8 :access :ro :read (status-answer c))
(defdevreg ata control 8 :access :wo :place (ata-ctl c) :keep #x86 :write ((srst c v old) (irq-update c)))
(define-device-access ata :read tf-read :write tf-write)

(defun reg-refuse (c reg size)
  (declare (type ata c) (type u32 reg size))
  (dev-refuse c +rf-reg+ "ata: a register access of " (udec size) " bytes at offset " (udec reg)
              " is refused (registers 1-8 take 8-bit accesses; offset 9, the Device Address register, is"
              " obsolete): it reads 0, a write is dropped")
  nil)

(defun data8-refuse (c)
  (declare (type ata c))
  (dev-refuse c +rf-data8+ "ata: an 8-bit access of the Data register is refused: it reads 0, a write is dropped")
  nil)

(defun ata-read (c reg size)
  "a read of SIZE bytes (1, 2, 4) at register offset REG"
  (declare (type ata c) (type u32 reg size))
  (let ((d (dv c (ata-sel c))))
    (cond ((= reg 0)
           (cond ((= (ad-kind d) +ata-none+) 0)
                 ((= size 2) (data-read c d))
                 ((= size 4) (let ((lo (data-read c d))) (declare (type u32 lo)) (logior lo (ash (data-read c d) 16))))
                 (t (data8-refuse c) 0)))
          ((and (<= reg 8) (= size 1)) (tf-read c reg))
          (t (reg-refuse c reg size) 0))))

(defun ata-write (c reg size v)
  "a write of SIZE bytes (1, 2, 4) of V at register offset REG"
  (declare (type ata c) (type u32 reg size v))
  (let ((d (dv c (ata-sel c))))
    (cond ((= reg 0)
           (cond ((= (ad-kind d) +ata-none+) nil)
                 ((= size 2) (data-write c d (logand v #xFFFF)))
                 ((= size 4) (data-write c d (logand v #xFFFF)) (data-write c d (ash v -16)))
                 (t (data8-refuse c))))
          ((and (<= reg 8) (= size 1)) (tf-write c reg (logand v #xFF)))
          (t (reg-refuse c reg size))))
  nil)
