;;;; adb.lisp - Apple Desktop Bus (ADB) host controller, ADB keyboard, and ADB mouse.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Apple Computer, Inc., Guide to the Macintosh Family Hardware (2nd ed.,
;;;; 1990) ([APPLE-ADB]), Chapter 8 ("Apple Desktop Bus"), and Apple Technical
;;;; Note HW01: "ADB - The Untold Story" ([APPLE-HW01]).
;;;;
;;;; Implements the 8-bit ADB bus protocol (SendReset, Flush, Listen Reg 0..3,
;;;; Talk Reg 0..3, Register 3 address relocation via handler FEh, handler ID
;;;; switching, collision avoidance, and SRQ Service Request signalling) with
;;;; two built-in devices:
;;;;   - ADB Keyboard (default address 2, default handler ID 2 = Apple Extended)
;;;;   - ADB Mouse    (default address 3, default handler ID 1 = 100 cpi Mouse)
;;;;
;;;; May be driven directly via ADB-COMMAND / ADB-AUTOPOLL (e.g. from a VIA,
;;;; CUDA, or PMU machine controller) or mapped as an MMIO host controller via
;;;; ADB-READ / ADB-WRITE / ADB-READ-PART / ADB-WRITE-PART.
;;;;
;;;; Not described yet: Classic Apple Extended Mouse 3-byte Protocol (handler 4
;;;; extended resolution bytes) beyond 2-byte packets, and third-party ADB
;;;; tablet/modem peripherals.

(in-package :dev.input.adb)

;; ADB command codes (bits 3:2 of command byte, [APPLE-ADB] Table 8-2)
(defconstant +adb-cmd-reset+  0)          ; 0000 0000: SendReset
(defconstant +adb-cmd-flush+  1)          ; aaaa 0001: Flush
(defconstant +adb-cmd-listen+ 2)          ; aaaa 10rr: Listen Register rr
(defconstant +adb-cmd-talk+   3)          ; aaaa 11rr: Talk Register rr

;; Default ADB device addresses ([APPLE-ADB] Table 8-1)
(defconstant +adb-addr-kbd+   2)
(defconstant +adb-addr-mouse+ 3)

;; Keyboard queue capacity
(defconstant +adb-kq-size+ 32)

