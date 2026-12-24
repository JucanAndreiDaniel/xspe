;;;; patac.lisp - the Southbridge's two ATA controllers (Toshiba SCC PATA): their registers, their bus master DMA, their drives.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSDEVHV] (the SATA Controller 1 and 2 devices): controller 1
;;;; (n = 0) is Southbridge device 1 with interrupt index 49, controller 2
;;;; (n = 1) is device 2 with interrupt index 13. Their control blocks are
;;;; at 0x240_0300_0000 + 0x1000 n and their bus master blocks at
;;;; 0x240_0380_0000 + 0x1000 n. [PSDEVHV] also lists a third 4 KiB region
;;;; per controller (index 3, at 0x240_0380_2000 and 0x240_0380_3000): it
;;;; is not described here, so its accesses are unassigned (mem.lisp).
;;;; Their DMA regions are the bus addresses 0xA000_0000 onwards.
;;;;
;;;; The register offsets are [LINUX37] pata_scc.c's (facts only: SCC_CTL_*,
;;;; SCC_DMA_*, SCC_REG_*, INTSTS_*, INTMASK_MSK, scc_bmdma_setup and
;;;; scc_bmdma_stop). The reading of LV1's use of them is *(unverified)*.
;;;;
;;;; Reset values: *(a gap: [LINUX37] and [PSDEVHV] give no reset value; 0 is this description's choice for every
;;;; register below)*.
;;;;
;;;; Control block (each register keeps the value written):
;;;;   +000 PIOSHT  +004 PIOCT  +008 MDMACT  +00C MCRCST  +010 SDMACT
;;;;   +014 SCRCST  +018 UDENVT  +020 TDVHSEL  +024 MODEREG
;;;;   +F00 ECMODE  +F50 MAEA0  +F54 MAEC0
;;;;   +FF0 is the clock control (CCKCTRL), answered by sbregs.lisp.
;;;; Other offsets: not described. They read 0 and a write is dropped, said once.
;;;;
;;;; Bus master block:
;;;;   +000 CMD       bit 0 START, bit 3 WR (1: data to memory, a device read).
;;;;   +004 STATUS    bit 0 ACTIVE (read only), bit 1 ERROR and bit 2 INTR
;;;;                  (a write of 1 clears each), bits 5 and 6 keep the value.
;;;;   +008 TABLE_OFS the I/O bus address of the PRD table (bits 1:0 read 0).
;;;;   +010 INTMASK   keeps the value.
;;;;   +014 INTST     bit 31 SERROR, 30 PRERR, 28 RERR, 24 ICERR, 4 BMSINT,
;;;;                  3 BMHE, 2 IOIRQS, 0 ACTEINT: a write of 1 clears each.
;;;;                  Bit 1 INTRQ is the channel's line (not written).
;;;;   +018 PTERADD   keeps the value.
;;;;   +01C           the flush LV1 reads: 0, said once.
;;;;   +020..+040     the taskfile: register i = (offset - 20h) / 4, i = 0..8:
;;;;                  i = 0 Data (16 bits), i = 1..8 the ATA registers 1 to 8
;;;;                  (8 bits, dev.storage.ata:ata-read and ata-write).
;;;;
;;;; The DMA engine (one for each controller, run after each write of CMD
;;;; and after each taskfile write): START written 1 sets ACTIVE and the PRD
;;;; index and the bytes done to 0; START written 0 clears ACTIVE. While
;;;; START and ACTIVE are set and the device's DMA phase agrees with WR, it
;;;; moves one byte: each PRD is 8 bytes at TABLE_OFS + 8 k (word 0: the
;;;; region's bus address; word 1: bits 15:0 its byte count, 0 meaning
;;;; 65536, bit 31 EOT). The bus addresses go through the IOC
;;;; (sb-dma-ra on port 10 + n, sb.lisp, ioc.lisp). A translation
;;;; fault sets PRERR and ERROR, clears ACTIVE and stops. When the device's
;;;; phase ends, ACTEINT is set and ACTIVE cleared. When a region with EOT is
;;;; done, ACTIVE is cleared. *(our reading: ACTIVE is cleared at each stop.)*
;;;;
;;;; The interrupt: INTRQ is the channel's line; its rise sets IOIRQS (INTST
;;;; bit 2) and STATUS's INTR (bit 2). The output line of a controller is
;;;; (INTST AND INTMASK) not 0. *(unverified: INTMASK is an enable mask;
;;;; LV1 writes 3 and [LINUX37] writes INTMASK_MSK, 0xD1000012.)* The output
;;;; drives the Southbridge interrupt controller's source (sbpic-input):
;;;; controller 1's is 12, controller 2's 13 ([PSDEVHV]'s handler table: 12
;;;; and 13 "ATA interrupt handler", 49 "ATA media interrupt handler").
;;;; [PSDEVHV]'s device list gives controller 1 the interrupt index 49, but
;;;; LV1 4.84 handles 49 without a read of the Data register: with INTRQ
;;;; on 49 it never read IDENTIFY PACKET DEVICE's data; on 12 it reads the
;;;; 256 words and goes on to SET FEATURES and PACKET *(our reading: 49 is
;;;; a media line, not described, which no output drives here)*.
;;;;
;;;; Unverified choices:
;;;; - The PRD words are big-endian (+patac-prd-le+ 0). [LINUX37] does not
;;;;   say how LV1 writes the table; libata writes it little-endian for a PCI
;;;;   controller (ata_bmdma_fill_sg). *(unverified)*
;;;; - Which drive is on which controller (no document gives it): the BD drive
;;;;   (--bd, an ATAPI DVD-ROM drive) is controller 1's unit 0, the HDD
;;;;   (--hdd) is controller 2's unit 0. *(our choice)*
;;;; - The HDD's writes go to its overlay at 2^38 in the wide space (as
;;;;   xpsh266's disks) unless --hdd-rw writes the image in place. The wide
;;;;   space is then 39 bits (patac-wide-bits).
;;;;
;;;; Not described: the bus errors (RERR, ICERR, SERROR), the BMHE and the
;;;; other registers listed above.

