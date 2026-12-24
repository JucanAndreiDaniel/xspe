;;;; atapi.lisp - an ATAPI DVD-ROM drive on the channel: the PACKET command set, its packet commands, its sense data.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The drive implements [ATA6]'s PACKET Command feature set (6.8) and
;;;; answers its packets as [MMC5] (T10/1675-D revision 4) describes a
;;;; DVD-ROM drive with a single-session DVD-ROM disc; INQUIRY's and REQUEST
;;;; SENSE's data are SPC-3's *(unverified: SPC-3 is not on the server; each
;;;; field was checked against [FBSDCAM] scsi_all.h's struct
;;;; scsi_inquiry_data and struct scsi_sense_data_fixed)*.
;;;;
;;;; - Its ATA commands ([ATA6] 6.4.2): IDENTIFY PACKET DEVICE (8.16),
;;;;   PACKET (8.23), DEVICE RESET (8.9: the signature with DEV kept, Error
;;;;   01h, Status 00h, no interrupt, taken also while busy or asleep),
;;;;   EXECUTE DEVICE DIAGNOSTIC and SET FEATURES (ata.lisp), NOP and
;;;;   IDENTIFY DEVICE and READ SECTOR(S) (aborted, the last two with the
;;;;   signature, 8.15.5.2, 9.12), FLUSH CACHE, CHECK POWER MODE, IDLE
;;;;   IMMEDIATE, STANDBY IMMEDIATE, SLEEP (6.11); the commands 6.4.2
;;;;   prohibits for a PACKET device are aborted. Any other is aborted, said
;;;;   once with its code.
;;;; - PACKET (8.23, 9.8): Features bit 0 asks for DMA; OVL (bit 1, an
;;;;   overlapped command) is aborted, said once: overlap is not described.
;;;;   The byte count limit is LBA Mid and High (FFFFh taken as FFFEh). The
;;;;   drive takes the 12-byte packet with DRQ set and interrupt reason 01h
;;;;   (C/D), with no interrupt (IDENTIFY PACKET DEVICE word 0 bits 6:5:
;;;;   10b), then runs it. Data to the host moves by PIO in DRQ blocks of the
;;;;   limit at most (an even count but for the last), each with its byte
;;;;   count in LBA Mid and High, interrupt reason 02h (I/O) and the pending
;;;;   interrupt; or by DMA. The end: Status 40h, interrupt reason 03h, the
;;;;   pending interrupt; CHECK CONDITION: Status 41h (CHK), Error's bits
;;;;   7:4 the sense key, with ABRT for ILLEGAL REQUEST (8.23.6). A limit of
;;;;   0 takes word 125's value (8.16.46), which a machine sets for its drive
;;;;   (ATA-SET-BCL0); while it is 0, a limit of 0 for a command with data
;;;;   aborts the command at the ATA level (Error 04h).
;;;; - Sense ([MMC5] annex F, [FBSDCAM]): a new packet but REQUEST SENSE
;;;;   clears the sense data; REQUEST SENSE returns 18 bytes of fixed format
;;;;   (70h) and clears them. A unit attention (29h after a power-on, a
;;;;   hardware reset or SRST, [MMC5] 4.1.5.2-4.1.5.3 and B.3.1; 28h after a
;;;;   new disc) fails the next packet but INQUIRY, REQUEST SENSE, GET
;;;;   CONFIGURATION and GET EVENT STATUS NOTIFICATION ([MMC5] 4.1.6.1),
;;;;   once; REQUEST SENSE reports it and clears it.
;;;; - The packets: TEST UNIT READY, REQUEST SENSE, INQUIRY (36 bytes:
;;;;   type 05h, removable, version 05h, response data format 2; EVPD or a
;;;;   page refused as INVALID FIELD IN CDB), START STOP UNIT (LoEj opens and
;;;;   closes the tray; a power condition is refused, said once: the drive's
;;;;   power states are not described; Start alone is taken: the drive reads
;;;;   at once), PREVENT ALLOW MEDIUM REMOVAL, READ CAPACITY, READ (10), READ
;;;;   (12) (2048-byte blocks, LOGICAL BLOCK ADDRESS OUT OF RANGE past the
;;;;   disc), SEEK (10), READ TOC/PMA/ATIP formats 0 and 1 as [MMC5] tables
;;;;   482 and 487 fabricate them for a DVD-ROM (LBA, or MSF by table 641,
;;;;   at most 00:FF:3B:4A), READ DISC INFORMATION's standard disc
;;;;   information (6.22, table 376: one complete session of one track, no
;;;;   OPC table, the lead-in and lead-out addresses 0 as for a DVD-ROM).
;;;;   With no disc, or the tray open, the commands that read the disc
;;;;   answer NOT READY, MEDIUM NOT PRESENT (3Ah, ASCQ 01h tray closed, 02h
;;;;   open).
;;;; - GET CONFIGURATION (6.6): the Feature Header (the current profile
;;;;   DVD-ROM, 0010h, with a disc, else 0) and, by RT and the starting
;;;;   feature number, the descriptors of 5.3: Profile List (DVD-ROM, then
;;;;   CD-ROM, table 88), Core (ATAPI, DBE, version 2), Morphing (OCEvent,
;;;;   version 1), Removable Medium (a tray, Eject, Lock, no prevent
;;;;   jumper), Random Readable (2048-byte blocks, blocking 16) and DVD Read
;;;;   (version 1), the last two current with a disc.
;;;; - GET EVENT STATUS NOTIFICATION (6.7), polled only (Morphing's ASYNC
;;;;   0, as an ATAPI drive's): the media class (4, the one supported) with
;;;;   its event (NewMedia after a disc is loaded, reported once, else
;;;;   NoChg), the Media Present and Tray Open bits (table 291); a request
;;;;   with no class supported, NEA. Polled 0 is INVALID FIELD IN CDB, said
;;;;   once.
;;;; - MODE SELECT (10) ([MMC5] 6.12, [SPC3] 6.7-6.8): SP is INVALID FIELD
;;;;   IN CDB (no saved pages). PF 0 (a vendor specific list) is taken: a
;;;;   machine's drive may take one vendor page in it, of a set code and
;;;;   length (ATA-SET-VENDOR-PAGE), and keep its bytes (said once); any
;;;;   other PF 0 list is INVALID FIELD IN PARAMETER LIST, said once with its
;;;;   first 24 bytes ([SPC3] 6.7 item b). A list over the buffer's 2048 bytes PARAMETER LIST LENGTH
;;;;   ERROR, said once. The list comes from the host (PIO or DMA, as the
;;;;   data to the host goes, interrupt reason 00h), then [MMC5] 7.2: the
;;;;   header's Block Descriptor Length must be 0 (else INVALID FIELD IN
;;;;   PARAMETER LIST), a cut header or page is PARAMETER LIST LENGTH ERROR,
;;;;   and as the drive describes no mode page, any page is INVALID FIELD IN
;;;;   PARAMETER LIST (7.2.3.2.2), said once with its code and length.
;;;; - Any other packet (MODE SENSE, READ DISC STRUCTURE, ...) is not
;;;;   described: ILLEGAL REQUEST, INVALID COMMAND OPERATION CODE, said once
;;;;   with its code.

