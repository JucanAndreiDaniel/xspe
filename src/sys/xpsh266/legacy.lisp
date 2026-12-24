;;;; legacy.lisp - the PIIX3's ISA-side devices: the 8259 pair and ELCR, the 8254 and port 61h, the RTC, the 8237 pair, APM, F0h, CF9h; port 92h; the i8042.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PIIX3's own I/O registers ([PIIX3] Table 5, 2.4-2.9) over the models
;;;; of src/dev:
;;;;
;;;;   00h-0Fh, C0h-DFh, 81h-8Fh  the 8237 pair (src/dev/bus/isa); no transfer is
;;;;                     described (no device on the board asks for one yet)
;;;;   80h               the DMA page register 80h, which the BIOS writes its
;;;;                     POST codes to: kept, the last said at the end
;;;;   20h-21h, A0h-A1h  the 8259 pair (src/dev/irq/i8259), the slave on IR2
;;;;   4D0h-4D1h         ELCR1, ELCR2 (IRQ 0, 1, 2, 8, 13 always edge)
;;;;   40h-43h           the 8254 (src/dev/timer/i8254): counter 0 on IRQ0, counter
;;;;                     2's GATE and OUT on port 61h
;;;;   61h               NMI status and control: bit 0 counter 2's GATE, 1 the
;;;;                     speaker's data, 4 the refresh request toggle (each
;;;;                     15 us *(unverified: the refresh counter, counter 1,
;;;;                     is not read)*), 5 counter 2's OUT
;;;;   70h-73h           the PIIX3's RTC CS# (XBCS bit 0): no chip is on it.
;;;;                     The BIOS clears the bit; the RTC is the Super I/O's
;;;;                     (sio.lisp)
;;;;   B2h-B3h           APMC (an SMI, piix3.lisp) and APMS
;;;;   F0h               the coprocessor error: a write clears IGNNE#
;;;;   CF9h              Reset Control: RCPU (bit 2) from 0 to 1 resets, hard
;;;;                     with bit 1, else INIT ([PIIX3] 2.5.4.3)
;;;;
;;;; On ISA, the Super I/O's (sio.lisp): the i8042 (src/dev/input/ps2), its KBC at
;;;; 60h and 64h with IRQ 1, IRQ 12, its output port's A20 and reset; and
;;;; port 92h, *(unverified: the Super I/O's, as on other boards of the
;;;; 440FX; [PIIX3] says only that 92h is "always forwarded to the ISA Bus")*:
;;;; bit 1 the A20 gate, bit 0 a write of 1 an INIT.
;;;;
;;;; The CMOS RAM is battery backed: the run starts it all zeros but for the
;;;; clock's registers *(the board's own NVRAM state is the firmware's: the BIOS
;;;; finds a bad checksum and writes its defaults)*.

(in-package :sys.xpsh266)

(declaim (type i8259 *pic-m* *pic-s*) (type i8254 *pit*) (type rtc *rtc*) (type isadma *isadma*)
         (type dev.input.ps2:kbc *kbc*)
         (type u32 *rtc-index* *rtc-index2* *post* *isa-lines* *kbc-lines* *posts*))
(defparameter *pic-m* (make-i8259))
(defparameter *pic-s* (make-i8259 :slave-p 1))
(defparameter *pit* (make-i8254))
(defparameter *rtc* (make-rtc))
(defparameter *isadma* (make-isadma))
(defparameter *kbc* (dev.input.ps2:make-kbc))
(defparameter *rtc-index* 0)
(defparameter *rtc-index2* 0)
(defparameter *post* 0)
(defparameter *posts* 0)              ; POST codes written
(defparameter *isa-lines* 0)          ; ISA IRQ 0-15 from the devices, a bit each
(defparameter *kbc-lines* 0)

