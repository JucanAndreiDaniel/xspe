;;;; io7.lisp - the ARM7's registers at 04000000h, for an ARM7 that runs its program.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2016-2026 melonDS team
;;;;
;;;; The ARM7's own registers where it has them, the board's shared devices
;;;; where they are one (GBATEK "DS I/O Map" *(unverified)*, [MELONDS]
;;;; src/NDS.cpp's ARM7IORead and ARM7IOWrite):
;;;;
;;;;   004h DISPSTAT   its own (lcd.lisp), 006h VCOUNT the line
;;;;   0B0h-0DFh       DMA 4-7, its four channels (dma7.lisp)
;;;;   100h-10Eh       its four timers (src/sys/gbads/timers.lisp: the
;;;;                   running CPU's, the board's second)
;;;;   130h KEYINPUT   the keys (io.lisp's), 132h KEYCNT its own, 134h RCNT
;;;;                   kept (it lets the RTC's interrupt through), 136h EXTKEYIN X, Y, the pen, the hinge (io.lisp's)
;;;;   120h-12Bh       the serial port's data and SIOCNT (128h): kept, nothing is
;;;;                   connected and no transfer runs, as the GBA's
;;;;                   (src/sys/gba/io.lisp) *(unverified)*
;;;;   138h RTC        the RTC chip's serial port (rtc.lisp)
;;;;   180h-188h       the IPC port's ARM7 side (ipc.lisp), 04100000h its
;;;;                   receive FIFO
;;;;   1A0h-1AFh, 04100010h  the card slot (card.lisp), while EXMEMCNT
;;;;                   gives it to the ARM7: bit 11
;;;;   1C0h SPICNT, 1C2h SPIDATA  the SPI bus (spi.lisp)
;;;;   204h EXMEMSTAT  EXMEMCNT: its low 7 bits the ARM7's own, the
;;;;                   others as the ARM9 set them
;;;;   206h WIFIWAITCNT  kept, while POWCNT2 powers the Wi-Fi
;;;;   208h IME, 210h IE, 214h IF  its own (the board's second CPU's: the
;;;;                   running CPU's *IME*, *IE*, *IF*)
;;;;   240h VRAMSTAT  which of the VRAM banks C and D it has (vram.lisp)
;;;;   241h WRAMSTAT   WRAMCNT, as the ARM9 set it
;;;;   300h POSTFLG, 301h HALTCNT (1 is the GBA mode, 2 halts it, 3 is
;;;;                   sleep), 304h POWCNT2,
;;;;                   308h BIOSPROT
;;;;   400h-51Fh       the sound (spu.lisp)
;;;;   04800000h-0480FFFFh  the Wi-Fi's registers and RAM (wifi.lisp)
;;;;   04FFFA1Ch       no$gba's debug port, the ARM7's own line (io.lisp)
;;;;
;;;; The high halves of IME, IPCFIFOCNT, BIOSPROT and POWCNT2 read 0 and keep nothing
;;;; (a word's access reaches them). Every other register reads 0 and keeps
;;;; nothing: counted, its offset said
;;;; the first time (*IO7-UNKNOWN*), and each one at --log 2.
;;;;
;;;; HALTCNT's GBA mode turns the console into a GBA until its power goes off:
;;;; the DS ends there, which is said, and so does the run. No GBA is in this
;;;; build to go on with.
;;;;
;;;; Sleep stops the whole board (arm7cpu.lisp). What wakes it is an interrupt
;;;; raised that the ARM7's IE has. Asleep, two are raised: the keypad's, by
;;;; the ARM7's KEYCNT (KEYPAD7-IRQ-CHECK), and the RTC's. [MELONDS] also
;;;; raises one when the lid opens (the ARM7's interrupt 22): xspe has no
;;;; input for the lid, which stays open (EXTKEYIN bit 7 is 0), so that one
;;;; is never raised.

(in-package :sys.nds)

(declaim (type u16 *keycnt7* *biosprot*) (type u8 *postflg7*) (type u64 *io7-unknown*))
(defparameter *keycnt7* 0)
(defparameter *biosprot* 0)
(defparameter *postflg7* 1)
(defparameter *io7-unknown* 0)
(declaim (type (simple-array u16 (6)) *sio7*))
(defparameter *sio7* (make-array 6 :element-type 'u16 :initial-element 0))   ; 120h-12Bh, the serial port's

(defun io7-reset ()
  (setq *keycnt7* 0 *rcnt7* #x8000 *powcnt2* 0 *biosprot* 0 *postflg7* 1 *io7-unknown* 0)
  (dotimes (i 6) (setf (aref *sio7* i) 0))
  (dma7-reset)
  (spi-reset)
  (rtc-reset)
  (wifi-reset)
  nil)

(defun io7-unknown (what a)
  "a register this file does not describe, read or written"
  (declare (type u32 a))
  (setq *io7-unknown* (+ *io7-unknown* 1))
  (when (once 4)
    (say 0 "nds: the ARM7 reaches registers not described (the first at " (hex a 8) "): they read 0, keep nothing"))
  (when (>= *fmt-verbose* 2)
    (if (= what 0) (say 2 "arm7 io: read " (hex a 8)) (say 2 "arm7 io: write " (hex a 8))))
  nil)

(defmacro irq7-ie () "the ARM7's IE, whichever CPU runs" '(if (= *running-cpu* 1) *ie* (aref *irq-bank* 4)))

(defun haltcnt-write (mode)
  "HALTCNT's bits 6-7: 2 halts the ARM7 until IE AND IF; 3 is sleep (arm7cpu.lisp); 1 is the GBA mode,
   where the DS ends"
  (declare (type u32 mode))
  (cond ((= mode 2) (setq *arm7-halted* 1))
        ((= mode 3)
         (setq *board-asleep* 1 *arm7-cycles* *cycles*)
         ;; asleep only the keypad's and the RTC's interrupts come, each if IE has it and KEYCNT or RCNT lets it
         (unless (or (and (logbitp +irq-keypad+ (irq7-ie)) (logbitp 14 *keycnt7*))
                     (and (logbitp +irq-rtc+ (irq7-ie)) (= (logand *rcnt7* #xC100) #x8100)))
           (when (once 61)
             (say 0 "nds: the ARM7 sleeps with neither the keypad's nor the RTC's interrupt on (IE " (hex (irq7-ie) 8)
                  ", KEYCNT " (hex *keycnt7* 4) ", RCNT " (hex *rcnt7* 4) "): nothing here wakes it"))))
        ((= mode 1)
         (say 0 "nds: the ARM7 starts the GBA mode (HALTCNT's mode 1): the DS ends here, and this build has no GBA")
         (setq *board-stop* 2)))
  nil)

;;; ---- the registers -------------------------------------------------------------------------------

;; halfwords, 04000000h + OFF; IO7-MAP finds the chips that are not here
(defdevice io7 :size #x2000 :width 16 :order :le :lanes t
  :rest (progn (io7-unknown 0 (+ #x04000000 off)) 0)
  :rest-write ((io7-unknown 1 (+ #x04000000 off))))
(defdevreg io7 dispstat #x004 :access :ro :read (dispstat7-read) :write ((dispstat7-write written mask)))
(defdevreg io7 vcount #x006 :access :ro :read *vcount*)
(defdevreg io7 dma (#x0B0 :count 24) :access :ro :read (dma7-read (wrap 32 (* 2 i)))
  :write ((dma7-write (wrap 32 (* 2 i)) written mask)))
;; the count is read, the reload written
(defdevreg io7 timers (#x100 :count 8) :access :ro :place (timer-written (wrap 32 (+ #x100 (* 2 i))))
  :read (timer-read (wrap 32 (+ #x100 (* 2 i)))) :moves t :write ((timer-write (wrap 32 (+ #x100 (* 2 i))) v)))
(defdevreg io7 sio (#x120 :count 6) :place (aref *sio7* i))     ; 120h-12Bh, the serial port's
(defdevreg io7 keyinput #x130 :access :ro :read *keyinput*)
(defdevreg io7 keycnt #x132 :place *keycnt7*)
(defdevreg io7 rcnt #x134 :place *rcnt7*)
(defdevreg io7 extkeyin #x136 :access :ro :read *extkeyin*)
;; a byte written to 139h alone does nothing, as [MELONDS]'s ARM7IOWrite8 has it
(defdevreg io7 rtc #x138 :access :ro :read (rtc-read)
  :write ((unless (= mask #xFF00) (rtc-write written (if (= mask #xFFFF) 0 1)))))
(defdevreg io7 ipcsync #x180 :access :ro :place (aref *ipc2-sync* 1) :read (ipc2-sync-read 1)
  :write ((ipc2-sync-write 1 v)))
;; the error bit (4000h) kept is no 1 written: a write to the other byte leaves it
(defdevreg io7 ipcfifocnt #x184 :access :ro :place (aref *ipc2-cnt* 1) :read (ipc2-cnt-read 1)
  :write ((ipc2-cnt-write 1 (logior (logand v #xBFFF) (logand written #x4000)))))
(defdevreg io7 unused186 #x186 :access :ro :read 0)
(defdevreg io7 card (#x1A0 :count 8) :access :ro              ; the card slot, the ARM7's while EXMEMCNT bit 11
  :read (if (logbitp 11 *exmemcnt*) (read16 (wrap 32 (+ #x1A0 (* 2 i)))) 0)
  :write ((when (logbitp 11 *exmemcnt*) (write16 (wrap 32 (+ #x1A0 (* 2 i))) written mask))))
(defdevreg io7 key2-seed (#x1B0 :count 6) :access :ro :read 0)    ; 1B0h-1BBh, written only, and nothing sees them
(defdevreg io7 spicnt #x1C0 :access :ro :place *spicnt* :read (spicnt-read)
  :write ((spicnt-write (wrap 16 (logior (logand v #xCF03) written)))))
(defdevreg io7 spidata #x1C2 :access :ro :read (spidata-read)
  :write ((when (/= (logand mask #xFF) 0) (spidata-write (logand written #xFF)))))
;; bits 0-6 the ARM7's own, the others the ARM9's to write
(defdevreg io7 exmemstat #x204 :place *exmemcnt7* :keep #x7F
  :read (wrap 16 (logior (logand *exmemcnt* #xFF80) *exmemcnt7*)))
(defdevreg io7 wifiwaitcnt #x206 :access :ro :place *wifi-waitcnt* :read (if (logbitp 1 *powcnt2*) *wifi-waitcnt* 0)
  :write ((when (logbitp 1 *powcnt2*) (setq *wifi-waitcnt* (logand v #x3F)))))
(defdevreg io7 ime #x208 :place *ime* :keep 1)
(defdevreg io7 unused20a #x20A :access :ro :read 0)
(defdevreg io7 ie-low #x210 :place (ldb (byte 16 0) *ie*))
(defdevreg io7 ie-high #x212 :place (ldb (byte 16 16) *ie*))
(defdevreg io7 if-low #x214 :place (ldb (byte 16 0) *if*) :fields ((pending 0 16 :w1c)))
(defdevreg io7 if-high #x216 :place (ldb (byte 16 16) *if*) :fields ((pending 0 16 :w1c)))
;; and WRAMSTAT in the high byte; a write is as to a register not described
(defdevreg io7 vramstat #x240 :access :ro :read (wrap 16 (logior (ash *wramcnt* 8) (vramstat)))
  :write ((io7-unknown 1 #x04000240)))
;; and HALTCNT, the high byte
(defdevreg io7 postflg #x300 :access :ro :read *postflg7*
  :write ((when (/= (logand mask #xFF) 0) (setq *postflg7* (logior *postflg7* (logand written 1))))
          (when (/= (logand mask #xFF00) 0) (haltcnt-write (ldb (byte 2 14) written)))))
(defdevreg io7 unused306 #x306 :access :ro :read 0)
(defdevreg io7 powcnt2 #x304 :access :ro :place *powcnt2* :write ((powcnt2-write v)))
;; written once
(defdevreg io7 biosprot #x308 :access :ro :place *biosprot* :write ((when (= old 0) (setq *biosprot* v))))
(defdevreg io7 unused30a #x30A :access :ro :read 0)
(define-device-access io7 :read read7-16 :write write7-16 :parts (io7-part-read io7-part-write))

(defun keypad7-irq-check (before)
  "the ARM7's keypad interrupt, as [MELONDS]'s CheckKeyIRQ: raised as KEYCNT's condition comes to hold, KEYINPUT
   BEFORE and now"
  (declare (type u16 before))
  (when (logbitp 14 *keycnt7*)
    (let* ((want (logand *keycnt7* #x3FF)) (was (logand before want)) (is (logand *keyinput* want)))
      (when (if (logbitp 15 *keycnt7*)
                (and (/= was 0) (= is 0))                ; all of them held (a 0 bit)
                (and (= was want) (/= is want)))         ; any of them
        (board-irq-raise-cpu 1 +irq-keypad+))))
  nil)

(defbusmap io7-map (:bits 24 :order :le :sizes (8 16 32) :aligned t
                    :default (:read (progn (io7-unknown 0 (+ #x04000000 a)) 0) :write (io7-unknown 1 (+ #x04000000 a))))
  ;; the ports that take a whole word; the card slot's while it is the ARM7's
  (ipc-send   #x000188 4 :sizes (32) :write (ipc2-send 1 v))
  (romctrl    #x0001A4 4 :sizes (32) :when (logbitp 11 *exmemcnt*) :write (card-romctrl-write v))
  (sound      #x000400 #x120 :read (spu-read (* 8 bytes) (+ #x04000000 a)) :write (spu-write (* 8 bytes) (+ #x04000000 a) v))
  (registers  #x000000 #x2000 :width 16 :read io7-part-read :write io7-part-write)
  (ipc-recv   #x100000 1 :read (ipc2-recv 1))
  (card-data  #x100010 1 :when (logbitp 11 *exmemcnt*) :read (card-data-read))
  (card-shut  #x100010 1 :read 0)
  (wifi       #x800000 #x10000 :read (wifi-read (* 8 bytes) (+ #x04000000 a)) :write (wifi-write (* 8 bytes) (+ #x04000000 a) v))
  (debug-port #xFFFA1C 1 :write (debug-char 1 (logand v #xFF))))

(defun io7-read (width a)
  "WIDTH bits of the ARM7's register at A (04xxxxxxh)"
  (declare (type u8 width) (type u32 a))
  (case width (8 (io7-map-read8 a)) (16 (io7-map-read16 a)) (t (io7-map-read32 a))))

(defun io7-write (width a v)
  "WIDTH bits of V to the ARM7's register at A"
  (declare (type u8 width) (type u32 a v))
  (case width (8 (io7-map-write8 a (logand v #xFF))) (16 (io7-map-write16 a (logand v #xFFFF))) (t (io7-map-write32 a v)))
  nil)
