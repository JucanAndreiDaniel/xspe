;;;; cart.lisp - the Game Boy's cartridge: its header, its memory bank controller, its RAM and clock, the saves.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PANDOCS "The Cartridge Header", "MBC1", "MBC2", "MBC3", "MBC5", "No MBC"].
;;;; The header's type byte ($0147) names the controller and what it carries
;;;; (RAM, a battery, MBC3's clock); $0148 the ROM's size, 32 KiB << N; $0149 the
;;;; RAM's (MBC2 has its 512 half-bytes built in). The ROM sits in guest memory at
;;;; +CART-ROM+, the RAM at +CART-RAM+; a read of ROM past the image's size wraps
;;;; to its size (the bank number masked to the bits the ROM needs).
;;;;
;;;;   none   32 KiB at $0000-$7FFF; RAM, if the header says, at $A000-$BFFF
;;;;   MBC1   RAM enable ($A in the low nibble), a 5-bit bank at $2000 (0 reads as
;;;;          1), a 2-bit register at $4000 (RAM bank, or ROM bits 5-6), the mode at
;;;;          $6000: mode 1 lets the 2-bit register bank $0000-$3FFF and the RAM too
;;;;   MBC2   address bit 8 picks RAM enable or the 4-bit ROM bank (0 is 1); the
;;;;          RAM's 512 half-bytes repeat over $A000-$BFFF, their high nibble 1 (a
;;;;          choice: Pan Docs leaves it undefined)
;;;;   MBC3   a 7-bit bank (0 is 1), RAM banks 0-7 or the clock's registers $08-$0C
;;;;          at $4000, the latch at $6000 (a write of 0 then 1)
;;;;   MBC5   9-bit bank ($2000 the low 8, $3000 the 9th; 0 is 0), RAM banks 0-15
;;;;
;;;; The MBC1 multicarts' wiring, MMM01, MBC6, MBC7, HuC1, HuC3, the camera and
;;;; TAMA5 are not described: an image that names one is refused by name.
;;;;
;;;; The clock (MBC3): seconds, minutes, hours, a 9-bit day counter with its
;;;; carry, the halt bit [PANDOCS "MBC3"], counted from the machine's own time
;;;; (its dots: a second is 4194304 of them), so a run is the same every time; the
;;;; host's date is not read. The latch copies the counters into the registers
;;;; the program reads.
;;;;
;;;; The saves (--saves): battery RAM, and the clock's registers after it, in the
;;;; file gb/NAME.sav of the platform's file system root (--fs-root), NAME the
;;;; image's file name; read at boot (a missing file leaves the RAM at $FF, a
;;;; choice; one that cannot be read stops the run) and written back once a frame
;;;; when the RAM changed (lib's DEFINE-CARTRIDGE-SAVE: whole beside the old one,
;;;; what a longer file has past them kept). Without --saves nothing is kept and
;;;; the RAM starts at $FF every run.

(in-package :sys.gb)

