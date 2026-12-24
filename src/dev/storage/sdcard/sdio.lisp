;;;; sdio.lisp - an SD card that has IO functions and no memory (SDIO): its commands, its common registers, its functions' data.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Such a card is a device behind the SD bus, a wireless card say, and not a store of blocks. It has function 0, its common
;;;; registers, and up to seven more, each a space of 128 KiB of bytes that are the device's own. A machine makes one with
;;;; SDIO-ATTACH and defines SDIO-IO, which moves the bytes of the functions, and SDIO-CIS, which gives the card's own
;;;; description of itself.
;;;;
;;;; The commands ([LINUXSDIO] include/linux/mmc/sdio.h, drivers/mmc/core/sdio.c, sdio_ops.c) are declared below.
;;;; CMD5 is ready at once, asked a voltage or not *(a driver was seen to ask with none until it is)*. After CMD3 and
;;;; CMD7 R1 has the state 15, which says that the card is of IO alone, and not ready for data (00001E00h) *(a driver
;;;; was seen to give up on any other)*. R5 has the card's state (13-12: 1 waits for a command, 2 moves data), a wrong
;;;; function (9), an address or a count out of range (8), and CMD52's byte (7-0). A memory card's commands get no
;;;; response.
;;;;
;;;; Function 0: the common registers from 0, those of function N from N x 100h, the description from 1000h. What is not here
;;;; as an effect is kept as it was written:
;;;;   02 enable, 03 ready: a function is ready as soon as it is enabled
;;;;   05 which functions ask for an interrupt, from the device (SDIO-ASK); 04 their enables, bit 0 for all
;;;;   06 aborts a function's transfer; its bit 3 resets the card's IO part
;;;;   10-11 function 0's block size, N x 100h + 10-11 function N's; one over 512 bytes is refused, said once

(in-package :dev.storage.sdcard)

