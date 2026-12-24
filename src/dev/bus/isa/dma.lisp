;;;; dma.lisp - the PC's two 8237 DMA controllers: channels 0-3 of bytes, 5-7 of words, page registers, auto-init.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [8237A] (the 8237A datasheet) and the PC/AT's use of a pair of
;;;; them ([PCAT-TR], [ICH9] 5.4 *unverified*):
;;;;
;;;;   controller 1, ports 00h-0Fh: channels 0-3, a byte a transfer
;;;;   controller 2, ports C0h-DFh (its registers at the even ports, C0h +
;;;;     2 x the register): channels 4-7, a word a transfer; channel 4 is the
;;;;     cascade of controller 1 and moves nothing
;;;;   the page registers, ports 81h-8Fh: address bits 23:16 of a channel
;;;;     (87h 0, 83h 1, 81h 2, 82h 3, 8Fh 4, 8Bh 5, 89h 6, 8Ah 7); the others
;;;;     are scratch bytes that read back. Port 80h is the machine's (a POST
;;;;     code), not here.
;;;;
;;;; Each controller's registers by number (A3:A0): 0-7 a channel's base and
;;;; current address (even) and count (odd), two bytes through the byte
;;;; pointer flip-flop, low byte first; 8 status (read: TC bits 3:0, cleared
;;;; by the read, requests 7:4) and command (write: bit 2 disables the
;;;; controller); 9 the request register; 10 one channel's mask bit; 11 the
;;;; mode (bits 1:0 the channel, 3:2 the transfer: 0 verify, 1 write to
;;;; memory, 2 read from memory; bit 4 auto-initialise, bit 5 the address
;;;; down, bits 7:6 demand, single, block, cascade); 12 clears the
;;;; flip-flop; 13 the master clear (read: the temporary register); 14
;;;; clears every mask bit; 15 writes every mask bit (and reads them, as the
;;;; ICH9's does *unverified*).
;;;;
;;;; The address a transfer reaches: a byte channel's page x 64 KiB + its
;;;; 16-bit address; a word channel's page bits 7:1 x 128 KiB + its address
;;;; x 2. The address counter is 16 bits and wraps inside the page: the page
;;;; register does not count, so a byte buffer that crosses a 64 KiB
;;;; boundary (128 KiB for words) wraps to the page's start. The count is
;;;; transfers - 1: the transfer at which it passes from 0 to FFFFh is the
;;;; terminal count (TC): the status's TC bit is set; with auto-initialise
;;;; the current address and count take the base ones again, else the
;;;; channel's mask bit is set and it moves nothing more.
;;;;
;;;; A card moves data when it needs it (its DREQ answered at once):
;;;; ISADMA-READ takes a byte or a word from memory for the card (a channel
;;;; in read mode), ISADMA-WRITE gives one to memory (write mode). Each
;;;; answers the data with +ISADMA-TC+ when that transfer was the terminal
;;;; count, or +ISADMA-NONE+ when the channel moves nothing (masked, the
;;;; controller disabled, the other direction, cascade). Verify mode counts
;;;; and touches no memory. Memory is the machine's physical memory as the
;;;; core's wide space (src/dev/dev: DEV-DMA-READ8).
;;;;
;;;; Not described, each refused once by name: memory-to-memory transfers
;;;; (command bit 0), the request register's software requests (a card's
;;;; DREQ is what starts a transfer here), demand and block mode's timing
;;;; (a transfer happens when the card asks, as in single mode).

(in-package :dev.bus.isa)