;; Compile-time USB HID Usage (page 7, 0..255) -> Apple ADB keycode (0..127, 255 = unmapped)
;; Keycodes from [APPLE-ADB] Figure 8-9 / Macintosh ADB Keyboard layout
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun adb-hid-table ()
    (let ((tbl (make-list 256 :initial-element 255)))
      (dolist (pair '((#x04 . #x00) (#x05 . #x0B) (#x06 . #x08) (#x07 . #x02) ; A B C D
                      (#x08 . #x0E) (#x09 . #x03) (#x0A . #x05) (#x0B . #x04) ; E F G H
                      (#x0C . #x22) (#x0D . #x26) (#x0E . #x28) (#x0F . #x25) ; I J K L
                      (#x10 . #x2E) (#x11 . #x2D) (#x12 . #x1F) (#x13 . #x23) ; M N O P
                      (#x14 . #x0C) (#x15 . #x0F) (#x16 . #x01) (#x17 . #x11) ; Q R S T
                      (#x18 . #x20) (#x19 . #x09) (#x1A . #x0D) (#x1B . #x07) ; U V W X
                      (#x1C . #x10) (#x1D . #x06)                             ; Y Z
                      (#x1E . #x12) (#x1F . #x13) (#x20 . #x14) (#x21 . #x15) ; 1 2 3 4
                      (#x22 . #x17) (#x23 . #x16) (#x24 . #x1A) (#x25 . #x1C) ; 5 6 7 8
                      (#x26 . #x19) (#x27 . #x1D)                             ; 9 0
                      (#x28 . #x24) (#x29 . #x35) (#x2A . #x33) (#x2B . #x30) ; Ret Esc Bksp Tab
                      (#x2C . #x31) (#x2D . #x1B) (#x2E . #x18) (#x2F . #x21) ; Space - = [
                      (#x30 . #x1E) (#x31 . #x2A) (#x33 . #x29) (#x34 . #x27) ; ] \ ; '
                      (#x35 . #x32) (#x36 . #x2B) (#x37 . #x2F) (#x38 . #x2C) ; ` , . /
                      (#x39 . #x39)                                           ; Caps Lock
                      (#x3A . #x7A) (#x3B . #x78) (#x3C . #x63) (#x3D . #x76) ; F1..F4
                      (#x3E . #x60) (#x3F . #x61) (#x40 . #x62) (#x41 . #x64) ; F5..F8
                      (#x42 . #x65) (#x43 . #x6D) (#x44 . #x67) (#x45 . #x6F) ; F9..F12
                      (#x4F . #x3C) (#x50 . #x3B) (#x51 . #x3D) (#x52 . #x3E) ; Right Left Down Up
                      (#xE0 . #x36) (#xE1 . #x38) (#xE2 . #x3A) (#xE3 . #x37) ; LCtrl LShift LAlt LGUI
                      (#xE4 . #x7D) (#xE5 . #x7B) (#xE6 . #x7C) (#xE7 . #x37))) ; RCtrl RShift RAlt RGUI
        (setf (nth (car pair) tbl) (cdr pair)))
      tbl)))

(declaim (type (simple-array u8 (256)) *adb-hid-map*))
(defparameter *adb-hid-map*
  (make-array 256 :element-type 'u8 :initial-contents '#.(adb-hid-table)))

(defstruct (adb (:include dev))
  ;; MMIO host controller registers
  (ctrl 0 :type u32)                      ; bit0=EN, bit1=AUTOPOLL, bit2=IRQ_EN
  (status 0 :type u32)                    ; bit1=HAS_DATA, bit2=SRQ, bit3=TIMEOUT, bit4=DONE, bit5=POLL_IRQ
  (cmd 0 :type u32)                       ; bits 7:0=ADB cmd byte, bits 11:8=TX length
  (poll-mask #x000C :type u32)            ; bitmask of addresses to autopoll (default 2 & 3)
  (tx-buf (make-array 8 :element-type 'u8 :initial-element 0) :type (simple-array u8 (8)))
  (rx-buf (make-array 8 :element-type 'u8 :initial-element 0) :type (simple-array u8 (8)))
  (resp-len 0 :type u32)
  (resp-srq 0 :type u32)
  (rand-seed #x5A3C :type u32)            ; 4-bit random ID generator for Register 3 collision detection
  ;; Built-in ADB Keyboard state (default addr 2, handler 2)
  (kbd-addr +adb-addr-kbd+ :type u32)
  (kbd-handler 2 :type u32)
  (kbd-srq-en 1 :type u32)
  (kbd-exc 1 :type u32)                   ; Exceptional event bit 14 (1 = normal)
  (kbd-leds 0 :type u32)                  ; Register 2 low 3 bits (Num/Caps/Scroll)
  (kbd-mods #xFF :type u32)               ; Register 2 high byte (active-low modifier flags)
  (kq (make-array 32 :element-type 'u8 :initial-element 0) :type (simple-array u8 (32)))
  (kq-head 0 :type u32)
  (kq-count 0 :type u32)
  ;; Built-in ADB Mouse state (default addr 3, handler 1)
  (mouse-addr +adb-addr-mouse+ :type u32)
  (mouse-handler 1 :type u32)
  (mouse-srq-en 1 :type u32)
  (mouse-dx 0 :type s32)
  (mouse-dy 0 :type s32)
  (mouse-btn 0 :type u32)                 ; bit 0 = button 0 pressed, bit 1 = button 1 pressed
  (mouse-dirty 0 :type u32)               ; 1 when motion or button state changed since last Talk 0
  ;; Host HID keyboard state snapshot for edge detection
  (hid-prev (make-array 256 :element-type 'u8 :initial-element 0) :type (simple-array u8 (256))))

;;; ---- Helpers & Interrupts -------------------------------------------------------------------

(defun adb-irq-update (a)
  (declare (type adb a))
  (let ((pending (/= (logand (adb-status a) #x38) 0))) ; TIMEOUT | DONE | POLL_IRQ
    (setf (dev-irq a) (if (and (logbitp 2 (adb-ctrl a)) pending) 1 0)))
  nil)

(defun adb-line (a)
  (declare (type adb a))
  (dev-irq a))

(defun adb-next-rand4 (a)
  (declare (type adb a))
  (let ((s (logand (+ (* (adb-rand-seed a) 25173) 13849) #xFFFF)))
    (declare (type u32 s))
    (setf (adb-rand-seed a) s)
    (ldb (byte 4 8) s)))

(defun adb-resp-byte (a idx)
  "Read byte IDX (0..7) of the last ADB Talk response."
  (declare (type adb a) (type u32 idx))
  (if (< idx 8) (aref (adb-rx-buf a) idx) 0))

;;; ---- Keyboard & Mouse Event Input -----------------------------------------------------------

(defun adb-key-event (a keycode down-p)
  "Enqueue an Apple ADB keycode (0..127); DOWN-P = 1 for key press, 0 for key release."
  (declare (type adb a) (type u32 keycode down-p))
  (let ((code (logior (logand keycode #x7F) (if (= down-p 0) #x80 0))))
    (declare (type u32 code))
    (when (< (adb-kq-count a) +adb-kq-size+)
      (let ((tail (logand (+ (adb-kq-head a) (adb-kq-count a)) (- +adb-kq-size+ 1))))
        (declare (type u32 tail))
        (setf (aref (adb-kq a) tail) code
              (adb-kq-count a) (+ (adb-kq-count a) 1))))
    ;; Track active-low modifier flags in Register 2 high byte ([APPLE-ADB] 8-14)
    (let ((bit (case (logand keycode #x7F)
                 (#x37 0)                 ; Command
                 (#x3A 1)                 ; Option
                 (#x38 2)                 ; Shift
                 (#x36 3)                 ; Control
                 (#x39 5)                 ; Caps Lock
                 (#x33 6)                 ; Delete
                 (t 8))))
      (declare (type u32 bit))
      (when (< bit 8)
        (setf (adb-kbd-mods a)
              (if (/= down-p 0)
                  (logand (adb-kbd-mods a) (lognot (ash 1 bit)))
                  (logior (adb-kbd-mods a) (ash 1 bit)))))))
  nil)

(defun adb-kq-pop (a)
  (declare (type adb a))
  (if (= (adb-kq-count a) 0)
      #xFF
      (let ((v (aref (adb-kq a) (adb-kq-head a))))
        (declare (type u32 v))
        (setf (adb-kq-head a) (logand (+ (adb-kq-head a) 1) (- +adb-kq-size+ 1))
              (adb-kq-count a) (- (adb-kq-count a) 1))
        v)))

(defun adb-mouse-move (a dx dy)
  "Accumulate relative mouse motion (DX, DY)."
  (declare (type adb a) (type s32 dx dy))
  (when (or (/= dx 0) (/= dy 0))
    (setf (adb-mouse-dx a) (+ (adb-mouse-dx a) dx)
          (adb-mouse-dy a) (+ (adb-mouse-dy a) dy)
          (adb-mouse-dirty a) 1))
  nil)

(defun adb-mouse-button (a btn down-p)
  "Update ADB mouse button BTN (0 or 1); DOWN-P = 1 pressed, 0 released."
  (declare (type adb a) (type u32 btn down-p))
  (when (< btn 2)
    (let* ((old (adb-mouse-btn a))
           (new (if (/= down-p 0) (logior old (ash 1 btn)) (logand old (lognot (ash 1 btn))))))
      (declare (type u32 old new))
      (unless (= new old)
        (setf (adb-mouse-btn a) new (adb-mouse-dirty a) 1))))
  nil)

(defun adb-poll-host (a)
  "Sample host HID keyboard keys (host-hid-key) into the ADB keyboard queue."
  (declare (type adb a))
  (dotimes (u 256)
    (let ((adb-code (aref *adb-hid-map* u)))
      (declare (type u32 adb-code))
      (when (/= adb-code 255)
        (let ((now (if (/= (host-hid-key u) 0) 1 0))
              (was (aref (adb-hid-prev a) u)))
          (declare (type u32 now was))
          (unless (= now was)
            (setf (aref (adb-hid-prev a) u) now)
            (adb-key-event a adb-code now))))))
  nil)

;;; ---- SRQ & Device Register Handlers ([APPLE-ADB] Chapter 8) ---------------------------------

(defun adb-kbd-pending-p (a)
  (declare (type adb a))
  (> (adb-kq-count a) 0))

(defun adb-mouse-pending-p (a)
  (declare (type adb a))
  (or (/= (adb-mouse-dirty a) 0) (/= (adb-mouse-dx a) 0) (/= (adb-mouse-dy a) 0)))

(defun adb-srq-p (a exclude-addr)
  "T when any SRQ-enabled device at an address other than EXCLUDE-ADDR has Register 0 data."
  (declare (type adb a) (type u32 exclude-addr))
  (or (and (= (adb-kbd-srq-en a) 1) (/= (adb-kbd-addr a) exclude-addr) (adb-kbd-pending-p a))
      (and (= (adb-mouse-srq-en a) 1) (/= (adb-mouse-addr a) exclude-addr) (adb-mouse-pending-p a))))

(defun clamp7s (v)
  (declare (type s32 v))
  (max -64 (min 63 v)))

(defun adb-kbd-talk (a reg)
  (declare (type adb a) (type u32 reg))
  (let ((rx (adb-rx-buf a)))
    (declare (type (simple-array u8 (8)) rx))
    (case reg
      (0 (if (= (adb-kq-count a) 0)
             0
             (let ((k1 (adb-kq-pop a)) (k2 (adb-kq-pop a)))
               (declare (type u32 k1 k2))
               (setf (aref rx 0) k1 (aref rx 1) k2)
               2)))
      (2 (setf (aref rx 0) (logand (adb-kbd-mods a) #xFF)
               (aref rx 1) (logand (lognot (adb-kbd-leds a)) #xFF))
         2)
      (3 (let ((hi (logior (ash (adb-kbd-exc a) 6) (ash (adb-kbd-srq-en a) 5) (adb-next-rand4 a))))
           (declare (type u32 hi))
           (setf (aref rx 0) hi (aref rx 1) (logand (adb-kbd-handler a) #xFF))
           2))
      (t 0))))

(defun adb-kbd-listen (a reg len)
  (declare (type adb a) (type u32 reg len))
  (let ((tx (adb-tx-buf a)))
    (declare (type (simple-array u8 (8)) tx))
    (case reg
      (2 (when (>= len 2)
           (setf (adb-kbd-leds a) (logand (lognot (aref tx 1)) #x07))))
      (3 (when (>= len 2)
           (let ((hi (aref tx 0)) (h (aref tx 1)))
             (declare (type u32 hi h))
             (cond
               ((= h #xFE)                ; Move to new address without collision ([APPLE-ADB] 8-12)
                (setf (adb-kbd-addr a) (logand hi #x0F)))
               ((= h #xFF) nil)           ; Self-test: pass
               ((= h #x00)                ; Change address + SRQ enable
                (setf (adb-kbd-addr a) (logand hi #x0F)
                      (adb-kbd-srq-en a) (ldb (byte 1 5) hi)))
               (t                         ; Switch handler ID (accept 1, 2, 3)
                (setf (adb-kbd-srq-en a) (ldb (byte 1 5) hi))
                (when (or (= h 1) (= h 2) (= h 3))
                  (setf (adb-kbd-handler a) h)))))))))
  nil)

(defun adb-mouse-talk (a reg)
  (declare (type adb a) (type u32 reg))
  (let ((rx (adb-rx-buf a)))
    (declare (type (simple-array u8 (8)) rx))
    (case reg
      (0 (if (not (adb-mouse-pending-p a))
             0
             (let* ((dx (clamp7s (adb-mouse-dx a)))
                    (dy (clamp7s (adb-mouse-dy a)))
                    (b0 (if (logbitp 0 (adb-mouse-btn a)) 0 #x80)) ; active-low button 0
                    (b1 (if (logbitp 1 (adb-mouse-btn a)) 0 #x80))) ; active-low button 1
               (declare (type s32 dx dy) (type u32 b0 b1))
               (setf (adb-mouse-dx a) (- (adb-mouse-dx a) dx)
                     (adb-mouse-dy a) (- (adb-mouse-dy a) dy)
                     (adb-mouse-dirty a) 0
                     ;; Byte 0: bit 7 = button 0 (1=up), bits 6:0 = 7-bit signed dy
                     ;; Byte 1: bit 7 = button 1 (1=up), bits 6:0 = 7-bit signed dx
                     (aref rx 0) (logior b0 (logand dy #x7F))
                     (aref rx 1) (logior b1 (logand dx #x7F)))
               2)))
      (3 (let ((hi (logior #x40 (ash (adb-mouse-srq-en a) 5) (adb-next-rand4 a))))
           (declare (type u32 hi))
           (setf (aref rx 0) hi (aref rx 1) (logand (adb-mouse-handler a) #xFF))
           2))
      (t 0))))

(defun adb-mouse-listen (a reg len)
  (declare (type adb a) (type u32 reg len))
  (let ((tx (adb-tx-buf a)))
    (declare (type (simple-array u8 (8)) tx))
    (when (and (= reg 3) (>= len 2))
      (let ((hi (aref tx 0)) (h (aref tx 1)))
        (declare (type u32 hi h))
        (cond
          ((= h #xFE) (setf (adb-mouse-addr a) (logand hi #x0F)))
          ((= h #xFF) nil)
          ((= h #x00)
           (setf (adb-mouse-addr a) (logand hi #x0F)
                 (adb-mouse-srq-en a) (ldb (byte 1 5) hi)))
          (t
           (setf (adb-mouse-srq-en a) (ldb (byte 1 5) hi))
           (when (or (= h 1) (= h 2) (= h 4))
             (setf (adb-mouse-handler a) h)))))))
  nil)

;;; ---- ADB Bus Reset, Command Execution & Autopoll --------------------------------------------

(defun adb-bus-reset (a)
  "ADB SendReset (00h): restore default device addresses (2=kbd, 3=mouse) and handlers."
  (declare (type adb a))
  (setf (adb-kbd-addr a) +adb-addr-kbd+ (adb-kbd-handler a) 2 (adb-kbd-srq-en a) 1 (adb-kbd-exc a) 1
        (adb-kbd-leds a) 0 (adb-kbd-mods a) #xFF (adb-kq-head a) 0 (adb-kq-count a) 0
        (adb-mouse-addr a) +adb-addr-mouse+ (adb-mouse-handler a) 1 (adb-mouse-srq-en a) 1
        (adb-mouse-dx a) 0 (adb-mouse-dy a) 0 (adb-mouse-btn a) 0 (adb-mouse-dirty a) 0
        (adb-resp-len a) 0 (adb-resp-srq a) 0)
  nil)

(defun adb-command (a cmd-byte tx-len)
  "Execute 8-bit ADB command CMD-BYTE with TX-LEN bytes in (adb-tx-buf a) -> response byte count."
  (declare (type adb a) (type u32 cmd-byte tx-len))
  (let ((addr (ldb (byte 4 4) cmd-byte))
        (op (ldb (byte 2 2) cmd-byte))
        (reg (logand cmd-byte 3))
        (n 0))
    (declare (type u32 addr op reg n))
    (dotimes (i 8) (setf (aref (adb-rx-buf a) i) 0))
    (cond
      ((= (logand cmd-byte #xFF) 0)       ; SendReset
       (adb-bus-reset a))
      ((and (= op +adb-cmd-reset+) (= reg +adb-cmd-flush+)) ; Flush
       (when (= addr (adb-kbd-addr a)) (setf (adb-kq-head a) 0 (adb-kq-count a) 0))
       (when (= addr (adb-mouse-addr a)) (setf (adb-mouse-dx a) 0 (adb-mouse-dy a) 0 (adb-mouse-dirty a) 0)))
      ((= op +adb-cmd-listen+)            ; Listen Register reg
       (when (= addr (adb-kbd-addr a)) (adb-kbd-listen a reg tx-len))
       (when (= addr (adb-mouse-addr a)) (adb-mouse-listen a reg tx-len)))
      ((= op +adb-cmd-talk+)              ; Talk Register reg
       (let ((kmatch (= addr (adb-kbd-addr a)))
             (mmatch (= addr (adb-mouse-addr a))))
         (cond
           ((and kmatch mmatch)           ; Address collision: resolve by random Talk 3 or first responder
            (setq n (adb-kbd-talk a reg)))
           (kmatch (setq n (adb-kbd-talk a reg)))
           (mmatch (setq n (adb-mouse-talk a reg)))
           (t (setq n 0))))))
    (let ((srq (if (adb-srq-p a addr) 1 0)))
      (declare (type u32 srq))
      (setf (adb-resp-len a) n
            (adb-resp-srq a) srq
            (adb-status a) (logior (logand (adb-status a) #xFFFFF0F0)
                                   (if (> n 0) #x02 0) ; HAS_DATA
                                   (if (= srq 1) #x04 0) ; SRQ
                                   (if (and (= op +adb-cmd-talk+) (= n 0)) #x08 0) ; TIMEOUT
                                   #x10                 ; DONE
                                   (ash n 8))))
    (adb-irq-update a)
    n))

(defun adb-autopoll (a)
  "Poll enabled addresses in POLL-MASK with Talk Reg 0 -> address that answered, or 16 if none."
  (declare (type adb a))
  (let ((mask (adb-poll-mask a)))
    (declare (type u32 mask))
    (dotimes (addr 16)
      (when (logbitp addr mask)
        (let ((n (adb-command a (logior (ash addr 4) #x0C) 0))) ; Talk Reg 0
          (declare (type u32 n))
          (when (> n 0)
            (setf (adb-status a) (logior (adb-status a) #x20)) ; POLL_IRQ
            (adb-irq-update a)
            (return-from adb-autopoll addr))))))
  16)

;;; ---- Declarative MMIO Host Controller Registers (256 bytes) ---------------------------------

(defun buf4-read (buf base)
  (declare (type (simple-array u8 (8)) buf) (type u32 base))
  (logior (aref buf base) (ash (aref buf (+ base 1)) 8)
          (ash (aref buf (+ base 2)) 16) (ash (aref buf (+ base 3)) 24)))

(defun buf4-write (buf base v mask)
  (declare (type (simple-array u8 (8)) buf) (type u32 base v mask))
  (dotimes (i 4)
    (when (/= (logand mask (ash #xFF (* 8 i))) 0)
      (setf (aref buf (+ base i)) (logand (ash v (- (* 8 i))) #xFF))))
  nil)

(defdevice adb :size #x100 :width 32 :order :le :lanes t :state (adb a :declared t)
  :rest 0)

(defdevreg adb ctrl #x00 :place (adb-ctrl a)
  :fields ((en 0 1) (autopoll 1 1) (irq-en 2 1)
           (send 3 1 :act ((adb-command a (logand (adb-cmd a) #xFF) (ldb (byte 4 8) (adb-cmd a)))))
           (reset 4 1 :act ((adb-bus-reset a)))
           (rsv 5 27 :ro))
  :write ((adb-irq-update a)))

(defdevreg adb status #x04 :place (adb-status a)
  :fields ((busy 0 1 :ro) (has-data 1 1 :ro) (srq 2 1 :ro)
           (timeout 3 1 :w1c) (done 4 1 :w1c) (poll-irq 5 1 :w1c)
           (rsv0 6 2 :ro) (resp-len 8 4 :ro) (rsv1 12 20 :ro))
  :write ((adb-irq-update a)))

(defdevreg adb cmd #x08 :place (adb-cmd a) :keep #x0FFF)
(defdevreg adb tx-data0 #x0C :access :ro
  :read (buf4-read (adb-tx-buf a) 0)
  :write ((buf4-write (adb-tx-buf a) 0 v mask)))
(defdevreg adb tx-data1 #x10 :access :ro
  :read (buf4-read (adb-tx-buf a) 4)
  :write ((buf4-write (adb-tx-buf a) 4 v mask)))
(defdevreg adb rx-data0 #x14 :access :ro :read (buf4-read (adb-rx-buf a) 0))
(defdevreg adb rx-data1 #x18 :access :ro :read (buf4-read (adb-rx-buf a) 4))
(defdevreg adb poll-mask #x1C :place (adb-poll-mask a) :reset #x000C :keep #xFFFF)

(define-device-access adb :read adb-read :write adb-write :parts (adb-read-part adb-write-part))

(defun adb-reset (a)
  "Full power-on reset of the ADB host controller and built-in keyboard/mouse."
  (declare (type adb a))
  (dev-reset a)
  (setf (adb-ctrl a) 0 (adb-status a) 0 (adb-cmd a) 0 (adb-poll-mask a) #x000C)
  (dotimes (i 8) (setf (aref (adb-tx-buf a) i) 0 (aref (adb-rx-buf a) i) 0))
  (dotimes (i 256) (setf (aref (adb-hid-prev a) i) 0))
  (adb-bus-reset a)
  (adb-irq-update a))
