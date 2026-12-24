;;;; encdec.lisp - the Southbridge's ENCDEC: its registers, its descriptor DMA engine and its interrupt.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSDEVHV] ("ENCDEC device") gives ENCDEC as Southbridge device 7 with
;;;; interrupt index 5 and MMIO regions at 0x240_0300_5000 and
;;;; 0x240_0300_6000 (4 KB each). It says that the FLASH device uses it, and
;;;; that the HDD's sectors pass through it to be encrypted or decrypted. No
;;;; document gives its registers. What follows is *our reading of Rebug
;;;; 4.84.2's LV1, unverified*:
;;;;
;;;; Registers (first region, 32-bit words):
;;;;   +000  the bus address of the first descriptor (0x00278D00)
;;;;   +004  control. LV1 sets bit 4 and clears bit 0 when it starts the
;;;;         device (0x00278D24); a write with bit 31 set starts a run, and
;;;;         LV1 writes bits 31 and 0 together (0x002793A4)
;;;;   +084  a word that LV1 writes for command 0x87 (EdecSBClear, 0x002754D4)
;;;;         and whose bits 3 and 2 it tests before it shows the HDD
;;;;         (0x00277944)
;;;;   +100  the interrupt reason. The handler (0x002772D4) reads it, writes
;;;;         the value back and reads it again; bit 1 set is a success
;;;;   +104  written 0xFFFFFFFF at start (0x00277938): the reasons that
;;;;         interrupt
;;;;   +200  LV1 starts a run only when this reads 0 (0x00279364)
;;;;
;;;; A descriptor is 32 bytes on the Southbridge's bus (built at 0x00278B54,
;;;; 0x00278C40, 0x00277C14):
;;;;   +00 source address   +04 source length
;;;;   +08 destination      +0C destination length
;;;;   +10 next descriptor  +18 flags (halfword): bit 15 set on each, bit 13
;;;;                        on the last, whose next is 0 (0x00277C70)
;;;;   +1A command (halfword): 0x44nn and 0x4Cnn read 16 bytes of parameters
;;;;       (a flash read gives the sector's index there), 0x42nn and 0x4Ann
;;;;       move the data (0x4A in place); the low nibble is a mode that LV1
;;;;       takes from the request (0x00278BD0)
;;;; An address with bit 31 set is in system memory, through ENCDEC's DMA
;;;; port (sb.lisp, port 12); one with bit 31 clear is in the Southbridge's
;;;; own space, as 0x1F00_0000 is the flash (a flash read is a chain of 0x44,
;;;; 0x42 pairs from 0x1F00_0000 + 512 k).
;;;;
;;;; Described: a write of +004 with bit 31 runs the chain from +000 at once.
;;;; Each move copies the source's bytes to the destination unchanged. Then
;;;; bit 31 of +004 clears, +100's bit 1 sets, and the interrupt line is
;;;; (+100 AND +104) not 0, on Southbridge interrupt source 5.
;;;;
;;;; Not described (each named once): the cipher. A move gives the bytes
;;;; unchanged in every mode, so encrypted data stays encrypted; the modes
;;;; seen are named. A source and destination of different lengths, an
;;;; unknown command, a fault on the bus and a chain of more than 4096
;;;; descriptors stop the run with +100's bit 1 clear and bit 0 set *(our
;;;; choice: LV1 takes any reason as an interrupt and bit 1 clear as a
;;;; failure)*. The other words keep
;;;; what is written and read 0 at reset. The descriptors are not written
;;;; back, as LV1 does not read them.

(in-package :sys.ps3.hw)