;; the last 64 POST codes, said at the end with --log 2
(declaim (type (simple-array u8 (64)) *post-trail*))
(defparameter *post-trail* (make-array 64 :element-type 'u8 :initial-element 0))

(defun pit-now () (floor (* *ticks* +i8254-hz+) +cpu-hz+))
(defun rtc-now () (floor (* *ticks* +rtc-hz+) +cpu-hz+))

;;; ---- the interrupt lines ----------------------------------------------------------------------------

(declaim (type u32 *pci-lines*))
(defparameter *pci-lines* 0)          ; PIRQ A-D levels, a bit each (board.lisp)

(defun pic-update ()
  "the 8259 pair's inputs: the ISA lines and the PIRQs PIRQRC routes ([PIIX3] 2.2.10: a routed IRQ's ISA input is
   masked out), the slave's INT on the master's IR2"
  (let ((lines *isa-lines*))
    (declare (type u32 lines))
    (dotimes (i 4)
      (let ((irq (pirq-route i)))
        (declare (type u32 irq))
        (when (< irq 16)
          (setq lines (if (logbitp i *pci-lines*) (logior lines (ash 1 irq)) lines)))))
    (dotimes (n 8) (i8259-set-line *pic-s* n (ldb (byte 1 (+ n 8)) lines)))
    (dotimes (n 8) (unless (= n 2) (i8259-set-line *pic-m* n (ldb (byte 1 n) lines))))
    (i8259-set-line *pic-m* 2 (if (>= (i8259-pending *pic-s*) 0) 1 0)))
  nil)

(defun isa-line (n level)
  "ISA IRQ N (0-15) at LEVEL"
  (declare (type u32 n level))
  (setq *isa-lines* (if (= level 1) (logior *isa-lines* (ash 1 n)) (logand *isa-lines* (wrap 32 (lognot (ash 1 n))))))
  (pic-update)
  nil)

(defun pulse (n) (declare (type u32 n)) (isa-line n 1) (isa-line n 0) nil)

;;; ---- the PIIX3's registers ------------------------------------------------------------------------

;; the 8-bit ports of this file (LEGACY-P), the port number the offset; a write of F0h does nothing, a read is all ones
(defdevice legacy-ports :size #x1000 :width 8 :rest #xFF)
(defdevreg legacy-ports dma0 (#x00 :count 16) :keep 0
  :read (isadma-port-read *isadma* i) :read-acts t :write ((isadma-port-write *isadma* i v)))
(defdevreg legacy-ports pic-m (#x20 :count 2) :keep 0
  :read (pic-port-read (+ #x20 i)) :read-acts t :write ((pic-port-write (+ #x20 i) v)))
(defdevreg legacy-ports pit (#x40 :count 4) :keep 0
  :read (i8254-read *pit* i (pit-now)) :read-acts t :write ((i8254-write *pit* i (logand v #xFF) (pit-now))))
(defdevreg legacy-ports portb #x61 :var *portb* :keep #x0F   ; bit 0 is counter 2's GATE
  :read (portb-read) :write ((i8254-set-gate *pit* 2 (logand v 1) (pit-now))))
(defdevreg legacy-ports post #x80 :place *post*              ; also the DMA page register 80h
  :write ((post-write v) (isadma-port-write *isadma* #x80 v)))
(defdevreg legacy-ports dma-page (#x81 :count 15) :keep 0
  :read (isadma-port-read *isadma* (+ #x81 i)) :read-acts t :write ((isadma-port-write *isadma* (+ #x81 i) v)))
(defdevreg legacy-ports port92 #x92 :keep 0                  ; bit 1 the A20 gate, bit 0 a write of 1 an INIT
  :read (if (= *a20-mask* #xFFFFFFFF) 2 0)
  :write ((a20-set (ldb (byte 1 1) v)) (when (logbitp 0 v) (setq *reset-req* 2))))
(defdevreg legacy-ports pic-s (#xA0 :count 2) :keep 0
  :read (pic-port-read (+ #xA0 i)) :read-acts t :write ((pic-port-write (+ #xA0 i) v)))
(defdevreg legacy-ports apmc #xB2 :keep 0 :read (c8-byte *isab* #xAA) :write ((apmc-written)))
(defdevreg legacy-ports apms #xB3 :var *apms*)
(defdevreg legacy-ports dma1 (#xC0 :count 32) :keep 0
  :read (isadma-port-read *isadma* (+ #xC0 i)) :read-acts t :write ((isadma-port-write *isadma* (+ #xC0 i) v)))
(defdevreg legacy-ports elcr1 #x4D0 :place (i8259-level-mask *pic-m*) :keep #xF8)
(defdevreg legacy-ports elcr2 #x4D1 :place (i8259-level-mask *pic-s*) :keep #xDE)
;; Reset Control: RCPU from 0 to 1 resets, hard with SRST (bit 1), else INIT; SRST alone reads back
(defdevreg legacy-ports rc #xCF9 :var *rc* :keep #x02
  :write ((when (and (not (logbitp 2 old)) (logbitp 2 v)) (setq *reset-req* (if (logbitp 1 v) 1 2)))))
(define-device-access legacy-ports :read legacy-read8 :write legacy-write8)

(defun pic-port-read (port)
  (declare (type u32 port))
  (prog1 (i8259-read (if (< port #x80) *pic-m* *pic-s*) (logand port 1)) (pic-update)))

(defun pic-port-write (port v)
  (declare (type u32 port v))
  (i8259-write (if (< port #x80) *pic-m* *pic-s*) (logand port 1) (logand v #xFF))
  (pic-update)
  nil)

(defun portb-read ()
  (let ((refresh (logand (floor *ticks* (floor +cpu-hz+ 66666)) 1)))
    (declare (type u32 refresh))
    (logior (logand *portb* 3) (ash refresh 4) (ash (i8254-out *pit* 2 (pit-now)) 5))))

(defun post-write (v)
  (declare (type u32 v))
  (setq *post* (logand v #xFF))
  (setf (aref *post-trail* (logand *posts* 63)) *post*)
  (setq *posts* (+ *posts* 1))
  (say 3 "xpsh266: POST " (hex *post* 2))
  nil)

(defun say-posts ()
  "the last POST codes, the oldest first"
  (let ((n (min *posts* 64)))
    (declare (type u32 n))
    (dotimes (k n)
      (say 2 "xpsh266: POST trail " (hex (aref *post-trail* (logand (+ (- *posts* n) k) 63)) 2))))
  nil)

;;; ---- the i8042 ------------------------------------------------------------------------------------

(defun a20-set (open)
  (declare (type u32 open))
  (let ((m (if (= open 1) #xFFFFFFFF #xFFEFFFFF)))
    (declare (type u32 m))
    (unless (= m *a20-mask*) (setq *a20-mask* m) (map-changed)))
  nil)

(defun i8042-sync ()
  "the lines, A20 and the reset request after the controller changed (IRQ 12 only with XBCS bit 4, [PIIX3] 2.2.9)"
  (let ((l (dev.input.ps2:kbc-lines *kbc*)))
    (declare (type u32 l))
    (unless (= l *kbc-lines*)
      (unless (= (logand (logxor l *kbc-lines*) 1) 0) (isa-line 1 (logand l 1)))
      (unless (= (logand (logxor l *kbc-lines*) 2) 0) (isa-line 12 (ash l -1)))
      (setq *kbc-lines* l)))
  (a20-set (dev.input.ps2:kbc-a20 *kbc*))
  (when (= (dev.input.ps2:kbc-reset-request *kbc*) 1)
    (dev.input.ps2:kbc-reset-taken *kbc*)
    (setq *reset-req* 2))
  nil)

(defun i8042-read (port)
  "a read; one of 60h takes the byte and lowers its line, which the next byte raises again (an edge)"
  (declare (type u32 port))
  (let ((was *kbc-lines*))
    (declare (type u32 was))
    (prog1 (dev.input.ps2:kbc-read *kbc* port)
      (when (and (= port #x60) (/= was 0))
        (let ((l (dev.input.ps2:kbc-lines *kbc*)))
          (declare (type u32 l))
          (unless (= (logand was l 1) 0) (isa-line 1 0) (setq *kbc-lines* (logand *kbc-lines* 2)))
          (unless (= (logand was l 2) 0) (isa-line 12 0) (setq *kbc-lines* (logand *kbc-lines* 1)))))
      (i8042-sync))))

(defun i8042-write (port v)
  (declare (type u32 port v))
  (dev.input.ps2:kbc-write *kbc* port (logand v #xFF))
  (i8042-sync)
  nil)

;;; ---- the ports as one decode (board.lisp calls it for 8-bit accesses) ---------------------------------

(defun legacy-p (port)
  "PORT is one of this file's"
  (declare (type u32 port))
  (or (< port #x10) (and (>= port #x20) (<= port #x21)) (and (>= port #x40) (<= port #x43))
      (= port #x61)
      (and (>= port #x80) (<= port #x8F)) (= port #x92) (and (>= port #xA0) (<= port #xA1))
      (and (>= port #xB2) (<= port #xB3)) (and (>= port #xC0) (<= port #xDF)) (= port #xF0)
      (and (>= port #x4D0) (<= port #x4D1)) (= port #xCF9)))

(defun legacy-reset ()
  (i8259-reset *pic-m*) (i8259-reset *pic-s*)
  (i8254-reset *pit*)
  (rtc-reset *rtc*) (rtc-set-epoch *rtc* 1767225600)   ; 2026-01-01 00:00 UTC: a fixed start, the run the same each time
  (isadma-reset *isadma*)
  (dev.input.ps2:kbc-reset *kbc*)
  (legacy-ports-registers-reset)
  (setq *rtc-index* 0 *rtc-index2* 0 *isa-lines* 0 *kbc-lines* 0 *pci-lines* 0)
  nil)