(in-package :dev.storage.ata)

(defconstant +sk-not-ready+ 2)
(defconstant +sk-illegal+ 5)
(defconstant +sk-unit-attention+ 6)

;;; ---- completion ---------------------------------------------------------------------------------

(defun packet-good (c d)
  "a packet's end with GOOD status: Status 40h, interrupt reason 03h (I/O, C/D), the pending interrupt"
  (declare (type ata c) (type atad d))
  (setf (ad-count d) 3)
  (done c d +st-drdy+))

(defun packet-check (c d key asc ascq)
  "CHECK CONDITION: the sense data, Error's sense key (with ABRT for ILLEGAL REQUEST), Status 41h"
  (declare (type ata c) (type atad d) (type u32 key asc ascq))
  (setf (ad-sense d) key (ad-asc d) asc (ad-ascq d) ascq (ad-count d) 3
        (ad-err d) (logior (ash key 4) (if (= key +sk-illegal+) +er-abrt+ 0)))
  (done c d (logior +st-drdy+ +st-err+)))

(defun packet-in (c d n src)
  "a packet's N bytes to the host: from the buffer (SRC 0) or the disc from LBA (SRC 1); by DMA or PIO"
  (declare (type ata c) (type atad d) (type u64 n) (type u32 src))
  (setf (ad-left d) n (ad-pos d) 0 (ad-src d) src (ad-fill d) (if (= src 1) 0 (ad-fill d)))
  (cond ((= n 0) (packet-good c d))
        ((= (ad-dma d) 1)
         (setf (ad-count d) 2)
         (start-dma c d +ata-dma-in+))
        ((= (ad-bcl d) 0)                                                   ; [ATA6] 8.16.46: word 125 is 0 too
         (setf (ad-count d) 3)
         (fail c d +er-abrt+))
        (t (setf (ad-block d) (if (and (> n (ad-bcl d)) (logbitp 0 (ad-bcl d))) (- (ad-bcl d) 1) (ad-bcl d)))
           (start-in c d)))
  nil)