(in-package :sys.ps3.hw)

(defconstant +patac-ctl+ #x24003000000)    ; controller 1's control block; controller 2's is 0x1000 on
(defconstant +patac-bm+ #x24003800000)     ; controller 1's bus master block; controller 2's is 0x1000 on
(defconstant +patac-prd-le+ 0)             ; 1: the PRD words little-endian (*(unverified)*: see above)
(defconstant +patac-no-arg+ #xFFFFFFFF)    ; main.lisp's arg-none (the run package's, not used here)
(defconstant +pa-said-reg+ 0)              ; the undescribed registers, once
(defconstant +pa-said-flush+ 1)            ; the flush (+01C) read, once
(defconstant +pa-said-dir+ 2)              ; a DMA phase of the wrong direction, once
(defconstant +pa-said-fault+ 3)            ; a translation fault, once
;; bit 4 + n: controller n's first interrupt output, once

(declaim (type (simple-array u32 (2048)) *patac-ctl* *patac-bm*)
         (type (simple-array u32 (2)) *pa-prd* *pa-done* *pa-line* *pa-out* *pa-moved*)
         (type u32 *patac-said* *patac-opened*)
         (type u32 *opt-hdd* *opt-hdd-rw* *opt-bd*)
         (type dev.storage.ata:ata *pa-ata0* *pa-ata1*))
(defparameter *patac-ctl* (make-array 2048 :element-type 'u32 :initial-element 0))   ; 1024 words per controller
(defparameter *patac-bm* (make-array 2048 :element-type 'u32 :initial-element 0))
(defparameter *pa-prd* (make-array 2 :element-type 'u32 :initial-element 0))        ; the PRD index
(defparameter *pa-done* (make-array 2 :element-type 'u32 :initial-element 0))       ; the bytes of its region done
(defparameter *pa-line* (make-array 2 :element-type 'u32 :initial-element 0))       ; INTRQ as last seen
(defparameter *pa-out* (make-array 2 :element-type 'u32 :initial-element 0))        ; the output line as last seen
(defparameter *pa-moved* (make-array 2 :element-type 'u32 :initial-element 0))      ; the DMA bytes moved
(defparameter *patac-said* 0)
;; the options (main.lisp declares them): here, as the hw files and their tests load without main.lisp
(defparameter *opt-hdd* +patac-no-arg+)     ; --hdd FILE
(defparameter *opt-hdd-rw* 0)               ; --hdd-rw: 1 when given
(defparameter *opt-bd* +patac-no-arg+)      ; --bd FILE
(defparameter *patac-opened* 0)
(defparameter *pa-ata0* (dev.storage.ata:make-ata))   ; controller 1's channel
(defparameter *pa-ata1* (dev.storage.ata:make-ata))   ; controller 2's channel

(defun patac-chan (n)
  "controller N's ATA channel (n 0: controller 1)"
  (declare (type u32 n))
  (if (= n 0) *pa-ata0* *pa-ata1*))

(defun patac-once (bit)
  "1 the first time BIT of *PATAC-SAID* is asked for (and sets it), 0 after that"
  (declare (type u32 bit))
  (if (logbitp bit *patac-said*)
      0
      (progn (setq *patac-said* (logior *patac-said* (ash 1 bit))) 1)))

;;; ---- the blocks ------------------------------------------------------------------------------

(defun patac-ctl-p (pa)
  "1 when real address PA is a word of a control block, its clock control (+FF0) left out"
  (declare (type u64 pa))
  (if (and (>= pa +patac-ctl+) (< pa (+ +patac-ctl+ #x2000)) (/= (logand pa #xFFF) #xFF0)) 1 0))

(defun patac-bm-p (pa)
  "1 when real address PA is a word of a bus master block"
  (declare (type u64 pa))
  (if (and (>= pa +patac-bm+) (< pa (+ +patac-bm+ #x2000))) 1 0))

(defun patac-p (pa size)
  "1 when PA is a 4-byte word of a controller's control or bus master block"
  (declare (type u64 pa size))
  (if (and (= size 4) (= (logand pa 3) 0) (or (= (patac-ctl-p pa) 1) (= (patac-bm-p pa) 1))) 1 0))

;;; Each block is one device for both controllers, controller I's registers 0x1000 I on ([LINUX37] SCC_CTL_*, SCC_DMA_*).
(defdevice patac-ctl :size #x2000 :rest (patac-undescribed (+ +patac-ctl+ off))
  :rest-write ((patac-undescribed (+ +patac-ctl+ off))))
(defmacro def-patac-ctl (&rest registers)
  `(progn ,@(loop for (name at) in registers
                  collect `(defdevreg patac-ctl ,name (,at :count 2 :stride #x1000)
                             :place (aref *patac-ctl* (+ (* 1024 i) ,(ash at -2)))))))
(def-patac-ctl (piosht #x000) (pioct #x004) (mdmact #x008) (mcrcst #x00C) (sdmact #x010) (scrcst #x014) (udenvt #x018)
  (tdvhsel #x020) (modereg #x024) (ecmode #xF00) (maea0 #xF50) (maec0 #xF54))

(defdevice patac-bm :size #x2000 :rest (patac-undescribed (+ +patac-bm+ off))
  :rest-write ((patac-undescribed (+ +patac-bm+ off))))
(defdevreg patac-bm cmd      (#x00 :count 2 :stride #x1000) :place (aref *patac-bm* (+ (* 1024 i) 0))
  :write ((patac-command i old v)))
(defdevreg patac-bm status   (#x04 :count 2 :stride #x1000) :place (aref *patac-bm* (+ (* 1024 i) 1))
  :fields ((active 0 1 :ro) (error 1 1 :w1c) (intr 2 1 :w1c) (kept 5 2)))
(defdevreg patac-bm table    (#x08 :count 2 :stride #x1000) :place (aref *patac-bm* (+ (* 1024 i) 2)) :keep #xFFFFFFFC
  :write ((patac-sync i)))
(defdevreg patac-bm intmask  (#x10 :count 2 :stride #x1000) :place (aref *patac-bm* (+ (* 1024 i) 4)) :write ((patac-sync i)))
(defdevreg patac-bm intst    (#x14 :count 2 :stride #x1000) :place (aref *patac-bm* (+ (* 1024 i) 5))
  :fields ((acteint 0 1 :w1c) (intrq 1 1 :ro) (ioirqs 2 1 :w1c) (bmhe 3 1 :w1c) (bmsint 4 1 :w1c) (icerr 24 1 :w1c)
           (rerr 28 1 :w1c) (prerr 30 1 :w1c) (serror 31 1 :w1c)
           (unnamed-5 5 19 :ro) (unnamed-25 25 3 :ro) (unnamed-29 29 1 :ro))
  :write ((patac-sync i)))
(defdevreg patac-bm pteradd  (#x18 :count 2 :stride #x1000) :place (aref *patac-bm* (+ (* 1024 i) 6)) :write ((patac-sync i)))
(defdevreg patac-bm flush    (#x1C :count 2 :stride #x1000) :access :ro :read (patac-flush off)
  :write ((patac-undescribed (+ +patac-bm+ off))))
(defdevreg patac-bm taskfile (#x20 :count (9 2) :stride (4 #x1000)) :keep 0 :read (patac-tf-read i1 i0) :read-acts t
  :write ((patac-tf-write i1 i0 v)))

;;; ---- the interrupt ---------------------------------------------------------------------------

(defun patac-out (n)
  "the output line of controller N: (INTST AND INTMASK) not 0, which drives its Southbridge interrupt source"
  (declare (type u32 n))
  (let ((o (if (/= (logand (devreg patac-bm intst n) (devreg patac-bm intmask n)) 0) 1 0)))
    (declare (type u32 o))
    (unless (= o (aref *pa-out* n))
      (sbpic-input (if (= n 0) 12 13) o))
    (setf (aref *pa-out* n) o))
  nil)

(defun patac-sync (n)
  "INTRQ into INTST bit 1; its rise sets IOIRQS (INTST 2) and STATUS's INTR (2); the output line is checked"
  (declare (type u32 n))
  (let ((l (dev.storage.ata:ata-line (patac-chan n))) (last (aref *pa-line* n)))
    (declare (type u32 l last))
    (when (and (= l 1) (= last 0))
      (set-devfield patac-bm intst ioirqs 1 n)
      (set-devfield patac-bm status intr 1 n))
    (set-devfield patac-bm intst intrq l n)
    (setf (aref *pa-line* n) l)
    (patac-out n))
  nil)

;;; ---- the DMA engine --------------------------------------------------------------------------

(defun patac-stop (n)
  "ACTIVE cleared: the engine of controller N stops"
  (declare (type u32 n))
  (set-devfield patac-bm status active 0 n)
  nil)

(defun patac-fault (n)
  "a translation the IOC refuses: PRERR and ERROR, the run stops; named once"
  (declare (type u32 n))
  (set-devfield patac-bm intst prerr 1 n)
  (set-devfield patac-bm status error 1 n)
  (patac-stop n)
  (when (= (patac-once +pa-said-fault+) 1)
    (say 1 "ps3: patac: controller " (udec (+ n 1)) ": a DMA address the IOC refuses (an I/O fault): the run stops, PRERR set"))
  nil)

(defun patac-end (n)
  "the device's DMA phase ended: ACTEINT set, the run stops"
  (declare (type u32 n))
  (set-devfield patac-bm intst acteint 1 n)
  (patac-stop n)
  nil)

(defun patac-prd-word (n bus)
  "the PRD word of controller N at Southbridge bus address BUS, read through the IOC (a read) -> the word, or
   +io-fault+"
  (declare (type u32 n) (type u64 bus))
  (let ((ra (sb-dma-ra (+ +sb-port-ata+ n) bus 0)))
    (declare (type u64 ra))
    (if (= ra +io-fault+)
        +io-fault+
        (let ((v (phys-read ra 4)))
          (declare (type u64 v))
          (if (= +patac-prd-le+ 1) (bswap 32 v) v)))))

(defun patac-byte (n c wr bus)
  "one byte of a region: the IOC's translation of BUS (a write of memory when WR is 1), then the byte moved -> 1 to go
   on, 0 when the run stops"
  (declare (type u32 n wr) (type u64 bus))
  (let ((ra (sb-dma-ra (+ +sb-port-ata+ n) bus wr)))
    (declare (type u64 ra))
    (if (= ra +io-fault+)
        (progn (patac-fault n) 0)
        (progn
          (if (= wr 1)
              (phys-write ra 1 (dev.storage.ata:ata-dma-get8 c))
              (dev.storage.ata:ata-dma-put8 c (phys-read ra 1)))
          (setf (aref *pa-done* n) (+ (aref *pa-done* n) 1))
          (setf (aref *pa-moved* n) (wrap 32 (+ (aref *pa-moved* n) 1)))
          (if (= (dev.storage.ata:ata-dma-left c) 0)
              (progn (patac-end n) 0)
              1)))))

(defun patac-step (n c wr)
  "one step of controller N's engine: the end of a region (the next PRD, or the run's end at EOT), or one byte -> 1
   to go on, 0 when the run stops"
  (declare (type u32 n wr))
  (let* ((bus (+ (devreg patac-bm table n) (* 8 (aref *pa-prd* n))))
         (w0 (patac-prd-word n bus))
         (w1 (patac-prd-word n (+ bus 4))))
    (declare (type u64 bus w0 w1))
    (if (or (= w0 +io-fault+) (= w1 +io-fault+))
        (progn (patac-fault n) 0)
        (let* ((len (ldb (byte 16 0) w1))
               (cnt (if (= len 0) 65536 len))
               (done (aref *pa-done* n)))
          (declare (type u32 len cnt done))
          (if (>= done cnt)
              (if (logbitp 31 w1)
                  (progn (patac-stop n) 0)
                  (progn (setf (aref *pa-prd* n) (+ (aref *pa-prd* n) 1)
                               (aref *pa-done* n) 0)
                         1))
              (patac-byte n c wr (+ w0 done)))))))

(defun patac-run (n)
  "controller N's engine: while START and ACTIVE are set and the device's DMA phase is there, it moves bytes"
  (declare (type u32 n))
  (let ((c (patac-chan n)))
    (loop
      (unless (and (logbitp 0 (devreg patac-bm cmd n)) (= (devfield patac-bm status active n) 1)) (return))
      (let* ((wr (ldb (byte 1 3) (devreg patac-bm cmd n)))
             (want (if (= wr 1) dev.storage.ata:+ata-dma-in+ dev.storage.ata:+ata-dma-out+))
             (dir (dev.storage.ata:ata-dma-dir c)))
        (declare (type u32 wr want dir))
        (cond ((= dir dev.storage.ata:+ata-dma-none+) (return))
              ((/= dir want)
               (when (= (patac-once +pa-said-dir+) 1)
                 (say 1 "ps3: patac: controller " (udec (+ n 1)) ": a DMA phase of the wrong direction: nothing moved"))
               (return))
              ((= (patac-step n c wr) 0) (return))))))
  (patac-sync n)
  nil)

(defun patac-command (n old v)
  "CMD had OLD and has V: START 1 (from 0) sets ACTIVE and the PRD index and bytes to 0; START 0 clears ACTIVE; then the
   engine runs"
  (declare (type u32 n old v))
  (cond ((and (logbitp 0 v) (not (logbitp 0 old)))
         (set-devfield patac-bm status active 1 n)
         (setf (aref *pa-prd* n) 0 (aref *pa-done* n) 0))
        ((not (logbitp 0 v)) (patac-stop n))
        (t nil))
  (patac-run n)
  nil)

;;; ---- the taskfile ----------------------------------------------------------------------------

(declaim (type (simple-array u32 (2)) *pa-data-reads*))
(defparameter *pa-data-reads* (make-array 2 :element-type 'u32 :initial-element 0))   ; Data register reads

(defun patac-tf-read (n i)
  "taskfile register I of controller N: Data (I 0) 16 bits, the others 8 bits"
  (declare (type u32 n i))
  (let* ((c (patac-chan n))
         (r (if (= i 0) (dev.storage.ata:ata-read c 0 2) (dev.storage.ata:ata-read c i 1))))
    (when (= i 0) (setf (aref *pa-data-reads* n) (wrap 32 (+ (aref *pa-data-reads* n) 1))))
    (patac-sync n)
    r))

;; the last byte written to each taskfile register (any controller), and the commands named: for the run's log
(declaim (type (simple-array u32 (8)) *pa-tf*) (type u32 *pa-cmds*))
(defparameter *pa-tf* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *pa-cmds* 0)
(declaim (type (simple-array u32 (12)) *pa-cdb*) (type u32 *pa-cdb-n* *pa-cdbs*))
(defparameter *pa-cdb* (make-array 12 :element-type 'u32 :initial-element 0))
(defparameter *pa-cdb-n* 6)                  ; the CDB's words taken, 6: none is being taken
(defparameter *pa-cdbs* 0)

(defun patac-tf-write (n i v)
  "taskfile register I of controller N takes V; the engine then runs (a device's DMA phase)"
  (declare (type u32 n i v))
  (let ((c (patac-chan n)))
    (when (and (= i 7) (< *pa-cmds* 32))
      (setq *pa-cmds* (+ *pa-cmds* 1))
      (say 2 "ps3: patac: controller " (udec (+ n 1)) " command " (hex v 2) " features " (hex (aref *pa-tf* 1) 2)
           " count " (hex (aref *pa-tf* 2) 2) " lba " (hex (aref *pa-tf* 5) 2) (hex (aref *pa-tf* 4) 2)
           (hex (aref *pa-tf* 3) 2) " device " (hex (aref *pa-tf* 6) 2) " pc " (hex *pc-now* 8)))
    (when (< i 8) (setf (aref *pa-tf* i) (logand v #xFF)))
    ;; a PACKET command's CDB: the six Data words after A0h, each low byte first ([ATA6] 8.21), named
    (when (and (= i 7) (= (logand v #xFF) #xA0)) (setq *pa-cdb-n* 0))
    (when (and (= i 0) (< *pa-cdb-n* 6))
      (setf (aref *pa-cdb* (* 2 *pa-cdb-n*)) (logand v #xFF) (aref *pa-cdb* (+ 1 (* 2 *pa-cdb-n*))) (logand (ash v -8) #xFF))
      (setq *pa-cdb-n* (+ *pa-cdb-n* 1))
      (when (and (= *pa-cdb-n* 6) (< *pa-cdbs* 48))
        (setq *pa-cdbs* (+ *pa-cdbs* 1))
        (say 2 "ps3: patac: controller " (udec (+ n 1)) " CDB " (hex (aref *pa-cdb* 0) 2) " " (hex (aref *pa-cdb* 1) 2)
             " " (hex (aref *pa-cdb* 2) 2) " " (hex (aref *pa-cdb* 3) 2) " " (hex (aref *pa-cdb* 4) 2) " "
             (hex (aref *pa-cdb* 5) 2) " " (hex (aref *pa-cdb* 6) 2) " " (hex (aref *pa-cdb* 7) 2) " "
             (hex (aref *pa-cdb* 8) 2) " " (hex (aref *pa-cdb* 9) 2) " " (hex (aref *pa-cdb* 10) 2) " "
             (hex (aref *pa-cdb* 11) 2))))
    (if (= i 0)
        (dev.storage.ata:ata-write c 0 2 (wrap 16 v))
        (dev.storage.ata:ata-write c i 1 (wrap 8 v)))
    (patac-sync n)
    (patac-run n))
  nil)

;;; ---- the registers ---------------------------------------------------------------------------

(defun patac-undescribed (pa)
  "an undescribed register at PA: 0, a write dropped, named once"
  (declare (type u64 pa))
  (when (= (patac-once +pa-said-reg+) 1)
    (say 1 "ps3: patac: the register at " (hex pa 11) " is not described: it reads 0, a write is dropped"))
  0)

(defun patac-flush (off)
  "the flush that LV1 reads, at OFF of the bus master blocks: 0, said once"
  (declare (type u32 off))
  (when (= (patac-once +pa-said-flush+) 1)
    (say 1 "ps3: patac: the flush at " (hex (+ +patac-bm+ off) 11) " (+01C) is not described: it reads 0"))
  0)

(define-device-access patac-ctl)
(define-device-access patac-bm)

(defun patac-read (pa)
  "the 32-bit word at PA, a controller's control or bus master block (patac-p)"
  (declare (type u64 pa))
  (if (= (patac-ctl-p pa) 1)
      (patac-ctl-read (wrap 32 (- pa +patac-ctl+)))
      (patac-bm-read (wrap 32 (- pa +patac-bm+)))))

(defun patac-write (pa v)
  "the 32-bit word at PA of V (patac-p)"
  (declare (type u64 pa v))
  (if (= (patac-ctl-p pa) 1)
      (patac-ctl-write (wrap 32 (- pa +patac-ctl+)) (wrap 32 v))
      (patac-bm-write (wrap 32 (- pa +patac-bm+)) (wrap 32 v)))
  nil)

;;; ---- the drives and the reset ----------------------------------------------------------------

(defun patac-wide-bits ()
  "the wide space's bits that patac needs: 28 (XDR), or 39 when --hdd's overlay is at 2^38"
  (if (= *opt-hdd* +patac-no-arg+) 28 39))

(defun patac-open ()
  "the drives' images, named by --bd (controller 1's unit 0) and --hdd (controller 2's unit 0)"
  (unless (= *opt-bd* +patac-no-arg+)
    (let* ((p (stage-alloc 4096)) (n (host-arg *opt-bd* p 4000)))
      (declare (type u32 p) (type (signed-byte 32) n))
      (if (or (<= n 0) (= (dev.storage.ata:ata-set-drive *pa-ata0* 0 p (wrap 32 n)) 0))
          (say 0 "ps3: --bd: the disc's image cannot be opened: the drive has no disc")
          (say 1 "ps3: --bd: the BD drive as controller 1's unit 0")))
    ;; LV1 4.84 sends each PACKET command by PIO with a byte count limit of 0 (Features 00h, LBA Mid and High
    ;; 00h, no PRD table: seen in a run), so the PS3's drive takes a limit of 0 ([ATA6] 8.16.46). Its word 125
    ;; value FFFEh, the largest even limit, is a guess *(unverified)*: no source gives the drive's identify data
    (dev.storage.ata:ata-set-bcl0 *pa-ata0* 0 #xFFFE)
    ;; LV1 4.84 sends MODE SELECT (10) with PF 0: the header and vendor page 2Eh of 10 bytes, 00 01 00 00 00 05 00
    ;; 00 00 00 (seen in a run). The maintainer's own investigation names it a vendor specific LOG SENSE setting,
    ;; uncited *(unverified)*: the drive takes it and keeps its bytes, with no effect described
    (dev.storage.ata:ata-set-vendor-page *pa-ata0* 0 #x2E 10))
  (unless (= *opt-hdd* +patac-no-arg+)
    (let* ((p (stage-alloc 4096)) (n (host-arg *opt-hdd* p 4000)))
      (declare (type u32 p) (type (signed-byte 32) n))
      (if (or (<= n 0) (= (dev.storage.ata:ata-set-disk *pa-ata1* 0 p (wrap 32 n)) 0))
          (say 0 "ps3: --hdd: the image cannot be opened: no disk there")
          (progn
            (dev.storage.ata:ata-set-overlay *pa-ata1* 0 (ash 1 38))
            (dev.storage.ata:ata-store *pa-ata1* 0 0 p (wrap 32 n) *opt-hdd-rw*)
            (say 1 "ps3: --hdd: the disk as controller 2's unit 0")))))
  nil)

(defun patac-reset ()
  "the images opened once (at the first reset; with --otheros they are lv1.lisp's); both channels reset; the
   registers 0; the engines stopped"
  (when (and (= *patac-opened* 0) (= *lv1-active* 0))
    (setq *patac-opened* 1)
    (patac-open))
  (dev.storage.ata:ata-reset *pa-ata0*)
  (dev.storage.ata:ata-reset *pa-ata1*)
  (dotimes (k 2048)
    (setf (aref *patac-ctl* k) 0)
    (setf (aref *patac-bm* k) 0))
  (dotimes (n 2)
    (setf (aref *pa-prd* n) 0
          (aref *pa-done* n) 0
          (aref *pa-out* n) 0
          (aref *pa-moved* n) 0
          (aref *pa-line* n) (dev.storage.ata:ata-line (patac-chan n))))
  nil)

(defun say-patac ()
  "the summary at the end of a run: each unit's kind (0 none, 1 disk, 2 drive) and the DMA bytes moved"
  (let ((k0 (dev.storage.ata:ata-kind *pa-ata0* 0)) (k1 (dev.storage.ata:ata-kind *pa-ata1* 0)))
    (declare (type u32 k0 k1))
    (say 1 "ps3: patac: controller 1 unit 0 kind " (udec k0) ", DMA " (udec (aref *pa-moved* 0))
         " bytes moved; controller 2 unit 0 kind " (udec k1) ", DMA " (udec (aref *pa-moved* 1)) " bytes moved")
    (say 1 "ps3: patac: Data register reads: controller 1 " (udec (aref *pa-data-reads* 0)) ", controller 2 "
         (udec (aref *pa-data-reads* 1))))
  nil)