(defconstant +ed-base+ #x24003005000)      ; the two regions: 2048 words
(defconstant +ed-irq+ 5)                   ; the Southbridge interrupt source
(defconstant +ed-port+ 12)                 ; the DMA port (sb.lisp)
(defconstant +ed-max+ 4096)                ; the longest chain run

(declaim (type (simple-array u32 (2048)) *ed*) (type u32 *ed-said* *ed-modes*)
         (type (simple-array u8 (16)) *ed-param*))
(defparameter *ed* (make-array 2048 :element-type 'u32 :initial-element 0))
(defparameter *ed-param* (make-array 16 :element-type 'u8 :initial-element 0))  ; the last parameters read
(defparameter *ed-said* 0)                 ; bits: 0 lengths, 1 command, 2 fault, 3 chain length
(defparameter *ed-modes* 0)                ; bit m: mode m named

;;; The registers that the head of this file gives a meaning; every other word of the two regions keeps what is written.
(defdevice encdec :size #x2000 :rest (aref *ed* (ash off -2)) :rest-write ((setf (aref *ed* (ash off -2)) v)))
(defdevreg encdec chain   #x000 :place (aref *ed* #x00))
(defdevreg encdec control #x004 :place (aref *ed* #x01) :write ((when (logbitp 31 v) (encdec-run))))
(defdevreg encdec reason  #x100 :place (aref *ed* #x40) :fields ((ended 0 32 :w1c)) :write ((encdec-line)))
(defdevreg encdec enable  #x104 :place (aref *ed* #x41) :write ((encdec-line)))

(defun encdec-reset ()
  (dotimes (i 2048) (setf (aref *ed* i) 0))
  (dotimes (i 16) (setf (aref *ed-param* i) 0))
  (setq *ed-said* 0 *ed-modes* 0)
  nil)

(defun encdec-p (pa size)
  "1 when PA is a 4-byte word of ENCDEC's two regions"
  (declare (type u64 pa) (type u32 size))
  (if (and (= size 4) (>= pa +ed-base+) (< pa (+ +ed-base+ #x2000)) (= (logand pa 3) 0)) 1 0))

(defun encdec-line ()
  "drive source 5 from the reasons that interrupt"
  (sbpic-input +ed-irq+ (if (= (logand (devreg encdec reason) (devreg encdec enable)) 0) 0 1))
  nil)

(defun encdec-name (bit what at)
  (declare (type u32 bit what) (type u64 at))
  (unless (logbitp bit *ed-said*)
    (setq *ed-said* (logior *ed-said* (ash 1 bit)))
    (case bit
      (0 (say 1 "ps3: encdec: descriptor " (hex at 9) ": source and destination lengths differ (not described): the run stops"))
      (1 (say 1 "ps3: encdec: descriptor " (hex at 9) ": command " (hex what 4) " is not described: the run stops"))
      (2 (say 1 "ps3: encdec: descriptor " (hex at 9) ": an address the bus refuses: the run stops"))
      (t (say 1 "ps3: encdec: a chain longer than " (udec +ed-max+) " descriptors (not described): the run stops"))))
  nil)

(defun ed-ra (bus wr)
  "the real address of ENCDEC's bus address BUS (WR 1: a write), or +io-fault+"
  (declare (type u64 bus) (type u32 wr))
  (if (logbitp 31 bus) (sb-dma-ra +ed-port+ bus wr) (+ +sb-base+ (ldb (byte 31 0) bus))))

(defun ed-byte (bus)
  "the byte at ENCDEC's bus address BUS, or 256 on a fault"
  (declare (type u64 bus))
  (let ((ra (ed-ra bus 0)))
    (declare (type u64 ra))
    (if (= ra +io-fault+) 256 (phys-read ra 1))))

(defun ed-desc (at)
  "run the descriptor at bus address AT -> 1 when it is done, 0 when the run stops"
  (declare (type u64 at))
  (let ((ra (ed-ra at 0)))
    (declare (type u64 ra))
    (if (= ra +io-fault+)
        (progn (encdec-name 2 0 at) 0)
        (let* ((src (phys-read ra 4)) (sn (phys-read (+ ra 4) 4)) (dst (phys-read (+ ra 8) 4))
               (dn (phys-read (+ ra 12) 4)) (cmd (phys-read (+ ra 26) 2)) (op (ldb (byte 8 8) cmd)))
          (declare (type u64 src sn dst dn cmd op))
          (cond ((or (= op #x44) (= op #x4C))
                 (let ((ok 1))
                   (declare (type u32 ok))
                   (dotimes (i 16)
                     (let ((b (ed-byte (+ src i))))
                       (declare (type u64 b))
                       (if (= b 256) (setq ok 0) (setf (aref *ed-param* i) (ldb (byte 8 0) b)))))
                   (when (= ok 0) (encdec-name 2 0 at))
                   ok))
                ((or (= op #x42) (= op #x4A))
                 (let ((m (ldb (byte 4 0) cmd)))
                   (declare (type u32 m))
                   (unless (logbitp m *ed-modes*)
                     (setq *ed-modes* (logior *ed-modes* (ash 1 m)))
                     (say 1 "ps3: encdec: mode " (udec m) " (command " (hex cmd 4) "): the bytes move unchanged (the cipher is not described)")))
                 (if (/= sn dn)
                     (progn (encdec-name 0 0 at) 0)
                     (let ((ok 1))
                       (declare (type u32 ok))
                       (dotimes (i sn)
                         (when (= ok 1)
                           (let ((b (ed-byte (+ src i))) (wa (ed-ra (+ dst i) 1)))
                             (declare (type u64 b wa))
                             (if (or (= b 256) (= wa +io-fault+))
                                 (setq ok 0)
                                 (phys-write wa 1 b)))))
                       (when (= ok 0) (encdec-name 2 0 at))
                       ok)))
                (t (encdec-name 1 cmd at) 0))))))

(defun encdec-run ()
  "run the chain from +000; then +004's bit 31 clears and +100's bit 1 tells a run that reached its end"
  (let ((at (devreg encdec chain)) (n 0) (ok 1))
    (declare (type u64 at) (type u32 n ok))
    (loop
      (when (= ok 0) (return))
      (when (>= n +ed-max+) (encdec-name 3 0 0) (setq ok 0) (return))
      (when (= (ed-desc at) 0) (setq ok 0) (return))
      (let* ((ra (ed-ra at 0)) (flags (phys-read (+ ra 24) 2)) (next (phys-read (+ ra 16) 4)))
        (declare (type u64 ra flags next))
        (when (or (logbitp 13 flags) (= next 0)) (return))
        (setq at next n (+ n 1))))
    (setf (devreg encdec control) (logand (devreg encdec control) #x7FFFFFFF)
          (devreg encdec reason) (logior (devreg encdec reason) (if (= ok 1) 2 1)))
    (encdec-line)
    nil))

(define-device-access encdec :read encdec-word :write encdec-set-word)

(defun encdec-read (pa) (declare (type u64 pa)) (encdec-word (wrap 32 (- pa +ed-base+))))
(defun encdec-write (pa v) (declare (type u64 pa v)) (encdec-set-word (wrap 32 (- pa +ed-base+)) (wrap 32 v)) nil)