(defun packet-out (c d n)
  "a packet's N bytes from the host into the buffer (at most its 2048), by DMA or PIO; PACKET-END runs the command
   on them. PIO ([ATA6] 8.23.5, 9.8): DRQ blocks of the byte count limit at most, each with its byte count in LBA
   Mid and High, interrupt reason 00h and the pending interrupt (I/O 0: to the device, 8.23's register
   description; 9.8's DP3 and DP4 text gives the reverse, against it)"
  (declare (type ata c) (type atad d) (type u64 n))
  (setf (ad-left d) n (ad-pos d) 0 (ad-src d) 0 (ad-fill d) 0)
  (cond ((= n 0) (packet-end c d))
        ((= (ad-dma d) 1)
         (setf (ad-count d) 0)
         (start-dma c d +ata-dma-out+))
        ((= (ad-bcl d) 0)                                                   ; [ATA6] 8.16.46: word 125 is 0 too
         (setf (ad-count d) 3)
         (fail c d +er-abrt+))
        (t (setf (ad-block d) (if (and (> n (ad-bcl d)) (logbitp 0 (ad-bcl d))) (- (ad-bcl d) 1) (ad-bcl d)))
           (start-out c d)
           (setf (ad-intpend d) 1)
           (irq-update c)))
  nil)

(defun buf-get (d off)
  (declare (type atad d) (type u32 off))
  (mem-read 8 (+ (ad-buf d) off)))

(defun buf-be64 (d off n)
  "bytes OFF to OFF+7 of the buffer, big-endian, those at N or above as 0"
  (declare (type atad d) (type u32 off n))
  (let ((v 0))
    (declare (type u64 v))
    (dotimes (k 8) (setq v (logior (ash v 8) (if (< (+ off k) n) (buf-get d (+ off k)) 0))))
    v))

(defun buf-put (d off v)
  (declare (type atad d) (type u32 off v))
  (mem-write 8 (+ (ad-buf d) off) v)
  nil)

(defun buf-put32be (d off v)
  (declare (type atad d) (type u32 off v))
  (dotimes (k 4) (buf-put d (+ off k) (logand (ash v (* -8 (- 3 k))) #xFF)))
  nil)

(defmacro buf-ascii (d off s n)
  "the ASCII string S, padded with spaces to N bytes, at byte OFF of the buffer"
  (let ((forms nil))
    (dotimes (k n)
      (push `(buf-put ,d ,(+ off k) ,(if (< k (length s)) (char-code (char s k)) 32)) forms))
    `(progn ,@(nreverse forms) nil)))

(defun buf-clear (d n)
  (declare (type atad d) (type u32 n))
  (dotimes (i n) (buf-put d i 0))
  (setf (ad-fill d) n)
  nil)

;;; ---- the disc ----------------------------------------------------------------------------------

(defun disc-p (d)
  "a disc is there to read: an image, the tray closed"
  (declare (type atad d))
  (and (blk-present-p (ad-med d)) (= (ad-tray d) 0)))

(defun not-ready (c d)
  "NOT READY, MEDIUM NOT PRESENT: tray closed (01h) or open (02h)"
  (declare (type ata c) (type atad d))
  (packet-check c d +sk-not-ready+ #x3A (if (= (ad-tray d) 1) 2 1)))

(defun msf-put (d off lba)
  "LBA as an MSF address at byte OFF: 00h, M, S, F ([MMC5] table 641), at most 00:FF:3B:4A (table 482)"
  (declare (type atad d) (type u32 off) (type u64 lba))
  (let ((q (+ lba 150)))
    (declare (type u64 q))
    (buf-put d off 0)
    (if (>= q (* 256 4500))
        (progn (buf-put d (+ off 1) #xFF) (buf-put d (+ off 2) #x3B) (buf-put d (+ off 3) #x4A))
        (progn (buf-put d (+ off 1) (floor q 4500))
               (buf-put d (+ off 2) (mod (floor q 75) 60))
               (buf-put d (+ off 3) (mod q 75)))))
  nil)

(defun toc-address (d off lba msf)
  (declare (type atad d) (type u32 off msf) (type u64 lba))
  (if (= msf 1) (msf-put d off lba) (buf-put32be d off lba))
  nil)

(defun read-toc (c d msf fmt track alloc)
  "READ TOC/PMA/ATIP ([MMC5] 6.26): formats 0 and 1, fabricated for a single-session DVD-ROM (tables 482, 487)"
  (declare (type ata c) (type atad d) (type u32 msf fmt track alloc))
  (cond ((and (= fmt 0) (or (<= track 1) (= track #xAA)))
         (let ((at 4))
           (declare (type u32 at))
           (buf-clear d 20)
           (buf-put d 2 1) (buf-put d 3 1)
           (when (<= track 1)                                           ; track 1's descriptor
             (buf-put d 5 #x14) (buf-put d 6 1) (toc-address d 8 0 msf)
             (setq at 12))
           (buf-put d (+ at 1) #x14) (buf-put d (+ at 2) #xAA)         ; the lead-out's
           (toc-address d (+ at 4) (ad-blocks d) msf)
           (buf-put d 1 (+ at 6))                                       ; TOC Data Length: the bytes after it
           (packet-in c d (min alloc (+ at 8)) 0)))
        ((= fmt 1)
         (buf-clear d 12)
         (buf-put d 1 #x0A) (buf-put d 2 1) (buf-put d 3 1)
         (buf-put d 5 #x14) (buf-put d 6 1) (toc-address d 8 0 msf)
         (packet-in c d (min alloc 12) 0))
        (t (packet-check c d +sk-illegal+ #x24 0)))                    ; INVALID FIELD IN CDB
  nil)

(defun read-disc-info (c d type alloc)
  "READ DISC INFORMATION ([MMC5] 6.22): data type 000b, the standard disc information of table 376"
  (declare (type ata c) (type atad d) (type u32 type alloc))
  (if (/= type 0)
      (packet-check c d +sk-illegal+ #x24 0)                             ; INVALID FIELD IN CDB (6.22.2.1)
      (progn (buf-clear d 34)
             (buf-put d 1 32)                                             ; Disc Information Length
             (buf-put d 2 #x0E)                                           ; last session complete, disc complete
             (buf-put d 3 1) (buf-put d 4 1) (buf-put d 5 1) (buf-put d 6 1)
             (packet-in c d (min alloc 34) 0)))
  nil)

(defun feature (d at code flags len)
  "a feature descriptor's header at byte AT ([MMC5] table 84): CODE, FLAGS (version, persistent, current), LEN -> the
   byte after it"
  (declare (type atad d) (type u32 at code flags len))
  (buf-put d at (ash code -8)) (buf-put d (+ at 1) (logand code #xFF))
  (buf-put d (+ at 2) flags) (buf-put d (+ at 3) len)
  (+ at 4))

(defun feature-p (rt start code cur)
  "the feature CODE (current CUR) goes in GET CONFIGURATION's answer for RT and the starting number START"
  (declare (type u32 rt start code cur))
  (if (= rt 2) (= code start) (and (>= code start) (or (= rt 0) (= cur 1)))))

(defun get-configuration (c d rt start alloc)
  "GET CONFIGURATION ([MMC5] 6.6): the Feature Header and the descriptors RT and the starting feature number ask for"
  (declare (type ata c) (type atad d) (type u32 rt start alloc))
  (let ((disc (if (disc-p d) 1 0)) (at 8))
    (declare (type u32 disc at))
    (if (= rt 3)
        (packet-check c d +sk-illegal+ #x24 0)
        (progn
          (buf-clear d 64)
          (when (= disc 1) (buf-put d 7 #x10))                            ; the current profile: DVD-ROM
          (when (feature-p rt start 0 1)                                  ; Profile List (5.3.1)
            (setq at (feature d at 0 3 8))
            (buf-put d (+ at 1) #x10) (buf-put d (+ at 2) disc)           ; DVD-ROM
            (buf-put d (+ at 5) #x08)                                     ; CD-ROM
            (setq at (+ at 8)))
          (when (feature-p rt start 1 1)                                  ; Core (5.3.2): ATAPI, DBE
            (setq at (feature d at 1 #x0B 8))
            (buf-put d (+ at 3) 2) (buf-put d (+ at 4) 1)
            (setq at (+ at 8)))
          (when (feature-p rt start 2 1)                                  ; Morphing: OCEvent, not ASYNC
            (setq at (feature d at 2 #x07 4))
            (buf-put d at 2)
            (setq at (+ at 4)))
          (when (feature-p rt start 3 1)                                  ; Removable Medium: a tray, Eject,
            (setq at (feature d at 3 3 4))                                ; no prevent jumper, Lock
            (buf-put d at #x2D)
            (setq at (+ at 4)))
          (when (feature-p rt start #x10 disc)                            ; Random Readable
            (setq at (feature d at #x10 disc 8))
            (buf-put32be d at 2048) (buf-put d (+ at 5) 16)
            (setq at (+ at 8)))
          (when (feature-p rt start #x1F disc)                            ; DVD Read, version 1
            (setq at (feature d at #x1F (logior 4 disc) 4))
            (setq at (+ at 4)))
          (buf-put32be d 0 (- at 4))                                      ; Data Length: the bytes after it
          (packet-in c d (min alloc at) 0))))
  nil)

(defun event-status (c d polled media alloc)
  "GET EVENT STATUS NOTIFICATION ([MMC5] 6.7), polled: the media class's event (tables 289-291), else NEA"
  (declare (type ata c) (type atad d) (type u32 polled media alloc))
  (cond ((= polled 0)
         (dev-refuse c +rf-gesn-async+ "atapi: GET EVENT STATUS NOTIFICATION with Polled 0 (asynchronous) is refused,"
                     " as an ATAPI drive refuses it (Morphing's ASYNC 0): INVALID FIELD IN CDB")
         (packet-check c d +sk-illegal+ #x24 0))
        ((= media 1)
         (buf-clear d 8)
         (buf-put d 1 6) (buf-put d 2 4) (buf-put d 3 #x10)
         (buf-put d 4 (ad-mev d))
         (buf-put d 5 (logior (if (blk-present-p (ad-med d)) 2 0) (ad-tray d)))
         (setf (ad-mev d) 0)
         (packet-in c d (min alloc 8) 0))
        (t (buf-clear d 4)
           (buf-put d 1 2) (buf-put d 2 #x80) (buf-put d 3 #x10)          ; NEA, the classes supported
           (packet-in c d (min alloc 4) 0)))
  nil)

(defun read-blocks (c d lba n)
  "READ (10), READ (12): N blocks of 2048 bytes from LBA ([MMC5] 6.15, 6.16)"
  (declare (type ata c) (type atad d) (type u64 lba n))
  (if (> (+ lba n) (ad-blocks d))
      (packet-check c d +sk-illegal+ #x21 0)                             ; LOGICAL BLOCK ADDRESS OUT OF RANGE
      (progn (setf (ad-lba d) lba (ad-power d) #xFF)
             (packet-in c d (* n 2048) 1)))
  nil)

(defun start-stop (c d pc loej start)
  "START STOP UNIT ([MMC5] 6.40): LoEj with Start clear opens the tray, with Start set closes it"
  (declare (type ata c) (type atad d) (type u32 pc loej start))
  (cond ((/= pc 0)
         (dev-refuse c +rf-power-cond+ "atapi: START STOP UNIT with a power condition (" (hex pc 1)
                     "h) is refused: the drive's power states are not described (INVALID FIELD IN CDB)")
         (packet-check c d +sk-illegal+ #x24 0))
        ((= loej 0) (packet-good c d))                         ; Start alone: the drive reads at once
        ((= start 1) (setf (ad-tray d) 0 (ad-mev d) 2) (packet-good c d))  ; load: the tray closes
        ((= (ad-prevent d) 1) (packet-check c d +sk-illegal+ #x53 2))   ; MEDIUM REMOVAL PREVENTED
        (t (setf (ad-tray d) 1) (packet-good c d)))
  nil)

(defun inquiry (c d evpd page alloc)
  "INQUIRY ([MMC5] 6.9, table 320): the 36 bytes of standard data"
  (declare (type ata c) (type atad d) (type u32 evpd page alloc))
  (if (or (= evpd 1) (/= page 0))
      (packet-check c d +sk-illegal+ #x24 0)                             ; EVPD or a page: INVALID FIELD IN CDB
      (progn (buf-clear d 36)
             (buf-put d 0 5) (buf-put d 1 #x80) (buf-put d 2 5) (buf-put d 3 2) (buf-put d 4 31)
             (buf-ascii d 8 "xspe" 8)
             (buf-ascii d 16 "DVD-ROM" 16)
             (buf-ascii d 32 "1.0" 4)
             (packet-in c d (min alloc 36) 0)))
  nil)

(defun request-sense (c d alloc)
  "REQUEST SENSE: 18 bytes of fixed-format sense data; a unit attention pending first. Both cleared"
  (declare (type ata c) (type atad d) (type u32 alloc))
  (buf-clear d 18)
  (buf-put d 0 #x70) (buf-put d 7 10)
  (if (/= (ad-ua d) 0)
      (progn (buf-put d 2 +sk-unit-attention+) (buf-put d 12 (ad-ua d)) (setf (ad-ua d) 0))
      (progn (buf-put d 2 (ad-sense d)) (buf-put d 12 (ad-asc d)) (buf-put d 13 (ad-ascq d))))
  (setf (ad-sense d) 0 (ad-asc d) 0 (ad-ascq d) 0)
  (packet-in c d (min alloc 18) 0))

;;; ---- MODE SELECT (10) ------------------------------------------------------------------------

(defun mode-select (c d sp n)
  "MODE SELECT (10) ([MMC5] 6.12, [SPC3] 6.7, 6.8 table 96): the CDB checked, then the parameter list from the host"
  (declare (type ata c) (type atad d) (type u32 sp n))
  (cond ((= sp 1)                                    ; SP: no saved pages ([SPC3] 6.7)
         (packet-check c d +sk-illegal+ #x24 0))
        ((> n +buf-size+)
         (dev-refuse c +rf-mode-long+ "atapi: MODE SELECT (10) with a parameter list over 2048 bytes is refused:"
                     " PARAMETER LIST LENGTH ERROR")
         (packet-check c d +sk-illegal+ #x1A 0))
        (t (packet-out c d n)))
  nil)

(defun vendor-page-p (d n)
  "the PF 0 list of N bytes is the header (its Block Descriptor Length 0) and the drive's vendor page alone, of its
   length (ATA-SET-VENDOR-PAGE)"
  (declare (type atad d) (type u32 n))
  (and (/= (ad-vpage d) 0) (= n (+ 10 (ad-vlen d)))
       (= (buf-get d 6) 0) (= (buf-get d 7) 0)
       (= (logand (buf-get d 8) #x3F) (ad-vpage d)) (= (buf-get d 9) (ad-vlen d))))

(defun mode-select-data (c d pf n)
  "MODE SELECT (10)'s parameter list, its LEFT moved ([MMC5] 7.2): the header (8 bytes, the Block Descriptor Length
   0, 7.2.1), then the pages (7.2.3). A list that cuts the header or a page is PARAMETER LIST LENGTH ERROR ([SPC3]
   6.7); this drive has no mode page, so a page is INVALID FIELD IN PARAMETER LIST (7.2.3.2.2), said once with its
   code and length; a list of the header alone is GOOD"
  (declare (type ata c) (type atad d) (type u32 pf n))
  (cond ((= n 0) (packet-good c d))
        ((and (= pf 0) (vendor-page-p d n))
         (dotimes (k (ad-vlen d)) (setf (aref (ad-vkept d) k) (buf-get d (+ 10 k))))
         (dev-refuse c +rf-mode-vendor+ "atapi: MODE SELECT (10) with PF 0 sets the drive's vendor page "
                     (hex (ad-vpage d) 2) "h: its " (udec (ad-vlen d)) " bytes kept, their effect not described;"
                     " later ones not said")
         (packet-good c d))
        ((= pf 0)                                    ; PF 0: a vendor specific list ([SPC3] 6.7)
         (dev-refuse c +rf-mode-pf+ "atapi: MODE SELECT (10) with PF 0 sends a vendor specific list of " (udec n)
                     " bytes, which this drive does not describe: INVALID FIELD IN PARAMETER LIST; its first 24"
                     " bytes " (hex (buf-be64 d 0 n) 16) " " (hex (buf-be64 d 8 n) 16) " " (hex (buf-be64 d 16 n) 16))
         (packet-check c d +sk-illegal+ #x26 0))
        ((< n 8) (packet-check c d +sk-illegal+ #x1A 0))
        ((or (/= (buf-get d 6) 0) (/= (buf-get d 7) 0)) (packet-check c d +sk-illegal+ #x26 0))
        ((= n 8) (packet-good c d))
        ((< n 10) (packet-check c d +sk-illegal+ #x1A 0))
        ((> (+ 10 (buf-get d 9)) n) (packet-check c d +sk-illegal+ #x1A 0))
        (t (dev-refuse c +rf-mode-page+ "atapi: MODE SELECT (10) sends mode page " (hex (logand (buf-get d 8) #x3F) 2)
                       "h of " (udec (buf-get d 9)) " bytes, which this drive does not describe: INVALID FIELD"
                       " IN PARAMETER LIST")
           (packet-check c d +sk-illegal+ #x26 0)))
  nil)

;;; ---- the packet commands ---------------------------------------------------------------------
;;; The 12-byte packet ([MMC5] each command's table; SPC-3's for INQUIRY and REQUEST SENSE). A new one but REQUEST
;;; SENSE clears the sense data; a unit attention fails it but for INQUIRY, REQUEST SENSE, GET CONFIGURATION and GET
;;; EVENT STATUS NOTIFICATION; what reads the disc needs one.

(defmacro new-packet ((c d) &body body)
  `(progn (setf (ad-sense ,d) 0 (ad-asc ,d) 0 (ad-ascq ,d) 0)
          ,@body))

(defmacro after-attention ((c d) &body body)
  `(new-packet (,c ,d)
     (if (/= (ad-ua ,d) 0)
         (let ((ua (ad-ua ,d))) (setf (ad-ua ,d) 0) (packet-check ,c ,d +sk-unit-attention+ ua 0))
         (progn ,@body))))

(defmacro on-medium ((c d) &body body)
  `(after-attention (,c ,d)
     (if (disc-p ,d) (progn ,@body) (not-ready ,c ,d))))

(defcommands atapi
  :width 8 :state (ata c) :with ((d atad)) :items ((k) (aref (ad-cdb d) k))
  :unknown ((after-attention (c d)
              (setf (ata-unknown c) (+ (ata-unknown c) 1))
              (dev-refuse c +rf-packet-cmd+ "atapi: the packet command " (hex (item 0) 2) "h is not described: ILLEGAL"
                          " REQUEST, INVALID COMMAND OPERATION CODE; later ones counted")
              (packet-check c d +sk-illegal+ #x20 0)))
  :doc "an ATAPI DVD-ROM drive's packet commands")

(definsn atapi test-unit-ready "00000000" (:doc "TEST UNIT READY")
  (on-medium (c d) (packet-good c d)))
(definsn atapi request-sense "00000011 -------- -------- -------- alloc:8" (:doc "REQUEST SENSE")
  (request-sense c d alloc))
(definsn atapi inquiry "00010010 ------- evpd:1 page:8 alloc:16" (:doc "INQUIRY")
  (new-packet (c d) (inquiry c d evpd page alloc)))
(definsn atapi start-stop-unit "00011011 -------- -------- -------- pc:4 -- loej:1 start:1" (:doc "START STOP UNIT")
  (after-attention (c d) (start-stop c d pc loej start)))
(definsn atapi prevent-allow "00011110 -------- -------- -------- ------- prevent:1"
  (:doc "PREVENT ALLOW MEDIUM REMOVAL")
  (after-attention (c d) (setf (ad-prevent d) prevent) (packet-good c d)))
(definsn atapi read-capacity "00100101" (:doc "READ CAPACITY")
  (on-medium (c d)
    (buf-clear d 8)
    (buf-put32be d 0 (wrap 32 (- (ad-blocks d) 1))) (buf-put32be d 4 2048)
    (packet-in c d 8 0)))
(definsn atapi read-10 "00101000 -------- lba:32 -------- length:16" (:doc "READ (10)")
  (on-medium (c d) (read-blocks c d lba length)))
(definsn atapi read-12 "10101000 -------- lba:32 length:32" (:doc "READ (12)")
  (on-medium (c d) (read-blocks c d lba length)))
(definsn atapi seek-10 "00101011 -------- lba:32" (:doc "SEEK (10)")
  (on-medium (c d)
    (if (>= lba (ad-blocks d))
        (packet-check c d +sk-illegal+ #x21 0)
        (packet-good c d))))
(definsn atapi read-toc-pma-atip
  "01000011 ------ msf:1 - ---- format:4 -------- -------- -------- track:8 alloc:16" (:doc "READ TOC/PMA/ATIP")
  (on-medium (c d) (read-toc c d msf format track alloc)))
(definsn atapi get-configuration "01000110 ------ rt:2 start:16 -------- -------- -------- alloc:16"
  (:doc "GET CONFIGURATION")
  (new-packet (c d) (get-configuration c d rt start alloc)))
(definsn atapi get-event-status
  "01001010 ------- polled:1 -------- -------- --- media:1 ---- -------- -------- alloc:16"
  (:doc "GET EVENT STATUS NOTIFICATION")
  (new-packet (c d) (event-status c d polled media alloc)))
(definsn atapi read-disc-information
  "01010001 ----- type:3 -------- -------- -------- -------- -------- alloc:16" (:doc "READ DISC INFORMATION")
  (on-medium (c d) (read-disc-info c d type alloc)))
(definsn atapi mode-select-10
  "01010101 ------- sp:1 -------- -------- -------- -------- -------- length:16" (:doc "MODE SELECT (10)")
  (after-attention (c d) (mode-select c d sp length)))
(define-commands atapi :run atapi-command)

(defcommands atapi-data
  :width 8 :state (ata c) :with ((d atad)) :items ((k) (aref (ad-cdb d) k)) :unknown ((packet-good c d))
  :doc "what ends the packet whose data moved: MODE SELECT (10) takes its parameter list, any other ends GOOD")
(definsn atapi-data mode-select-10
  "01010101 --- pf:1 ---- -------- -------- -------- -------- -------- length:16" (:doc "MODE SELECT (10)")
  (mode-select-data c d pf length))
(define-commands atapi-data :run atapi-data-end)

(defun packet-end (c d)
  "the data of a packet moved (ata.lisp's DATA-END, DMA-END): what its command does with it"
  (declare (type ata c) (type atad d))
  (atapi-data-end c d)
  nil)

(defun packet-run (c d)
  "the packet received: its command"
  (declare (type ata c) (type atad d))
  (setf (ad-phase d) +ph-idle+)
  (atapi-command c d)
  nil)

;;; ---- the drive's ATA commands ------------------------------------------------------------------

(defun packet-start (c d)
  "PACKET ([ATA6] 8.23): DRQ for the 12-byte packet, interrupt reason 01h (C/D), no interrupt"
  (declare (type ata c) (type atad d))
  (if (logbitp 1 (ad-feat d))
      (progn (dev-refuse c +rf-ovl+ "atapi: an overlapped PACKET command (Features bit 1, OVL) is aborted: overlap"
                         " is not described")
             (fail c d +er-abrt+))
      (let ((bcl (logior (ad-lba1 d) (ash (ad-lba2 d) 8))))
        (declare (type u32 bcl))
        (setf (ad-dma d) (logand (ad-feat d) 1)
              (ad-bcl d) (cond ((= bcl #xFFFF) #xFFFE) ((= bcl 0) (ad-bcl0 d)) (t bcl))   ; [ATA6] 8.16.46
              (ad-phase d) +ph-packet+ (ad-pos d) 0 (ad-count d) 1
              (ad-status d) (logior (logand (ad-status d) +st-drdy+) +st-drq+))))
  nil)

(defun identify-drive (c d)
  "IDENTIFY PACKET DEVICE ([ATA6] 8.16, table 29)"
  (declare (type ata c) (type atad d))
  (id-start d)
  (id-put d 0 #x85C0)                        ; ATAPI, CD-ROM type (05h), removable, DRQ within 50 us, 12 bytes
  (if (= (ad-unit d) 0) (id-ascii d 10 "XSPE-ATAPI-0" 20) (id-ascii d 10 "XSPE-ATAPI-1" 20))
  (id-ascii d 23 "1.0" 8)
  (id-ascii d 27 "xspe ATAPI DVD-ROM" 40)
  (id-put d 49 #x0B00)                       ; IORDY, bit 9 one, DMA
  (id-put d 50 #x4000)
  (id-modes d)
  (id-put d 82 #x4218) (id-put d 85 #x4218)  ; NOP, DEVICE RESET, PACKET, Power Management
  (id-put d 83 #x5000) (id-put d 86 #x1000)  ; FLUSH CACHE
  (id-put d 84 #x4000) (id-put d 87 #x4000)
  (id-put d 93 (id-reset-result c d))
  (id-put d 125 (ad-bcl0 d))                 ; the limit a limit of 0 takes (ATA-SET-BCL0)
  (id-end c d))

(defun device-reset (c d)
  "DEVICE RESET ([ATA6] 8.9, 9.11): the signature with DEV kept, Error 01h, Status 00h, no interrupt"
  (declare (type ata c) (type atad d))
  (let ((dev (logand (ad-devr d) #x10)))
    (declare (type u32 dev))
    (signature d)
    (setf (ad-devr d) dev))
  (irq-update c))

(defun abort-signature (c d)
  "IDENTIFY DEVICE and READ SECTOR(S) to the drive: aborted, the PACKET signature in the registers, DEV kept
   ([ATA6] 8.15.5.2, 9.12)"
  (declare (type ata c) (type atad d))
  (setf (ad-count d) 1 (ad-lba0 d) 1 (ad-lba1 d) #x14 (ad-lba2 d) #xEB (ad-devr d) (logand (ad-devr d) #x10))
  (fail c d +er-abrt+))

(defun drive-command (c d v)
  "the drive's ATA commands ([ATA6] 6.4.2)"
  (declare (type ata c) (type atad d) (type u32 v))
  (case v
    (#xA0 (packet-start c d))
    (#xA1 (identify-drive c d))
    ((#xEC #x20) (abort-signature c d))
    (#xEF (set-features c d))
    (#xE7 (done c d (ready d)))                                         ; FLUSH CACHE: no cache
    ((#xE0 #xE1 #xE5 #xE6) (power-cmd c d v))
    (#x00 (fail c d +er-abrt+))                                         ; NOP
    ;; prohibited for a PACKET device ([ATA6] 6.4.2): aborted
    ((#x30 #x40 #x70 #x92 #xC4 #xC5 #xC6 #xC8 #xCA #xE4 #xE8) (fail c d +er-abrt+))
    (t (not-described c d v +rf-drive-cmd+)))
  nil)