(defconstant +cart-rom-max+ #x00800000)

(defconstant +mbc-none+ 0)
(defconstant +mbc1+ 1)
(defconstant +mbc2+ 2)
(defconstant +mbc3+ 3)
(defconstant +mbc5+ 5)

(declaim (type u8 *cart-mbc* *cart-battery* *cart-rtc* *ram-on* *mbc1-mode* *mbc-ram-bank* *mbc1-hi* *rtc-latch*
               *cart-dirty* *saves* *cart-name-len*)
         (type u32 *cart-rom-size* *cart-ram-size* *mbc-rom-bank* *cart-name*)
         (type (simple-array u8 (5)) *rtc* *rtc-latched*)
         (type u64 *rtc-dots*))
(defparameter *cart-mbc* +mbc-none+)
(defparameter *cart-battery* 0)
(defparameter *cart-rtc* 0)
(defparameter *cart-rom-size* 0)
(defparameter *cart-ram-size* 0)
(defparameter *ram-on* 0)               ; RAM (and the clock) enabled
(defparameter *mbc-rom-bank* 1)         ; the bank register(s) as written: MBC1's 5 bits, MBC3's 7, MBC5's 9
(defparameter *mbc1-hi* 0)              ; MBC1's 2-bit register
(defparameter *mbc1-mode* 0)
(defparameter *mbc-ram-bank* 0)         ; MBC3's and MBC5's RAM bank (MBC3: $08-$0C a clock register)
(defparameter *rtc* (make-array 5 :element-type 'u8 :initial-element 0))          ; S M H DL DH, counting
(defparameter *rtc-latched* (make-array 5 :element-type 'u8 :initial-element 0))  ; what the program reads
(defparameter *rtc-latch* 1)            ; the last value written to $6000-$7FFF
(defparameter *rtc-dots* 0)             ; dots toward the next second
(defparameter *cart-dirty* 0)           ; 1: the RAM or the clock changed since the last save
(defparameter *saves* 0)                ; --saves
(defparameter *cart-name* 0)            ; the image's file name (staging) and its length, for the save's name
(defparameter *cart-name-len* 0)

(defun rom-banks () (max 2 (floor *cart-rom-size* #x4000)))

(defun bank-mask (n)
  "N masked to the bits the ROM's bank count needs"
  (declare (type u32 n))
  (mod n (rom-banks)))

(defun cart-bank0 ()
  "the bank $0000-$3FFF shows"
  (if (and (= *cart-mbc* +mbc1+) (= *mbc1-mode* 1)) (bank-mask (ash *mbc1-hi* 5)) 0))

(defun cart-bankx ()
  "the bank $4000-$7FFF shows"
  (case *cart-mbc*
    (1 (bank-mask (logior (ash *mbc1-hi* 5) (if (= (logand *mbc-rom-bank* #x1F) 0) 1 (logand *mbc-rom-bank* #x1F)))))
    (2 (bank-mask (if (= (logand *mbc-rom-bank* #x0F) 0) 1 (logand *mbc-rom-bank* #x0F))))
    (3 (bank-mask (if (= (logand *mbc-rom-bank* #x7F) 0) 1 (logand *mbc-rom-bank* #x7F))))
    (5 (bank-mask (logand *mbc-rom-bank* #x1FF)))
    (t 1)))

(defun cart-ram-bank ()
  "the RAM bank $A000-$BFFF shows"
  (case *cart-mbc*
    (1 (if (= *mbc1-mode* 1) *mbc1-hi* 0))
    ((3 5) *mbc-ram-bank*)
    (t 0)))

;; MBC3's clock registers [PANDOCS "MBC3"]: a write sets the counter and the copy that the program reads
(defdevice gb-clock :size 8 :width 8)
(defdevreg gb-clock seconds   0 :place (aref *rtc* 0) :keep #x3F
  :write ((setf (aref *rtc-latched* 0) (aref *rtc* 0)) (setq *rtc-dots* 0)))
(defdevreg gb-clock minutes   1 :place (aref *rtc* 1) :keep #x3F :write ((setf (aref *rtc-latched* 1) (aref *rtc* 1))))
(defdevreg gb-clock hours     2 :place (aref *rtc* 2) :keep #x1F :write ((setf (aref *rtc-latched* 2) (aref *rtc* 2))))
(defdevreg gb-clock days-low  3 :place (aref *rtc* 3) :write ((setf (aref *rtc-latched* 3) (aref *rtc* 3))))
(defdevreg gb-clock days-high 4 :place (aref *rtc* 4) :keep #xC1 :write ((setf (aref *rtc-latched* 4) (aref *rtc* 4))))
(define-device-access gb-clock :write clock-write)

(defun rtc-write (r v)
  "a write to clock register R (0 S, 1 M, 2 H, 3 DL, 4 DH): the counter and the latched copy"
  (declare (type u8 r v))
  (clock-write r v)
  (setq *cart-dirty* 1)
  nil)

;; the controllers' registers, each over a range of the ROM's space; MBC2's two are picked by address bit 8, which the
;; cartridge's map turns into the ranges of the others
(defdevice gb-mbc :size #x10000 :width 8)
(defdevreg gb-mbc ram-enable (#x0000 :count #x2000) :access :wo :keep 0 :when (/= *cart-mbc* +mbc-none+)
  :write ((setq *ram-on* (if (= (logand v #x0F) #x0A) 1 0))))
(defdevreg gb-mbc mbc1-bank (#x2000 :count #x2000) :access :wo :place *mbc-rom-bank* :keep #x1F :when (= *cart-mbc* +mbc1+))
(defdevreg gb-mbc mbc2-bank (#x2000 :count #x2000) :access :wo :place *mbc-rom-bank* :keep #x0F :when (= *cart-mbc* +mbc2+))
(defdevreg gb-mbc mbc3-bank (#x2000 :count #x2000) :access :wo :place *mbc-rom-bank* :keep #x7F :when (= *cart-mbc* +mbc3+))
;; MBC5: the low 8 bits below $3000, the 9th from there on
(defdevreg gb-mbc mbc5-bank (#x2000 :count #x2000) :access :wo :keep 0 :when (= *cart-mbc* +mbc5+)
  :write ((setq *mbc-rom-bank* (if (< i #x1000)
                                   (logior (logand *mbc-rom-bank* #x100) v)
                                   (logior (logand *mbc-rom-bank* #xFF) (ash (logand v 1) 8))))))
(defdevreg gb-mbc mbc1-upper (#x4000 :count #x2000) :access :wo :place *mbc1-hi* :keep #x03 :when (= *cart-mbc* +mbc1+))
(defdevreg gb-mbc ram-bank (#x4000 :count #x2000) :access :wo :place *mbc-ram-bank* :keep #x0F
  :when (or (= *cart-mbc* +mbc3+) (= *cart-mbc* +mbc5+)))
(defdevreg gb-mbc mbc1-mode (#x6000 :count #x2000) :access :wo :place *mbc1-mode* :keep #x01 :when (= *cart-mbc* +mbc1+))
;; MBC3's latch: a write of 0 then 1 copies the clock
(defdevreg gb-mbc mbc3-latch (#x6000 :count #x2000) :access :wo :keep 0 :when (= *cart-mbc* +mbc3+)
  :write ((when (and (= *rtc-latch* 0) (= v 1)) (dotimes (k 5) (setf (aref *rtc-latched* k) (aref *rtc* k))))
          (setq *rtc-latch* v)))
(define-device-access gb-mbc :write mbc-write)

;;; ---- the cartridge's space: ROM at $0000-$7FFF, its RAM at $A000-$BFFF ------------------------------

(defbusmap cart (:bits 16 :sizes (8) :open #xFF :peek (8))
  (bank0       #x0000 #x4000 :rom +cart-rom+ :from (* (cart-bank0) #x4000) :wraps *cart-rom-size*
               :when (> *cart-rom-size* 0))
  (bankx       #x4000 #x4000 :rom +cart-rom+ :from (* (cart-bankx) #x4000) :wraps *cart-rom-size*
               :when (> *cart-rom-size* 0))
  ;; a write there is the controller's; MBC2 tells its two registers apart by address bit 8
  (mbc2-enable (:decode #xC100 #x0000) :write (mbc-write #x0000 v) :when (= *cart-mbc* +mbc2+))
  (mbc2-select (:decode #xC100 #x0100) :write (mbc-write #x2000 v) :when (= *cart-mbc* +mbc2+))
  (mbc         #x0000 #x8000 :write (mbc-write off v))
  ;; MBC2's half-bytes, their high nibble 1
  (halves      #xA000 #x2000 :mirror #x200 :read (logior #xF0 (logand (mem-read 8 (+ +cart-ram+ off)) #x0F))
               :write (mem-write 8 (+ +cart-ram+ off) (logand v #x0F)) :after-write (setq *cart-dirty* 1) :quiet t
               :when (and (= *ram-on* 1) (= *cart-mbc* +mbc2+)))
  ;; MBC3's clock in the RAM's place: the register that the bank names, and nothing past the five
  (clock       #xA000 #x2000 :value (aref *rtc-latched* (- *mbc-ram-bank* 8)) :write (rtc-write (- *mbc-ram-bank* 8) v)
               :when (and (= *ram-on* 1) (= *cart-mbc* +mbc3+) (<= 8 *mbc-ram-bank* #x0C)))
  (no-clock    #xA000 #x2000 :read #xFF :write :ignored :when (and (= *cart-mbc* +mbc3+) (> *mbc-ram-bank* #x0C)))
  (ram         #xA000 #x2000 :ram +cart-ram+ :from (* (cart-ram-bank) #x2000) :wraps *cart-ram-size*
               :after-write (setq *cart-dirty* 1) :when (and (= *ram-on* 1) (> *cart-ram-size* 0))))

(defun rtc-second ()
  "one second more on the clock's counters, with their carries; the day counter's carry stays until written"
  (setq *cart-dirty* 1)
  (if (< (aref *rtc* 0) 59)
      (setf (aref *rtc* 0) (+ (aref *rtc* 0) 1))
      (progn
        (setf (aref *rtc* 0) 0)
        (if (< (aref *rtc* 1) 59)
            (setf (aref *rtc* 1) (+ (aref *rtc* 1) 1))
            (progn
              (setf (aref *rtc* 1) 0)
              (if (< (aref *rtc* 2) 23)
                  (setf (aref *rtc* 2) (+ (aref *rtc* 2) 1))
                  (progn
                    (setf (aref *rtc* 2) 0)
                    (rtc-day)))))))
  nil)

(defun rtc-day ()
  "the 9-bit day counter one more; past 511 it wraps and its carry (DH bit 7) is set"
  (let* ((dh (aref *rtc* 4)) (d (+ (logior (aref *rtc* 3) (ash (logand dh 1) 8)) 1)))
    (declare (type u8 dh) (type u32 d))
    (setf (aref *rtc* 3) (logand d #xFF)
          (aref *rtc* 4) (logior (logand dh #xC0) (logand (ash d -8) 1) (if (> d #x1FF) #x80 0))))
  nil)

(defun rtc-tick (dots)
  "the clock after DOTS more dots, unless halted (DH bit 6): a second every 4194304 dots"
  (declare (type u32 dots))
  (when (and (= *cart-rtc* 1) (not (logbitp 6 (aref *rtc* 4))))
    (setq *rtc-dots* (+ *rtc-dots* dots))
    (loop while (>= *rtc-dots* 4194304) do
      (setq *rtc-dots* (- *rtc-dots* 4194304))
      (rtc-second)))
  nil)

;;; ---- the header and the image ---------------------------------------------------------------------

(defun cart-kind (type)
  "the header's type byte -> the controller (or #xFF: one not described), with the battery and the clock set"
  (declare (type u8 type))
  (setq *cart-battery* (case type ((#x03 #x06 #x09 #x0F #x10 #x13 #x1B #x1E) 1) (t 0))
        *cart-rtc* (case type ((#x0F #x10) 1) (t 0)))
  (case type
    ((#x00 #x08 #x09) +mbc-none+)
    ((#x01 #x02 #x03) +mbc1+)
    ((#x05 #x06) +mbc2+)
    ((#x0F #x10 #x11 #x12 #x13) +mbc3+)
    ((#x19 #x1A #x1B #x1C #x1D #x1E) +mbc5+)
    (t #xFF)))

(defun cart-has-ram (type)
  "1 when the header's type byte carries RAM beside the controller"
  (declare (type u8 type))
  (case type ((#x02 #x03 #x08 #x09 #x10 #x12 #x13 #x1A #x1B #x1D #x1E) 1) (t 0)))

(defun cart-ram-bytes (code)
  "the header's RAM size code -> bytes"
  (declare (type u8 code))
  (case code (2 #x2000) (3 #x8000) (4 #x20000) (5 #x10000) (t 0)))

(defun cart-power-on ()
  "the controller's registers at power on: all 0, the ROM bank reading as 1 [PANDOCS \"MBC1\"]; MBC5's, which
   reads 0 as bank 0, is 1 (mooneye's emulator-only/mbc5 programs call bank 1 before writing it, and pass on a
   genuine MBC5 [MOONEYE])"
  (setq *ram-on* 0 *mbc-rom-bank* (if (= *cart-mbc* +mbc5+) 1 0) *mbc1-hi* 0 *mbc1-mode* 0 *mbc-ram-bank* 0
        *rtc-latch* 1 *cart-dirty* 0)
  nil)

(defun cart-load (i)
  "the image named by command-line argument I into the slot -> 0, or an error (said): too large, too small, or
   a controller that is not described"
  (declare (type u32 i))
  (let* ((name (stage-alloc 4096)) (len (host-arg i name 4000)) (h (if (< len 0) -1 (host-file-open name len))))
    (if (< h 0)
        (progn (say 0 "cart: cannot open the cartridge image") fmt-e-io)
        (let ((size (host-file-size h)))
          (cond ((or (< size #x150) (> size +cart-rom-max+))
                 (host-file-close h)
                 (say 0 "cart: the image is " (dec size) " bytes: a cartridge image is 336 bytes (its header) to "
                      "8 MiB")
                 fmt-e-format)
                (t
                 (let ((n (host-file-read h 0 +cart-rom+ (wrap 32 size))))
                   (host-file-close h)
                   (if (< n size)
                       fmt-e-io
                       (let* ((type (mem-read 8 (+ +cart-rom+ #x147))) (mbc (cart-kind type)))
                         (setq *cart-rom-size* (wrap 32 size))
                         (if (= mbc #xFF)
                             (progn
                               (say 0 "cart: the header's type " (hex type 2) " names a controller that is not "
                                    "described (MBC1, MBC2, MBC3 and MBC5 are; src/sys/gb/README.md)")
                               fmt-e-unsupported)
                             (progn
                               (setq *cart-mbc* mbc
                                     *cart-ram-size* (if (= mbc +mbc2+) 512
                                                         (if (= (cart-has-ram type) 1)
                                                             (cart-ram-bytes (mem-read 8 (+ +cart-rom+ #x149))) 0)))
                               (setq *cart-name* (path-name-start name len) *cart-name-len* (- len (- (path-name-start name len) name)))
                               (cart-power-on)
                               0)))))))))))

(defun cart-say ()
  "the cartridge's line: its controller, its sizes, what it carries"
  (when (>= *fmt-verbose* 1)
    (host-write-string "cart: ")
    (host-write-string (case *cart-mbc* (1 "MBC1") (2 "MBC2") (3 "MBC3") (5 "MBC5") (t "no MBC")))
    (host-write-string ", ROM ") (host-write-udec (floor *cart-rom-size* 1024))
    (host-write-string " KiB, RAM ") (host-write-udec *cart-ram-size*) (host-write-string " bytes")
    (when (= *cart-battery* 1) (host-write-string ", battery"))
    (when (= *cart-rtc* 1) (host-write-string ", clock"))
    (host-newline))
  nil)

;;; ---- the saves (--saves) -------------------------------------------------------------------------

(declaim (type u32 *save-buf*))
(defparameter *save-buf* 0)             ; staging: the path

(define-cartridge-save save-file-load save-file-store "gb" *cart-name* *cart-name-len* *save-buf* +cart-ram+)

(defun save-bytes ()
  "the save's bytes: the RAM's, and the clock's five after them"
  (+ *cart-ram-size* (if (= *cart-rtc* 1) 5 0)))

(defun cart-save-load ()
  "the battery's RAM (and the clock's registers) from the save, with --saves and a battery; else the RAM at $FF -> 0, or
   FMT-E-IO for a save that is there and cannot be read (said)"
  (let ((clock (+ +cart-ram+ *cart-ram-size*)) (n 0))
    (declare (type u32 clock) (type s64 n))
    (dotimes (j *cart-ram-size*) (mem-write 8 (+ +cart-ram+ j) #xFF))
    (dotimes (j 5) (mem-write 8 (+ clock j) 0))
    (when (and (= *saves* 1) (= *cart-battery* 0))
      (say 0 "cart: --saves given, but the cartridge has no battery: nothing of this image is saved"))
    (when (and (= *saves* 1) (= *cart-battery* 1) (> (save-bytes) 0))
      (setq n (save-file-load (save-bytes)))
      (cond ((= n -2) (return-from cart-save-load fmt-e-io))
            ((< n 0)
             (say 1 "cart: no save yet (gb/" (text *cart-name* *cart-name-len*) ".sav): the RAM starts at $FF"))
            (t
             (when (= *cart-rtc* 1)
               (dotimes (j 5) (setf (aref *rtc* j) (mem-read 8 (+ clock j)) (aref *rtc-latched* j) (aref *rtc* j))))
             (unless (>= n *cart-ram-size*)
               (say 0 "cart: the save has " (dec n) " bytes of the RAM's " (udec *cart-ram-size*)
                    ": the rest stays $FF"))))))
  (setq *cart-dirty* 0)
  0)

(defun cart-save ()
  "the battery's RAM (and the clock) back to the save, once a frame when it changed (--saves)"
  (when (and (= *saves* 1) (= *cart-battery* 1) (= *cart-dirty* 1) (> (save-bytes) 0))
    (when (= *cart-rtc* 1)
      (dotimes (j 5) (mem-write 8 (+ +cart-ram+ *cart-ram-size* j) (aref *rtc* j))))
    (setq *cart-dirty* (save-file-store (save-bytes))))
  nil)

;; a loaded state brings the save memory of its time
(define-saves-over-states (cart-save) *cart-dirty*)