(defconstant +isadma-tc+ #x10000)
(defconstant +isadma-none+ #x80000000)

(defconstant +rf-m2m+ 0)
(defconstant +rf-request+ 1)

(defmacro dma-array (type n init) `(make-array ,n :element-type ',type :initial-element ,init))

(defstruct (isadma (:conc-name isadma-))
  (base-addr (dma-array u32 8 0) :type (simple-array u32 (8)))
  (base-count (dma-array u32 8 0) :type (simple-array u32 (8)))
  (cur-addr (dma-array u32 8 0) :type (simple-array u32 (8)))
  (cur-count (dma-array u32 8 0) :type (simple-array u32 (8)))
  (modereg (dma-array u8 8 0) :type (simple-array u8 (8)))
  (page (dma-array u8 16 0) :type (simple-array u8 (16)))    ; ports 80h-8Fh by their low 4 bits
  (mask (dma-array u8 2 #xF) :type (simple-array u8 (2)))    ; a controller's mask bits
  (status (dma-array u8 2 0) :type (simple-array u8 (2)))    ; TC bits 3:0, requests 7:4
  (command (dma-array u8 2 0) :type (simple-array u8 (2)))
  (flip (dma-array u8 2 0) :type (simple-array u8 (2)))      ; the byte pointer: 1 the high byte next
  (temp (dma-array u8 2 0) :type (simple-array u8 (2)))
  (refused 0 :type u32))

;; the page register's port (its low 4 bits) of each channel
(defun page-port (ch)
  (declare (type u32 ch))
  (case ch (0 7) (1 3) (2 1) (3 2) (4 15) (5 11) (6 9) (t 10)))

(defmacro refuse-once (d bit &rest items)
  `(unless (logbitp ,bit (isadma-refused ,d))
     (setf (isadma-refused ,d) (logior (isadma-refused ,d) (ash 1 ,bit)))
     (say 0 "isa dma: " ,@items)))

(defun isadma-reset (d)
  (declare (type isadma d))
  (dotimes (c 8)
    (setf (aref (isadma-base-addr d) c) 0 (aref (isadma-base-count d) c) 0 (aref (isadma-cur-addr d) c) 0
          (aref (isadma-cur-count d) c) 0 (aref (isadma-modereg d) c) 0))
  (dotimes (p 16) (setf (aref (isadma-page d) p) 0))
  (dotimes (k 2)
    (setf (aref (isadma-mask d) k) #xF (aref (isadma-status d) k) 0 (aref (isadma-command d) k) 0
          (aref (isadma-flip d) k) 0 (aref (isadma-temp d) k) 0))
  nil)

(defun master-clear (d k)
  "controller K's master clear: the command, status, flip-flop and temporary register cleared, every mask bit set"
  (declare (type isadma d) (type u32 k))
  (setf (aref (isadma-command d) k) 0 (aref (isadma-status d) k) 0 (aref (isadma-flip d) k) 0
        (aref (isadma-temp d) k) 0 (aref (isadma-mask d) k) #xF)
  nil)

(defun flip-next (d k)
  "controller K's byte pointer -> the byte it pointed at (0 low, 1 high), then toggled"
  (declare (type isadma d) (type u32 k))
  (let ((f (aref (isadma-flip d) k)))
    (setf (aref (isadma-flip d) k) (logxor f 1))
    f))

;;; ---- the ports: both controllers' registers and the page registers --------------------------------

(defun half-read (d k v)
  "the half of V that controller K's byte pointer names"
  (declare (type isadma d) (type u32 k v))
  (if (= (flip-next d k) 1) (ldb (byte 8 8) v) (ldb (byte 8 0) v)))

(defun half-write (d k v old)
  "OLD with the half that controller K's byte pointer names replaced by V"
  (declare (type isadma d) (type u32 k v old))
  (if (= (flip-next d k) 1) (dpb v (byte 8 8) old) (dpb v (byte 8 0) old)))

(defun status-read (d k)
  "controller K's status; the read clears the TC bits"
  (declare (type isadma d) (type u32 k))
  (let ((s (aref (isadma-status d) k)))
    (setf (aref (isadma-status d) k) (logand s #xF0))
    s))

(defdevice isadma-ports :size #x100 :width 8 :state (isadma d :declared t) :rest #xFF)
;; a channel's address (even) and count (odd) are two bytes each; a write sets the base and the current register at once
(defdevreg isadma-ports address0 (#x00 :count 4 :stride 2) :keep 0 :read-acts t
  :read (half-read d 0 (aref (isadma-cur-addr d) i))
  :write ((let ((a (half-write d 0 v (aref (isadma-base-addr d) i))))
            (setf (aref (isadma-base-addr d) i) a (aref (isadma-cur-addr d) i) a))))
(defdevreg isadma-ports count0 (#x01 :count 4 :stride 2) :keep 0 :read-acts t
  :read (half-read d 0 (aref (isadma-cur-count d) i))
  :write ((let ((n (half-write d 0 v (aref (isadma-base-count d) i))))
            (setf (aref (isadma-base-count d) i) n (aref (isadma-cur-count d) i) n))))
(defdevreg isadma-ports address1 (#xC0 :count 4 :stride 4) :keep 0 :read-acts t
  :read (half-read d 1 (aref (isadma-cur-addr d) (+ 4 i)))
  :write ((let ((a (half-write d 1 v (aref (isadma-base-addr d) (+ 4 i)))))
            (setf (aref (isadma-base-addr d) (+ 4 i)) a (aref (isadma-cur-addr d) (+ 4 i)) a))))
(defdevreg isadma-ports count1 (#xC2 :count 4 :stride 4) :keep 0 :read-acts t
  :read (half-read d 1 (aref (isadma-cur-count d) (+ 4 i)))
  :write ((let ((n (half-write d 1 v (aref (isadma-base-count d) (+ 4 i)))))
            (setf (aref (isadma-base-count d) (+ 4 i)) n (aref (isadma-cur-count d) (+ 4 i)) n))))
(defdevreg isadma-ports status (#x08 :count 2 :stride #xC8) :access :ro :read-acts t :read (status-read d i))
(defdevreg isadma-ports command (#x08 :count 2 :stride #xC8) :access :wo :place (aref (isadma-command d) i)
  :write ((when (logbitp 0 v) (refuse-once d +rf-m2m+ "memory-to-memory transfers (command bit 0) are not described"))))
(defdevreg isadma-ports request (#x09 :count 2 :stride #xC9) :access :wo :keep 0
  :write ((when (logbitp 2 v) (refuse-once d +rf-request+ "a software request (register 9) is not described: a card's DREQ starts a transfer"))))
(defdevreg isadma-ports mask-one (#x0A :count 2 :stride #xCA) :access :wo :keep 0
  :write ((let ((bit (ash 1 (logand v 3))))
            (declare (type u32 bit))
            (setf (aref (isadma-mask d) i)
                  (if (logbitp 2 v) (logior (aref (isadma-mask d) i) bit) (logand (aref (isadma-mask d) i) (logxor bit #xF)))))))
(defdevreg isadma-ports mode (#x0B :count 2 :stride #xCB) :access :wo :keep 0
  :write ((setf (aref (isadma-modereg d) (+ (* 4 i) (logand v 3))) v)))
(defdevreg isadma-ports clear-flip-flop (#x0C :count 2 :stride #xCC) :access :wo :keep 0
  :write ((setf (aref (isadma-flip d) i) 0)))
(defdevreg isadma-ports temporary (#x0D :count 2 :stride #xCD) :access :ro :place (aref (isadma-temp d) i))
(defdevreg isadma-ports master-clear (#x0D :count 2 :stride #xCD) :access :wo :keep 0 :write ((master-clear d i)))
(defdevreg isadma-ports clear-mask (#x0E :count 2 :stride #xCE) :access :wo :keep 0
  :write ((setf (aref (isadma-mask d) i) 0)))
(defdevreg isadma-ports masks (#x0F :count 2 :stride #xCF) :place (aref (isadma-mask d) i) :keep #x0F :ones #xF0)
(defdevreg isadma-ports page (#x80 :count 16) :place (aref (isadma-page d) i))
(define-device-access isadma-ports :read isadma-ports-read :write isadma-ports-write)

(defun isadma-port-read (d port)
  "the byte at PC port PORT: 00h-0Fh controller 1, C0h-DFh controller 2 (even ports), 80h-8Fh the page registers"
  (declare (type isadma d) (type u32 port))
  (if (< port #x100) (isadma-ports-read d port) #xFF))

(defun isadma-port-write (d port v)
  "V's low byte written to PC port PORT"
  (declare (type isadma d) (type u32 port v))
  (when (< port #x100) (isadma-ports-write d port (logand v #xFF)))
  nil)

;;; ---- a card's transfers -----------------------------------------------------------------------------

(defun isadma-masked (d ch)
  "1 when channel CH moves nothing: its mask bit, its controller disabled, or (a channel of controller 2) the
   cascade from controller 1 masked or disabled"
  (declare (type isadma d) (type u32 ch))
  (let ((k (ash ch -2)) (c (logand ch 3)))
    (declare (type u32 k c))
    (if (or (logbitp c (aref (isadma-mask d) k)) (logbitp 2 (aref (isadma-command d) k))
            (and (= k 0) (or (logbitp 0 (aref (isadma-mask d) 1)) (logbitp 2 (aref (isadma-command d) 1)))))
        1 0)))

(defun isadma-mode (d ch) "channel CH's mode byte" (declare (type isadma d) (type u32 ch)) (aref (isadma-modereg d) ch))
(defun isadma-auto (d ch) "1 when channel CH auto-initialises" (declare (type isadma d) (type u32 ch))
  (ldb (byte 1 4) (aref (isadma-modereg d) ch)))

(defun isadma-addr (d ch)
  "the physical address channel CH's next transfer reaches"
  (declare (type isadma d) (type u32 ch))
  (let ((page (aref (isadma-page d) (page-port ch))) (a (aref (isadma-cur-addr d) ch)))
    (declare (type u32 page a))
    (if (>= ch 4)
        (logior (ash (logand page #xFE) 16) (ash a 1))
        (logior (ash page 16) a))))

(defun isadma-count (d ch)
  "channel CH's current count: the transfers left - 1 (FFFFh after the terminal count of a channel that does not
   auto-initialise)"
  (declare (type isadma d) (type u32 ch))
  (aref (isadma-cur-count d) ch))

(defun isadma-set-dreq (d ch level)
  "channel CH's DREQ at LEVEL: the status's request bit (a card asks while it wants data)"
  (declare (type isadma d) (type u32 ch level))
  (let ((k (ash ch -2)) (bit (ash 1 (+ 4 (logand ch 3)))))
    (declare (type u32 k bit))
    (setf (aref (isadma-status d) k)
          (if (= level 1) (logior (aref (isadma-status d) k) bit) (logand (aref (isadma-status d) k) (logxor bit #xFF)))))
  nil)

(defun dma-step (d ch)
  "channel CH's address and count after a transfer -> +ISADMA-TC+ when it was the terminal count, else 0"
  (declare (type isadma d) (type u32 ch))
  (let ((m (aref (isadma-modereg d) ch)) (k (ash ch -2)))
    (declare (type u32 m k))
    (setf (aref (isadma-cur-addr d) ch)
          (logand (if (logbitp 5 m) (- (aref (isadma-cur-addr d) ch) 1) (+ (aref (isadma-cur-addr d) ch) 1)) #xFFFF))
    (if (= (aref (isadma-cur-count d) ch) 0)
        (progn
          (setf (aref (isadma-status d) k) (logior (aref (isadma-status d) k) (ash 1 (logand ch 3))))
          (if (logbitp 4 m)
              (setf (aref (isadma-cur-addr d) ch) (aref (isadma-base-addr d) ch)
                    (aref (isadma-cur-count d) ch) (aref (isadma-base-count d) ch))
              (setf (aref (isadma-cur-count d) ch) #xFFFF
                    (aref (isadma-mask d) k) (logior (aref (isadma-mask d) k) (ash 1 (logand ch 3)))))
          +isadma-tc+)
        (progn (setf (aref (isadma-cur-count d) ch) (- (aref (isadma-cur-count d) ch) 1)) 0))))

(defun usable (d ch want)
  "1 when channel CH moves data now in the direction WANT (2 read from memory, 1 write to memory) or verifies"
  (declare (type isadma d) (type u32 ch want))
  (let ((m (aref (isadma-modereg d) ch)))
    (declare (type u32 m))
    (if (or (= (isadma-masked d ch) 1) (= ch 4) (= (ldb (byte 2 6) m) 3)
            (not (or (= (ldb (byte 2 2) m) want) (= (ldb (byte 2 2) m) 0))))
        0 1)))

(defun isadma-read (d ch)
  "a transfer from memory to the card on channel CH -> the byte (channels 0-3) or word (5-7), with +ISADMA-TC+ on
   the terminal count; +ISADMA-NONE+ when the channel moves nothing"
  (declare (type isadma d) (type u32 ch))
  (if (= (usable d ch 2) 0)
      +isadma-none+
      (let* ((pa (isadma-addr d ch))
             (v (cond ((= (ldb (byte 2 2) (aref (isadma-modereg d) ch)) 0) 0)
                      ((>= ch 4) (logior (dev-dma-read8 pa) (ash (dev-dma-read8 (+ pa 1)) 8)))
                      (t (dev-dma-read8 pa)))))
        (declare (type u32 pa v))
        (logior v (dma-step d ch)))))

(defun isadma-write (d ch v)
  "a transfer from the card to memory on channel CH of the byte or word V -> 0, with +ISADMA-TC+ on the terminal
   count; +ISADMA-NONE+ when the channel moves nothing"
  (declare (type isadma d) (type u32 ch v))
  (if (= (usable d ch 1) 0)
      +isadma-none+
      (let ((pa (isadma-addr d ch)))
        (declare (type u32 pa))
        (unless (= (ldb (byte 2 2) (aref (isadma-modereg d) ch)) 0)
          (dev-dma-write8 pa (logand v #xFF))
          (when (>= ch 4) (dev-dma-write8 (+ pa 1) (ldb (byte 8 8) v))))
        (dma-step d ch))))