(defconstant +io-cis+ #x1000)           ; where the card's description starts, and the end of the registers
(defconstant +io-cis-end+ #x18000)
(defconstant +r5-function+ #x200)
(defconstant +r5-range+ #x100)

;;; ---- what the machine defines again ----------------------------------------------------------------------------------

(declaim (notinline sdio-io sdio-cis sdio-enable))
(defun sdio-io (c fn addr ea n rising write)
  "N bytes between function FN's address ADDR (rising, or the same for all) and the flat EA, to the device where WRITE is 1"
  (declare (type sdcard c) (type u32 fn addr ea n rising write) (ignore c fn addr rising))
  (when (= write 0) (dotimes (i n) (mem-write 8 (+ ea i) #xFF)))
  nil)
(defun sdio-cis (c addr)
  "the byte ADDR, from 1000h, of the card's description of itself: tuples, FFh their end"
  (declare (type sdcard c) (type u32 addr) (ignore c addr))
  #xFF)
(defun sdio-enable (c fns)
  "the host enabled the functions FNS, a bit each, and no others"
  (declare (type sdcard c) (type u32 fns) (ignore c fns))
  nil)

;;; ---- the card ----------------------------------------------------------------------------------------------------------

(defun sdio-reset (c)
  "the IO part as power leaves it: nothing enabled, every register at its reset value"
  (declare (type sdcard c))
  (dotimes (i 2048) (setf (aref (sd-io-regs c) i) 0))
  (setf (aref (sd-io-regs c) 0) #x32    ; the registers of version 1.20 and 2.00 *(the version is this description's)*
        (aref (sd-io-regs c) 1) #x02
        (aref (sd-io-regs c) 8) #x03)   ; CMD52 during data, blocks in CMD53
  (dotimes (f 8)                        ; each function's description starts at 1000h x (f + 1)
    (setf (aref (sd-io-regs c) (+ (* #x100 f) #x0A)) (* #x10 (+ f 1))))
  (setf (sd-io-left c) 0 (sd-src c) +sd-src-none+)
  (sdio-enable c 0)
  nil)

(defun sdio-attach (c functions)
  "C is a card of FUNCTIONS (1 to 7) IO functions and no memory, in its slot"
  (declare (type sdcard c) (type u32 functions))
  (when (= (sd-io-ea c) 0) (setf (sd-io-ea c) (stage-alloc 64)))
  (setf (sd-io c) functions)
  (sd-power-up c))

(defun sdio-ask (c fns)
  "the functions FNS, a bit each from bit 1, ask for an interrupt -> 1 while the card does: one of them is enabled, and all are"
  (declare (type sdcard c) (type u32 fns))
  (setf (aref (sd-io-regs c) 5) (logand fns #xFE))
  (let ((on (aref (sd-io-regs c) 4)))
    (declare (type u8 on))
    (if (and (logbitp 0 on) (/= (logand fns on #xFE) 0)) 1 0)))

(defun sdio-block-size (c fn)
  (declare (type sdcard c) (type u32 fn))
  (let ((at (+ (* #x100 fn) #x10)))
    (logior (aref (sd-io-regs c) at) (ash (aref (sd-io-regs c) (+ at 1)) 8))))

;; Function 0's registers, one byte each.  An offset with no declaration is kept as written below 800h; the
;; description reads from 1000h
(defdevice sdio-common :size #x20000 :width 8 :state (sdcard c :declared t)
  :rest (cond ((< off 2048) (aref (sd-io-regs c) off))
              ((and (>= off +io-cis+) (< off +io-cis-end+)) (sdio-cis c off))
              (t 0))
  :rest-write ((when (< off 2048) (setf (aref (sd-io-regs c) off) v))))

(defun sdio-io-enable (c v)
  "02: the functions that the card has and V enables, ready at once (03)"
  (declare (type sdcard c) (type u32 v))
  (let ((on (logand v (logand (- (ash 2 (sd-io c)) 2) #xFE))))
    (declare (type u32 on))
    (setf (aref (sd-io-regs c) 2) on (aref (sd-io-regs c) 3) on)
    (sdio-enable c on))
  nil)

(defun sdio-io-abort (c v)
  "06: with its bit 3 the IO part reset, else the transfer aborted"
  (declare (type sdcard c) (type u32 v))
  (if (logbitp 3 v) (sdio-reset c) (setf (sd-io-left c) 0 (sd-src c) +sd-src-none+))
  nil)

;; the versions, 03, 05 and the capabilities, and every function's block of 09-0B: a write does nothing
(defdevreg sdio-common revisions    (#x00 :count 2) :access :ro :place (aref (sd-io-regs c) i))
(defdevreg sdio-common io-enable    #x02 :keep 0 :read (aref (sd-io-regs c) 2) :write ((sdio-io-enable c v)))
(defdevreg sdio-common io-ready     #x03 :access :ro :place (aref (sd-io-regs c) 3))
(defdevreg sdio-common int-pending  #x05 :access :ro :place (aref (sd-io-regs c) 5))
(defdevreg sdio-common io-abort     #x06 :keep 0 :read (aref (sd-io-regs c) 6) :write ((sdio-io-abort c v)))
(defdevreg sdio-common capability   (#x08 :count 4) :access :ro :place (aref (sd-io-regs c) (+ 8 i)))
(defdevreg sdio-common cis-pointer  (#x109 :count (3 7) :stride (1 #x100)) :access :ro
  :place (aref (sd-io-regs c) (+ #x109 (* #x100 i1) i0)))

(define-device-access sdio-common :read sdio-common-read :write sdio-common-write)

(defun sdio-move (c fn addr ea n rising write)
  "N bytes of function FN at the flat EA"
  (declare (type sdcard c) (type u32 fn addr ea n rising write))
  (if (/= fn 0)
      (sdio-io c fn addr ea n rising write)
      (dotimes (i n)
        (let ((a (if (= rising 1) (+ addr i) addr)))
          (declare (type u32 a))
          (if (= write 1)
              (sdio-common-write c a (mem-read 8 (+ ea i)))
              (mem-write 8 (+ ea i) (sdio-common-read c a))))))
  nil)

;;; ---- commands ------------------------------------------------------------------------------------------------------------

(defun sdio-r5 (c flags byte)
  (declare (type sdcard c) (type u32 flags byte))
  (setf (aref (sd-resp c) 0) (logior #x1000 flags byte))
  +sd-rsp-48+)

(defun sdio-direct (c write fn raw addr v)
  "CMD52"
  (declare (type sdcard c) (type u32 write fn raw addr v))
  (let ((ea (sd-io-ea c)))
    (declare (type u32 ea))
    (if (> fn (sd-io c))
        (sdio-r5 c +r5-function+ 0)
        (progn
          (when (= write 1)
            (mem-write 8 ea v)
            (sdio-move c fn addr ea 1 0 1))
          (when (or (= write 0) (= raw 1))
            (sdio-move c fn addr ea 1 0 0)
            (setq v (mem-read 8 ea)))
          (sdio-r5 c 0 v)))))

(defun sdio-extended (c write fn blocks rising addr count)
  "CMD53: the data's place kept for the controller's pulls"
  (declare (type sdcard c) (type u32 write fn blocks rising addr count))
  (let ((size (if (= blocks 1) (sdio-block-size c (min fn 7)) (if (= count 0) 512 count))))
    (declare (type u32 size))
    (cond ((> fn (sd-io c)) (sdio-r5 c +r5-function+ 0))
          ((or (= size 0) (> size 512))
           (unless (logbitp 1 (sd-said c))
             (setf (sd-said c) (logior (sd-said c) 2))
             (say 0 "sdcard: IO blocks of " (udec size) " bytes are refused: 1 to 512 are described"))
           (sdio-r5 c +r5-range+ 0))
          (t (setf (sd-io-fn c) fn (sd-io-at c) addr (sd-io-rising c) rising (sd-io-size c) size
                   (sd-io-left c) (if (= blocks 1) (if (= count 0) #xFFFFFFFF count) 1)
                   (sd-src c) (if (= write 1) +sd-src-io-write+ +sd-src-io-read+))
             (sdio-r5 c 0 0)))))

(defun sdio-chunk (c ea write)
  "the next block of the transfer at the flat EA -> its bytes, 0 where there is none"
  (declare (type sdcard c) (type u32 ea write))
  (let ((n (sd-io-size c)))
    (declare (type u32 n))
    (if (or (= (sd-io-left c) 0) (/= (sd-src c) (if (= write 1) +sd-src-io-write+ +sd-src-io-read+)))
        0
        (progn
          (sdio-move c (sd-io-fn c) (sd-io-at c) ea n (sd-io-rising c) write)
          (when (= (sd-io-rising c) 1) (setf (sd-io-at c) (logand (+ (sd-io-at c) n) #x1FFFF)))
          (when (/= (sd-io-left c) #xFFFFFFFF) (setf (sd-io-left c) (- (sd-io-left c) 1)))
          (when (= (sd-io-left c) 0) (setf (sd-src c) +sd-src-none+))
          n))))

;; a command is two items: its index and its argument
(defcommands sdio-card
  :width 32 :state (sdcard c) :with ((cmd u32) (arg u32)) :items ((k) (if (= k 0) cmd arg)) :answers u32
  :unknown (+sd-rsp-none+)
  :doc "the commands of an SD card of IO functions alone")

(definsn sdio-card io-send-op-cond "00000000000000000000000000000101 -------- window:9 ---------------" (:doc "CMD5")
  (if (> (sd-state c) +sd-ready+)
      +sd-rsp-none+
      (progn
        (when (/= window 0) (setf (sd-state c) +sd-ready+))
        (setf (sd-ocr c) +sd-ocr-busy+)
        ;; R4: ready (31), how many functions (30-28), no memory (27 clear), the window (23-0)
        (setf (aref (sd-resp c) 0) (logior (sd-ocr c) (ash (sd-io c) 28) +sd-ocr-window+))
        +sd-rsp-48+)))
(definsn sdio-card send-relative-addr "00000000000000000000000000000011" (:doc "CMD3: a new address, R6")
  (if (or (= (sd-state c) +sd-ready+) (= (sd-state c) +sd-stby+))
      (progn
        (setf (sd-rca c) (if (= (sd-rca c) 0) 1 (wrap 16 (+ (sd-rca c) 1))) (sd-state c) +sd-stby+
              (aref (sd-resp c) 0) (ash (sd-rca c) 16))
        +sd-rsp-48+)
      +sd-rsp-none+))
(definsn sdio-card select-card "00000000000000000000000000000111 rca:16 ----------------" (:doc "CMD7")
  (cond ((or (< (sd-state c) +sd-stby+) (/= rca (sd-rca c)))
         (when (= (sd-state c) +sd-tran+) (setf (sd-state c) +sd-stby+))
         +sd-rsp-none+)
        (t (setf (sd-state c) +sd-tran+ (aref (sd-resp c) 0) #x1E00) +sd-rsp-48+)))
(definsn sdio-card io-rw-direct
  "00000000000000000000000000110100 write:1 fn:3 raw:1 - addr:17 - data:8" (:doc "CMD52: a byte")
  (:when (= (sd-state c) +sd-tran+))
  (sdio-direct c write fn raw addr data))
(definsn sdio-card io-rw-extended
  "00000000000000000000000000110101 write:1 fn:3 blocks:1 rising:1 addr:17 count:9"
  (:doc "CMD53: bytes, or blocks (a count of 0: 512 bytes, or blocks until function 0's abort)")
  (:when (= (sd-state c) +sd-tran+))
  (sdio-extended c write fn blocks rising addr count))
(define-commands sdio-card :run sdio-run)

(defun sdio-command (c cmd arg)
  "a command to a card of IO functions alone -> its response"
  (declare (type sdcard c) (type u32 cmd arg))
  (sdio-run c cmd arg))
