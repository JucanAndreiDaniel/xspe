;;;; bmdma.lisp - a channel's PCI IDE bus master: its command, status and descriptor table registers, its PRD walk.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [BMIDE] (Programming Interface for Bus Master IDE Controller, revision
;;;; 1.0, the interface SFF-8038i took up), the sections named below. A PCI
;;;; IDE controller has one for each channel, at base + 0 and base + 8 of
;;;; its 16 bytes (2.0); the machine maps a channel's 8 bytes to its
;;;; ATA-BM-READ and ATA-BM-WRITE (the register word at byte offset 0 or 4
;;;; and the byte lanes a write touches, as the baseline device's). Its
;;;; registers are the channel's register words 0 and 1:
;;;;
;;;;   00h  command (2.1): Start/Stop (bit 0), Read or Write Control (bit 3:
;;;;        1, the bus master writes memory: a transfer from the device);
;;;;        the other bits read 0
;;;;   01h  device specific: kept as written
;;;;   02h  status (2.2): Active (bit 0), Error (1) and Interrupt (2), both
;;;;        cleared by a 1 written, Drive 0 and Drive 1 DMA Capable (5, 6),
;;;;        kept as written, Simplex only (7) 0: the channels are independent
;;;;   03h  device specific: kept as written
;;;;   04h  the PRD table's address (2.3), bits 1:0 0
;;;;
;;;; - Start written 1 from 0 sets Active and takes the table from its
;;;;   first descriptor; written 0 clears Active, and whatever the bus
;;;;   master knew of its place in the table is lost (2.1).
;;;; - While Active and the selected device is in a DMA phase (ata.lisp),
;;;;   descriptors (1.2: an address, bit 0 0; a count, bits 15:1, 0 for 64
;;;;   KiB; EOT, bit 31 of the second word) move the device's bytes, a
;;;;   region after another, in the access that makes both true. The last
;;;;   region of a table with EOT clears Active. The device's last byte
;;;;   ends its command: its interrupt, whose rising edge on INTRQ sets
;;;;   Interrupt (2.2, done in ata.lisp's IRQ-UPDATE). So, as 3.1's table: a
;;;;   table of the transfer's size ends with Interrupt set and Active clear,
;;;;   a larger one with both set; a smaller one ends with neither: the
;;;;   device keeps DRQ and the rest of its data, which a Start again moves
;;;;   from the start of the table then given *(this description's reading:
;;;;   [BMIDE] leaves it to the driver's time-out, 4.0)*.
;;;; - A direction (bit 3) that is not the device's moves nothing, said
;;;;   once: the bus master and the device would both drive the bus. A
;;;;   region across a 64 KiB boundary (which 1.2's note forbids) is said
;;;;   once and moved as one region of memory *(an implementation whose
;;;;   address counter has bits 15:1 only would wrap: this description does
;;;;   not)*.
;;;; - Memory (ATA-SET-MEMORY, as src/dev/usb/ohci's): a bus address below the
;;;;   limit is the flat address MEM + (address AND MASK); one at or above
;;;;   it is a master abort on the bus (5.0): Error set, Active clear, no
;;;;   interrupt (4.0), the bytes before it moved.

(in-package :dev.storage.ata)

(defconstant +bm-act+ #x10000)
(defconstant +bm-err+ #x20000)

(defun ata-set-memory (c flat mask limit)
  "the memory the bus master reaches: bus address A below LIMIT is the flat address FLAT + (A AND MASK)"
  (declare (type ata c) (type u32 flat mask) (type u64 limit))
  (setf (ata-mem c) flat (ata-mask c) mask (ata-limit c) limit)
  nil)

(defun bm-active-p (c)
  (declare (type ata c))
  (/= (logand (dev-reg c 0) +bm-act+) 0))

(defun bm-fault (c)
  "a master abort: Error set, Active cleared, no interrupt ([BMIDE] 4.0, 5.0)"
  (declare (type ata c))
  (setf (dev-reg c 0) (logand (logior (dev-reg c 0) +bm-err+) (lognot +bm-act+)))
  nil)

(defun bm-rd32 (c a)
  "the descriptor word at bus address A, or 0 with a master abort when A is no memory"
  (declare (type ata c) (type u32 a))
  (if (<= (+ a 4) (ata-limit c))
      (mem-read 32 (wrap 32 (+ (ata-mem c) (logand a (ata-mask c)))) :le)
      (progn (bm-fault c) 0)))

(defun bm-move (c a n dir)
  "N bytes between the selected device's DMA phase (DIR) and bus address A on, in runs the mask keeps contiguous"
  (declare (type ata c) (type u64 a) (type u32 n dir))
  (let ((at a) (rest n))
    (declare (type u64 at) (type u32 rest))
    (loop while (> rest 0) do
      (let* ((off (logand at (ata-mask c)))
             (run (min rest (- (+ (ata-mask c) 1) off)))
             (ea (wrap 32 (+ (ata-mem c) off))))
        (declare (type u64 off run) (type u32 ea))
        (if (= dir +ata-dma-in+) (ata-dma-in c ea run) (ata-dma-out c ea run))
        (setq at (+ at run) rest (- rest run)))))
  nil)

(defun bm-run (c)
  "while Active and the selected device is in a DMA phase: its bytes, a descriptor's region after another"
  (declare (type ata c))
  (let ((dir (ata-dma-dir c)))
    (declare (type u32 dir))
    (when (and (bm-active-p c) (/= dir +ata-dma-none+))
      (if (/= dir (if (logbitp 3 (dev-reg c 0)) +ata-dma-in+ +ata-dma-out+))
          (dev-refuse c +rf-bm-dir+ "bmdma: Read or Write Control (command bit 3) is not the device's direction:"
                      " nothing moves")
          (loop while (and (bm-active-p c) (> (ata-dma-left c) 0)) do
            (let* ((p (ata-prd c))
                   (base (logand (bm-rd32 c p) #xFFFFFFFE))
                   (word (bm-rd32 c (wrap 32 (+ p 4))))
                   (cnt (if (= (logand word #xFFFE) 0) #x10000 (logand word #xFFFE))))
              (declare (type u32 p base word cnt))
              (when (bm-active-p c)                                    ; the table was memory
                (when (and (= (ata-prdoff c) 0) (/= (ash base -16) (ash (+ base cnt -1) -16)))
                  (dev-refuse c +rf-bm-64k+ "bmdma: a region across a 64 KiB boundary (" (hex base 8) "h, "
                              (udec cnt) " bytes) is moved as one region of memory"))
                (let* ((a (+ base (ata-prdoff c)))
                       (n (min (- cnt (ata-prdoff c)) (ata-dma-left c))))
                  (declare (type u64 a n))
                  (if (> (+ a n) (ata-limit c))
                      (progn (when (> (ata-limit c) a) (bm-move c a (- (ata-limit c) a) dir))
                             (bm-fault c))
                      (progn
                        (bm-move c a n dir)
                        (setf (ata-prdoff c) (+ (ata-prdoff c) n))
                        (when (= (ata-prdoff c) cnt)
                          (if (logbitp 31 word)
                              (setf (dev-reg c 0) (logand (dev-reg c 0) (lognot +bm-act+)))
                              (setf (ata-prd c) (wrap 32 (+ p 8)) (ata-prdoff c) 0))))))))))))
  nil)

;; a channel's two register words (0 and 4), in the baseline device's registers
(defdevice bmdma :size #x10 :lanes t :state (ata c :declared t))
(defdevreg bmdma command-status 0 :place (dev-reg c 0)
  :fields ((start 0) (to-memory 3) (specific-1 8 8)
           (active 16 1 :ro) (err 17 1 :w1c) (interrupt 18 1 :w1c) (dma-capable 21 2) (specific-3 24 8))
  ;; the status lane is stored before this, so a write of both clears what is left of the last transfer first
  :write ((cond ((and (logbitp 0 v) (not (logbitp 0 old)))
                 (setf (dev-reg c 0) (logior (dev-reg c 0) +bm-act+)
                       (ata-prd c) (logand (dev-reg c 4) #xFFFFFFFC) (ata-prdoff c) 0)
                 (bm-run c))
                ((and (not (logbitp 0 v)) (logbitp 0 old))
                 (setf (dev-reg c 0) (logand (dev-reg c 0) (lognot +bm-act+)))))))
(defdevreg bmdma prd-table 4 :place (dev-reg c 4) :keep #xFFFFFFFC)
;; ATA-BM-READ (c off) and ATA-BM-WRITE (c off v mask), OFF the byte offset 0 or 4
(define-device-access bmdma :read ata-bm-read :write ata-bm-write)
