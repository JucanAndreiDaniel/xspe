;;;; ps2.lisp - an i8042 keyboard controller, its PS/2 keyboard and mouse, fed from the host's keys and pointer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PC's 8042 as [QEMU-PC] models it (hw/input/pckbd.c with its
;;;; "extended-state", hw/input/ps2.c; read for facts), at ports 60h (data)
;;;; and 64h (status, command), IRQ 1 for the keyboard and IRQ 12 for the
;;;; mouse (I8042-LINES: bit 0 and bit 1):
;;;;
;;;; - Status: OBF, SELFTEST (after AAh), CMD (the last write was 64h's),
;;;;   UNLOCKED, MOUSE_OBF. When the output buffer is empty it is marked
;;;;   full for the first source waiting: the controller's own reply, the
;;;;   keyboard's queue, the mouse's, a port's only while it is enabled in
;;;;   the command byte; reading 60h takes the byte from that source then,
;;;;   lowers the lines and marks the buffer for the next source waiting at
;;;;   once (QEMU's throttle is off). With nothing there 60h reads the last
;;;;   byte again.
;;;; - The command byte (20h, 60h): KBD_INT, MOUSE_INT, SYS, the two
;;;;   disable bits, KCC (translation to set 1). Commands A7h, A8h, A9h
;;;;   (00h), AAh (55h), ABh (00h), ADh, AEh, C0h (80h), D0h, D1h (A20 and
;;;;   reset from the output port), D2h, D3h, D4h (to the mouse), DDh, DFh,
;;;;   F0h-FFh (FEh: a reset pulse). Writing a device re-enables its port.
;;;; - The keyboard: ACK FAh, RESEND FEh for an unknown command, F2h (ID
;;;;   ABh 41h translated, ABh 83h not), EEh, EDh, F0h (00h reads the set:
;;;;   43h, 41h or 3Fh translated), F3h, F4h, F5h, F6h, FAh, FCh, FFh (FAh
;;;;   AAh). Replies go before key data waiting and a new command drops
;;;;   replies not yet read (QEMU's command queue); 16 bytes at most.
;;;;   Keys while scanning is disabled are dropped.
;;;; - The keys (KBC-HID): a key is its USB HID usage (page 7, as src/lib's
;;;;   host-key-event gives it), made the keyboard's codes as QEMU's ps2.c
;;;;   makes them: set 2 (break F0h) or set 1 (bit 7 the break), from
;;;;   keycodemapdb's columns ([KEYCODEMAPDB], the table QEMU builds its own
;;;;   from), Pause and Print Screen their sequences by the modifiers held,
;;;;   Hangul and Hanja no break; each byte through the controller's
;;;;   translation to set 1 while KCC is set (QEMU's translate_table, F0h
;;;;   the next byte's bit 7). Set 3 and keys with no code are refused, said
;;;;   once. KBC-KEY-ROOM says whether a key's bytes fit the queue, so that a
;;;;   machine takes host events only then.
;;;; - The mouse: E6h, E7h, E8h, E9h (ACK, status, resolution, rate),
;;;;   EAh, EBh (a packet), ECh, EEh (wrap: bytes echoed), F0h, F2h (the
;;;;   ID: 0, 3 after rates 200 100 80, 4 after 200 200 80), F3h, F4h,
;;;;   F5h, F6h, FFh (FAh AAh ID); packets of 3 bytes (4 for IDs 3 and 4)
;;;;   while it is enabled in stream mode, movement clamped to -127..127
;;;;   (I8042-MOUSE).
;;;; - The host's pointer (KBC-PAD; src/lib's host-pointer: touched is the
;;;;   left button) as the mouse's movement over a screen the machine names;
;;;;   and, a cheap extra for a host with a pad and no keyboard, the pad's
;;;;   buttons as keys (cross Enter, circle Esc, square Space, triangle Tab,
;;;;   the D-pad the arrows, select Backspace, start F1, L1 PgUp, R1 PgDn,
;;;;   L2 Ctrl, R2 Shift).

(in-package :dev.input.ps2)

;;; keys: their USB HID usages ([HID-UT] page 7), as host-key-event gives them
(defconstant +key-esc+ #x29)
(defconstant +key-enter+ #x28)
(defconstant +key-tab+ #x2B)
(defconstant +key-space+ #x2C)
(defconstant +key-backspace+ #x2A)
(defconstant +key-up+ #x52)
(defconstant +key-down+ #x51)
(defconstant +key-left+ #x50)
(defconstant +key-right+ #x4F)
(defconstant +key-lctrl+ #xE0)
(defconstant +key-lalt+ #xE2)
(defconstant +key-lshift+ #xE1)
(defconstant +key-f1+ #x3A)
(defconstant +key-f2+ #x3B)
(defconstant +key-y+ #x1C)
(defconstant +key-n+ #x11)
(defconstant +key-pgup+ #x4B)
(defconstant +key-pgdn+ #x4E)
(defconstant +key-pause+ #x48)
(defconstant +key-print+ #x46)

;;; the status and command byte's bits ([QEMU-PC] pckbd.c)
(defconstant +st-obf+ #x01)
(defconstant +st-selftest+ #x04)
(defconstant +st-cmd+ #x08)
(defconstant +st-unlocked+ #x10)
(defconstant +st-mouse-obf+ #x20)
(defconstant +mode-kbd-int+ #x01)
(defconstant +mode-mouse-int+ #x02)
(defconstant +mode-kbd-off+ #x10)
(defconstant +mode-mouse-off+ #x20)
(defconstant +mode-kcc+ #x40)
;;; the waiting sources (pending)
(defconstant +pend-ctrl-kbd+ #x04)
(defconstant +pend-ctrl-aux+ #x08)
(defconstant +pend-kbd+ #x10)
(defconstant +pend-aux+ #x20)
;;; the queues in the baseline's words
(defconstant +kq+ 0)
(defconstant +mq+ 16)
(defconstant +qsize+ 16)
;;; reasons refused
(defconstant +rf-set3+ 0)
(defconstant +rf-key+ 1)
(defconstant +rf-cmd+ 2)

(defstruct (kbc (:include dev) (:conc-name kc-))
  (status 0 :type u32)
  (mode 0 :type u32)
  (outport 0 :type u32)
  (pending 0 :type u32)
  (wcmd 0 :type u32)                      ; the controller command whose data byte is next, 0 none
  (cbdata 0 :type u32)                    ; the controller's reply
  (obdata 0 :type u32)                    ; the byte 60h last gave
  (obsrc 0 :type u32)                     ; where the full output buffer's byte comes from: 1 keyboard, 2 mouse, 4 controller
  (reset-request 0 :type u32)             ; 1: the CPU was asked to reset (FEh, D1h bit 0 clear); the board clears it
  ;; the keyboard
  (kr 0 :type u32) (kn 0 :type u32)       ; its queue: the first byte, the bytes
  (kc 0 :type u32)                        ; command replies at the queue's front not yet read
  (kcmd 0 :type u32)                      ; the command whose data byte is next, 0 none
  (kscan 1 :type u32)
  (kset 2 :type u32)
  (kled 0 :type u32)
  (keys-sent 0 :type u64)
  (kmods 0 :type u32)                     ; the modifiers held (QEMU's: 1 Ctrl, 2 Shift, 4 Alt, the right ones << 3)
  (khigh 0 :type u32)                     ; translating: an F0h was sent, the next byte takes bit 7
  (pad 0 :type u32)                       ; the pad's buttons last seen
  (hst 0 :type u32)                       ; the host's set-1 stream (feed.lisp): bit 0 an E0h seen, bits 1-2 E1h bytes to come
  ;; the mouse
  (mr 0 :type u32) (mn 0 :type u32)
  (mcmd 0 :type u32)
  (mstatus 0 :type u32)                   ; 40h remote, 20h enabled, 10h 2:1 scaling
  (mres 2 :type u32)
  (mrate 100 :type u32)
  (mtype 0 :type u32)
  (mdetect 0 :type u32)
  (mwrap 0 :type u32)
  (mdx 0 :type s32)
  (mdy 0 :type s32)
  (mbuttons 0 :type u32)
  (px #xFFFFFFFF :type u32)               ; the pointer last seen, #xFFFFFFFF none
  (py 0 :type u32))

(defmacro q (c i) `(aref (dev-regs ,c) ,i))

;;; ---- the devices' queues -------------------------------------------------------------------

(defun kq-put (c b)
  "a byte at the keyboard queue's end"
  (declare (type kbc c) (type u32 b))
  (when (< (kc-kn c) +qsize+)
    (setf (q c (+ +kq+ (logand (+ (kc-kr c) (kc-kn c)) 15))) (logand b #xFF)
          (kc-kn c) (+ (kc-kn c) 1)))
  nil)

(defun kq-reply (c n b1 b2 b3)
  "the keyboard's reply of N bytes (B1 B2 B3) at the queue's front, replies not yet read dropped first"
  (declare (type kbc c) (type u32 n b1 b2 b3))
  (setf (kc-kr c) (logand (+ (kc-kr c) (kc-kc c)) 15) (kc-kn c) (- (kc-kn c) (kc-kc c)) (kc-kc c) 0)
  (when (> (+ (kc-kn c) n) +qsize+)                                    ; room for the reply: the oldest keys go
    (setf (kc-kn c) (- +qsize+ n)))
  (setf (kc-kr c) (logand (- (+ (kc-kr c) 16) n) 15) (kc-kn c) (+ (kc-kn c) n) (kc-kc c) n)
  (setf (q c (+ +kq+ (kc-kr c))) b1)
  (when (> n 1) (setf (q c (+ +kq+ (logand (+ (kc-kr c) 1) 15))) b2))
  (when (> n 2) (setf (q c (+ +kq+ (logand (+ (kc-kr c) 2) 15))) b3))
  nil)

(defun kq-take (c)
  (declare (type kbc c))
  (if (= (kc-kn c) 0)
      (q c (+ +kq+ (logand (+ (kc-kr c) 15) 15)))                       ; empty: the last byte again (QEMU)
      (let ((b (q c (+ +kq+ (kc-kr c)))))
        (declare (type u32 b))
        (setf (kc-kr c) (logand (+ (kc-kr c) 1) 15) (kc-kn c) (- (kc-kn c) 1))
        (when (> (kc-kc c) 0) (setf (kc-kc c) (- (kc-kc c) 1)))
        b)))

(defun mq-put (c b)
  (declare (type kbc c) (type u32 b))
  (when (< (kc-mn c) +qsize+)
    (setf (q c (+ +mq+ (logand (+ (kc-mr c) (kc-mn c)) 15))) (logand b #xFF)
          (kc-mn c) (+ (kc-mn c) 1)))
  nil)

(defun mq-take (c)
  (declare (type kbc c))
  (if (= (kc-mn c) 0)
      (q c (+ +mq+ (logand (+ (kc-mr c) 15) 15)))
      (let ((b (q c (+ +mq+ (kc-mr c)))))
        (declare (type u32 b))
        (setf (kc-mr c) (logand (+ (kc-mr c) 1) 15) (kc-mn c) (- (kc-mn c) 1))
        b)))

;;; ---- the controller's output buffer and lines ----------------------------------------------

(defun pending (c)
  "the sources waiting, a port's only while its command-byte disable bit is clear"
  (declare (type kbc c))
  (let ((p (logior (if (> (kc-kn c) 0) +pend-kbd+ 0) (if (> (kc-mn c) 0) +pend-aux+ 0)
                   (logand (kc-pending c) (logior +pend-ctrl-kbd+ +pend-ctrl-aux+)))))
    (declare (type u32 p))
    (logand p (logior (wrap 32 (lognot (kc-mode c))) (logior +pend-ctrl-kbd+ +pend-ctrl-aux+)))))

(defun lines-update (c)
  "IRQ 1 (bit 0) and IRQ 12 (bit 1) from OBF, its source and the command byte"
  (declare (type kbc c))
  (let ((s (kc-status c)) (m (kc-mode c)))
    (declare (type u32 s m))
    (setf (dev-irq c)
          (cond ((not (logbitp 0 s)) 0)
                ((logbitp 5 s) (if (logbitp 1 m) 2 0))
                ((and (logbitp 0 m) (not (logbitp 4 m))) 1)
                (t 0))))
  nil)

(defun ob-fill (c)
  "the output buffer marked full for the first source waiting ([QEMU-PC] kbd_update_irq), when it is empty; its
   byte is taken when 60h is read"
  (declare (type kbc c))
  (unless (logbitp 0 (kc-status c))
    (let ((p (pending c)))
      (declare (type u32 p))
      (unless (= p 0)
        (cond ((/= (logand p +pend-ctrl-kbd+) 0)
               (setf (kc-obsrc c) 4 (kc-status c) (logior (kc-status c) +st-obf+)))
              ((/= (logand p +pend-ctrl-aux+) 0)
               (setf (kc-obsrc c) 4 (kc-status c) (logior (kc-status c) +st-obf+ +st-mouse-obf+)))
              ((/= (logand p +pend-kbd+) 0)
               (setf (kc-obsrc c) 1 (kc-status c) (logior (kc-status c) +st-obf+)))
              (t (setf (kc-obsrc c) 2 (kc-status c) (logior (kc-status c) +st-obf+ +st-mouse-obf+)))))))
  (lines-update c)
  nil)

(defun ctrl-reply (c b aux)
  "the controller's own byte B for the output buffer, as the mouse's when AUX is 1"
  (declare (type kbc c) (type u32 b aux))
  (setf (kc-cbdata c) (logand b #xFF)
        (kc-pending c) (logior (logand (kc-pending c) (wrap 32 (lognot (logior +pend-ctrl-kbd+ +pend-ctrl-aux+))))
                               (if (= aux 1) +pend-ctrl-aux+ +pend-ctrl-kbd+)))
  (ob-fill c))

(defun kbc-lines (c)
  "the interrupt lines: bit 0 IRQ 1, bit 1 IRQ 12"
  (declare (type kbc c))
  (dev-irq c))

(defun kbc-a20 (c)
  "the output port's A20 gate"
  (declare (type kbc c))
  (ldb (byte 1 1) (kc-outport c)))

(defun kbc-reset-request (c)
  "1: the CPU was asked to reset (FEh, or D1h with bit 0 clear) since the board last took the request"
  (declare (type kbc c))
  (kc-reset-request c))

(defun kbc-reset-taken (c)
  "the board took the reset request"
  (declare (type kbc c))
  (setf (kc-reset-request c) 0)
  nil)

(defun kbc-keys-sent (c)
  (declare (type kbc c))
  (kc-keys-sent c))

;;; ---- the keyboard --------------------------------------------------------------------------

(defun kbd-reset (c)
  "[QEMU-PC] ps2_reset_keyboard: scanning on, set 2, the LEDs off, the queue empty"
  (declare (type kbc c))
  (setf (kc-kscan c) 1 (kc-kset c) 2 (kc-kled c) 0 (kc-kr c) 0 (kc-kn c) 0 (kc-kc c) 0 (kc-kcmd c) 0)
  nil)

(defun translating-p (c)
  (declare (type kbc c))
  (/= (logand (kc-mode c) +mode-kcc+) 0))

(defcommands ps2-keyboard
  :width 8 :state (kbc c) :unknown ((kq-reply c 1 #xFE 0 0))
  :doc "the bytes to the keyboard ([QEMU-PC] ps2_write_keyboard)")

(definsn ps2-keyboard acknowledged "00000000" (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard identify "11110010" (:doc "F2h: its ID, ABh 83h, or ABh 41h where the controller translates")
  (kq-reply c 3 #xFA #xAB (if (translating-p c) #x41 #x83)))
(definsn ps2-keyboard echo "11101110" (kq-reply c 1 #xEE 0 0))
(definsn ps2-keyboard scan "11110100" (setf (kc-kscan c) 1) (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard code-set "11110000" (:doc "F0h: the set, 1 to 3, in the byte that follows; 0 asks for it")
  (:then ((cond ((= v 0) (kq-reply c 2 #xFA (if (translating-p c) (case (kc-kset c) (1 #x43) (2 #x41) (t #x3F))
                                                (kc-kset c)) 0))
                ((<= v 3) (setf (kc-kset c) v) (kq-reply c 1 #xFA 0 0))
                (t (kq-reply c 1 #xFE 0 0)))))
  (setf (kc-kcmd c) insn) (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard lamps "11101101" (:then ((setf (kc-kled c) v) (kq-reply c 1 #xFA 0 0)))
  (setf (kc-kcmd c) insn) (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard repeat-rate "11110011" (:doc "F3h: taken; the host's keys repeat by themselves")
  (:then ((kq-reply c 1 #xFA 0 0)))
  (setf (kc-kcmd c) insn) (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard key-kind "11111100" (:doc "FCh: one key of set 3 with a break: taken")
  (:then ((kq-reply c 1 #xFA 0 0)))
  (setf (kc-kcmd c) insn) (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard stop "11110101" (kbd-reset c) (setf (kc-kscan c) 0) (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard defaults "11110110" (kbd-reset c) (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard all-kinds "11111010" (:doc "FAh: all keys of set 3 with a break: taken") (kq-reply c 1 #xFA 0 0))
(definsn ps2-keyboard reset "11111111" (kbd-reset c) (kq-reply c 2 #xFA #xAA 0))

(define-commands ps2-keyboard :run keyboard-command :item keyboard-item)

(defun kbd-write (c v)
  "a byte to the keyboard: the data of the command waiting, else a command"
  (declare (type kbc c) (type u32 v))
  (let ((cmd (kc-kcmd c)))
    (declare (type u32 cmd))
    (setf (kc-kcmd c) 0)
    (if (= cmd 0) (keyboard-command c v) (keyboard-item c cmd 0 v)))
  nil)

;;; the keys' codes: each HID usage's (0 to E7h) set-2 make code, bit 8 the E0h prefix, 0 none. Made from
;;; [KEYCODEMAPDB] data/keymaps.csv's columns "USB Keycodes" and "AT set2 keycode" (the first row of each usage);
;;; Pause and Print Screen are sequences (KBC-HID). The set-1 codes are src/lib/hidpc.lisp's *HID-SET1*, which the
;;; dos host's keyboard shares
(declaim (type (simple-array u32 (232)) *hid-set2*) (type (simple-array u8 (128)) *xlate*))
(defparameter *hid-set2* (make-array 232 :element-type 'u32 :initial-contents
  '(#x000 #x000 #x000 #x000 #x01C #x032 #x021 #x023 #x024 #x02B #x034 #x033
    #x043 #x03B #x042 #x04B #x03A #x031 #x044 #x04D #x015 #x02D #x01B #x02C
    #x03C #x02A #x01D #x022 #x035 #x01A #x016 #x01E #x026 #x025 #x02E #x036
    #x03D #x03E #x046 #x045 #x05A #x076 #x066 #x00D #x029 #x04E #x055 #x054
    #x05B #x05D #x05D #x04C #x052 #x00E #x041 #x049 #x04A #x058 #x005 #x006
    #x004 #x00C #x003 #x00B #x083 #x00A #x001 #x009 #x078 #x007 #x07F #x07E
    #x177 #x170 #x16C #x17D #x171 #x169 #x17A #x174 #x16B #x172 #x175 #x077
    #x14A #x07C #x07B #x079 #x15A #x069 #x072 #x07A #x06B #x073 #x074 #x06C
    #x075 #x07D #x070 #x071 #x061 #x12F #x137 #x00F #x02F #x037 #x03F #x000
    #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000
    #x128 #x000 #x000 #x000 #x000 #x000 #x000 #x123 #x132 #x121 #x000 #x000
    #x000 #x06D #x000 #x051 #x013 #x06A #x064 #x067 #x027 #x000 #x000 #x000
    #x000 #x000 #x063 #x062 #x05F #x000 #x000 #x000 #x000 #x000 #x000 #x000
    #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000
    #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000
    #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000
    #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000
    #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000
    #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x000 #x014 #x012 #x011 #x11F
    #x114 #x059 #x111 #x127)))
;;; [QEMU-PC] ps2.c translate_table's first half: a set-2 byte's set-1 one (the second half is the byte, but 83h 41h
;;; and 84h 54h)
(defparameter *xlate* (make-array 128 :element-type 'u8 :initial-contents
  '(#xFF #x43 #x41 #x3F #x3D #x3B #x3C #x58 #x64 #x44 #x42 #x40 #x3E #x0F #x29 #x59
    #x65 #x38 #x2A #x70 #x1D #x10 #x02 #x5A #x66 #x71 #x2C #x1F #x1E #x11 #x03 #x5B
    #x67 #x2E #x2D #x20 #x12 #x05 #x04 #x5C #x68 #x39 #x2F #x21 #x14 #x13 #x06 #x5D
    #x69 #x31 #x30 #x23 #x22 #x15 #x07 #x5E #x6A #x72 #x32 #x24 #x16 #x08 #x09 #x5F
    #x6B #x33 #x25 #x17 #x18 #x0B #x0A #x60 #x6C #x34 #x35 #x26 #x27 #x19 #x0C #x61
    #x6D #x73 #x28 #x74 #x1A #x0D #x62 #x6E #x3A #x36 #x1C #x1B #x75 #x2B #x63 #x76
    #x55 #x56 #x77 #x78 #x79 #x7A #x0E #x7B #x7C #x4F #x7D #x4B #x47 #x7E #x7F #x6F
    #x52 #x53 #x50 #x4C #x4D #x48 #x01 #x45 #x57 #x4E #x51 #x4A #x37 #x49 #x46 #x54)))

(defun put-keycode (c b)
  "a byte the keyboard sends, through the controller's translation while KCC is set ([QEMU-PC] ps2_put_keycode)"
  (declare (type kbc c) (type u32 b))
  (cond ((not (translating-p c)) (kq-put c b))
        ((= b #xF0) (setf (kc-khigh c) 1))
        (t (let ((x (if (< b #x80) (aref *xlate* b) (case b (#x83 #x41) (#x84 #x54) (t b)))))
             (declare (type u32 x))
             (kq-put c (if (= (kc-khigh c) 1) (logior x #x80) x))
             (setf (kc-khigh c) 0))))
  nil)

(defmacro put-codes (c &rest bytes)
  `(progn ,@(mapcar (lambda (b) `(put-keycode ,c ,b)) bytes)))

(defun key-mod-bit (usage)
  "QEMU's modifier bit of the key USAGE: 1 left Ctrl, 2 left Shift, 4 left Alt, 8, 10h, 20h the right ones; 0 none"
  (declare (type u32 usage))
  (case usage (#xE0 1) (#xE1 2) (#xE2 4) (#xE4 8) (#xE5 #x10) (#xE6 #x20) (t 0)))

(defun kbc-key-room (c)
  "T when the keyboard's queue has room for a key's longest sequence (8 bytes): a machine gives KBC-HID a host event
   only then"
  (declare (type kbc c))
  (<= (+ (kc-kn c) 8) +qsize+))

(defun kbc-hid (c usage down)
  "the key USAGE (its USB HID usage, page 7) pressed (DOWN 1) or released, as the keyboard's codes to its queue
   ([QEMU-PC] ps2_keyboard_event)"
  (declare (type kbc c) (type u32 usage down))
  (when (= (kc-kscan c) 1)
    (let ((m (key-mod-bit usage)) (set (kc-kset c)) (mods (kc-kmods c)))
      (declare (type u32 m set mods))
      (setf (kc-kmods c) (if (= down 1) (logior mods m) (logand mods (lognot m))))
      (setq mods (kc-kmods c))
      (cond ((= set 3)
             (dev-refuse c +rf-set3+ "ps2: the keyboard's scan code set 3 is not described: keys dropped"))
            ((= usage +key-pause+)
             (when (= down 1)
               (cond ((/= (logand mods 9) 0)
                      (if (= set 1) (put-codes c #xE0 #x46 #xE0 #xC6) (put-codes c #xE0 #x7E #xE0 #xF0 #x7E)))
                     ((= set 1) (put-codes c #xE1 #x1D #x45 #xE1 #x9D #xC5))
                     (t (put-codes c #xE1 #x14 #x77 #xE1 #xF0 #x14 #xF0 #x77)))
               (setf (kc-keys-sent c) (+ (kc-keys-sent c) 1))))
            ((= usage +key-print+)
             (cond ((/= (logand mods 4) 0)
                    (if (= set 1)
                        (if (= down 1) (put-codes c #xB8 #x38 #x54) (put-codes c #xD4 #xB8 #x38))
                        (if (= down 1) (put-codes c #xF0 #x11 #x11 #x84) (put-codes c #xF0 #x84 #xF0 #x11 #x11))))
                   ((/= (logand mods #x20) 0)
                    (if (= set 1)
                        (if (= down 1) (put-codes c #xE0 #xB8 #xE0 #x38 #x54) (put-codes c #xD4 #xE0 #xB8 #xE0 #x38))
                        (if (= down 1)
                            (put-codes c #xE0 #xF0 #x11 #xE0 #x11 #x84)
                            (put-codes c #xF0 #x84 #xE0 #xF0 #x11 #xE0 #x11))))
                   ((/= (logand mods #x1B) 0)
                    (if (= set 1)
                        (if (= down 1) (put-codes c #xE0 #x37) (put-codes c #xE0 #xB7))
                        (if (= down 1) (put-codes c #xE0 #x7C) (put-codes c #xE0 #xF0 #x7C))))
                   ((= set 1)
                    (if (= down 1) (put-codes c #xE0 #x2A #xE0 #x37) (put-codes c #xE0 #xB7 #xE0 #xAA)))
                   (t (if (= down 1) (put-codes c #xE0 #x12 #xE0 #x7C) (put-codes c #xE0 #xF0 #x7C #xE0 #xF0 #x12))))
             (setf (kc-keys-sent c) (+ (kc-keys-sent c) 1)))
            ((and (or (= usage #x90) (= usage #x91)) (= down 0)) nil) ; Hangul, Hanja: no break
            (t
             (let ((code (if (< usage 232) (if (= set 1) (aref *hid-set1* usage) (aref *hid-set2* usage)) 0)))
               (declare (type u32 code))
               (if (= code 0)
                   (dev-refuse c +rf-key+ "ps2: the key with HID usage " (hex usage 2) " has no code in set "
                               (udec set) ": dropped")
                   (progn
                     (when (logbitp 8 code) (put-keycode c #xE0))
                     (if (= set 1)
                         (put-keycode c (if (= down 1) (logand code #xFF) (logior (logand code #xFF) #x80)))
                         (progn (unless (= down 1) (put-keycode c #xF0))
                                (put-keycode c (logand code #xFF))))
                     (setf (kc-keys-sent c) (+ (kc-keys-sent c) 1))))))))
    (ob-fill c))
  nil)

;;; ---- the mouse -----------------------------------------------------------------------------

(defun clamp127 (x)
  (declare (type s32 x))
  (cond ((> x 127) 127) ((< x -127) -127) (t x)))

(defun mouse-packet (c)
  "one packet of the movement and buttons ([QEMU-PC] ps2_mouse_send_packet) -> 1, or 0 with no room"
  (declare (type kbc c))
  (if (< (- +qsize+ (kc-mn c)) (if (= (kc-mtype c) 0) 3 4))
      0
      (let ((dx (clamp127 (kc-mdx c))) (dy (clamp127 (kc-mdy c))))
        (declare (type s32 dx dy))
        (mq-put c (logior 8 (if (< dx 0) #x10 0) (if (< dy 0) #x20 0) (logand (kc-mbuttons c) 7)))
        (mq-put c (logand dx #xFF))
        (mq-put c (logand dy #xFF))
        (unless (= (kc-mtype c) 0) (mq-put c 0))                        ; the wheel: none
        (setf (kc-mdx c) (- (kc-mdx c) dx) (kc-mdy c) (- (kc-mdy c) dy))
        1)))

(defun mouse-sync (c force)
  "packets while the mouse is enabled in stream mode and moved (or FORCE, a button changed)"
  (declare (type kbc c) (type u32 force))
  (when (= (logand (kc-mstatus c) #x60) #x20)
    (let ((go 1) (f force))
      (declare (type u32 go f))
      (dotimes (k 8)
        (when (and (= go 1) (or (= f 1) (/= (kc-mdx c) 0) (/= (kc-mdy c) 0)))
          (if (= (mouse-packet c) 1) (setq f 0) (setq go 0))))))
  nil)

(defcommands ps2-mouse
  :width 8 :state (kbc c) :unknown ((mq-put c #xFE))
  :doc "the bytes to the mouse ([QEMU-PC] ps2_write_mouse)")

(definsn ps2-mouse scale-1 "11100110" (setf (kc-mstatus c) (logand (kc-mstatus c) #xEF)) (mq-put c #xFA))
(definsn ps2-mouse scale-2 "11100111" (setf (kc-mstatus c) (logior (kc-mstatus c) #x10)) (mq-put c #xFA))
(definsn ps2-mouse resolution "11101000" (:then ((setf (kc-mres c) v) (mq-put c #xFA)))
  (setf (kc-mcmd c) insn) (mq-put c #xFA))
(definsn ps2-mouse status "11101001"
  (mq-put c #xFA) (mq-put c (kc-mstatus c)) (mq-put c (kc-mres c)) (mq-put c (kc-mrate c)))
(definsn ps2-mouse stream "11101010" (setf (kc-mstatus c) (logand (kc-mstatus c) #xBF)) (mq-put c #xFA))
(definsn ps2-mouse packet "11101011" (mq-put c #xFA) (mouse-packet c))
(definsn ps2-mouse wrap-end "11101100" (:doc "ECh: no byte is echoed from here on; unknown where none was")
  (mq-put c (if (= (kc-mwrap c) 1) #xFA #xFE)) (setf (kc-mwrap c) 0))
(definsn ps2-mouse wrap "11101110" (:doc "EEh: every byte but ECh and FFh is echoed")
  (setf (kc-mwrap c) 1) (mq-put c #xFA))
(definsn ps2-mouse remote "11110000" (setf (kc-mstatus c) (logior (kc-mstatus c) #x40)) (mq-put c #xFA))
(definsn ps2-mouse identify "11110010" (mq-put c #xFA) (mq-put c (kc-mtype c)))
(definsn ps2-mouse rate "11110011" (:doc "F3h: samples a second, in the byte that follows; 200 100 80, 200 200 80: a wheel")
  (:then ((setf (kc-mrate c) v)
          (setf (kc-mdetect c)
                (case (kc-mdetect c)
                  (1 (case v (100 2) (200 3) (t 0)))
                  (2 (when (= v 80) (setf (kc-mtype c) 3)) 0)
                  (3 (when (= v 80) (setf (kc-mtype c) 4)) 0)
                  (t (if (= v 200) 1 0))))
          (mq-put c #xFA)))
  (setf (kc-mcmd c) insn) (mq-put c #xFA))
(definsn ps2-mouse enable "11110100" (setf (kc-mstatus c) (logior (kc-mstatus c) #x20)) (mq-put c #xFA))
(definsn ps2-mouse disable "11110101" (setf (kc-mstatus c) (logand (kc-mstatus c) #xDF)) (mq-put c #xFA))
(definsn ps2-mouse defaults "11110110" (setf (kc-mrate c) 100 (kc-mres c) 2 (kc-mstatus c) 0) (mq-put c #xFA))
(definsn ps2-mouse reset "11111111"
  (setf (kc-mrate c) 100 (kc-mres c) 2 (kc-mstatus c) 0 (kc-mtype c) 0 (kc-mwrap c) 0 (kc-mr c) 0 (kc-mn c) 0)
  (mq-put c #xFA) (mq-put c #xAA) (mq-put c 0))

(define-commands ps2-mouse :run mouse-command :item mouse-item)

(defun mouse-write (c v)
  "a byte to the mouse: the data of the command waiting, a byte to echo, or a command"
  (declare (type kbc c) (type u32 v))
  (let ((cmd (kc-mcmd c)))
    (declare (type u32 cmd))
    (cond ((/= cmd 0) (setf (kc-mcmd c) 0) (mouse-item c cmd 0 v))
          ((= (kc-mwrap c) 1)
           (command-case ps2-mouse v ((wrap-end reset) (mouse-command c v)) (t (mq-put c v))))
          (t (mouse-command c v))))
  nil)

(defun kbc-mouse (c dx dy buttons)
  "the mouse moved DX right and DY up (counts), BUTTONS (bit 0 left, 1 right, 2 middle) held"
  (declare (type kbc c) (type s32 dx dy) (type u32 buttons))
  (let ((changed (if (= (logand buttons 7) (kc-mbuttons c)) 0 1)))
    (declare (type u32 changed))
    (setf (kc-mdx c) (+ (kc-mdx c) dx) (kc-mdy c) (+ (kc-mdy c) dy) (kc-mbuttons c) (logand buttons 7))
    (when (> (kc-mdx c) 4096) (setf (kc-mdx c) 4096))
    (when (< (kc-mdx c) -4096) (setf (kc-mdx c) -4096))
    (when (> (kc-mdy c) 4096) (setf (kc-mdy c) 4096))
    (when (< (kc-mdy c) -4096) (setf (kc-mdy c) -4096))
    (mouse-sync c changed))
  (ob-fill c)
  nil)

(defun kbc-mouse-buttons (c)
  (declare (type kbc c))
  (kc-mbuttons c))

;;; ---- the controller's ports ----------------------------------------------------------------

(defcommands i8042-command
  :width 8 :state (kbc c)
  :unknown ((dev-refuse c +rf-cmd+ "ps2: an i8042 command not described: " (hex insn 2) " (ignored, as QEMU does)"))
  :doc "the bytes to port 64h ([QEMU-PC] kbd_write_command); the byte that follows some of them goes to port 60h")

(definsn i8042-command read-mode "00100000" (ctrl-reply c (kc-mode c) 0))
(definsn i8042-command write-mode "01100000" (:then ((setf (kc-mode c) v))) (setf (kc-wcmd c) insn))
(definsn i8042-command mouse-off "10100111" (setf (kc-mode c) (logior (kc-mode c) +mode-mouse-off+)))
(definsn i8042-command mouse-on "10101000"
  (setf (kc-mode c) (logand (kc-mode c) (wrap 32 (lognot +mode-mouse-off+)))) (ob-fill c))
(definsn i8042-command test-port "101010 - 1" (:doc "A9h the mouse's, ABh the keyboard's: no fault") (ctrl-reply c 0 0))
(definsn i8042-command self-test "10101010" (setf (kc-status c) (logior (kc-status c) +st-selftest+)) (ctrl-reply c #x55 0))
(definsn i8042-command keyboard-off "10101101" (setf (kc-mode c) (logior (kc-mode c) +mode-kbd-off+)))
(definsn i8042-command keyboard-on "10101110"
  (setf (kc-mode c) (logand (kc-mode c) (wrap 32 (lognot +mode-kbd-off+)))) (ob-fill c))
(definsn i8042-command read-inputs "11000000" (ctrl-reply c #x80 0))
(definsn i8042-command read-outputs "11010000" (ctrl-reply c (kc-outport c) 0))
(definsn i8042-command write-outputs "11010001" (:doc "D1h: bit 0 clear resets the CPU, bit 1 is A20")
  (:then ((setf (kc-outport c) v) (unless (logbitp 0 v) (setf (kc-reset-request c) 1))))
  (setf (kc-wcmd c) insn))
(definsn i8042-command send-back "1101001 aux:1" (:doc "D2h, D3h: the byte comes back as the keyboard's, the mouse's")
  (:then ((ctrl-reply c v aux)))
  (setf (kc-wcmd c) insn))
(definsn i8042-command to-mouse "11010100"
  (:then ((mouse-write c v) (setf (kc-mode c) (logand (kc-mode c) (wrap 32 (lognot +mode-mouse-off+))))))
  (setf (kc-wcmd c) insn))
(definsn i8042-command a20 "110111 on:1 1" (setf (kc-outport c) (logior (logand (kc-outport c) #xFD) (ash on 1))))
(definsn i8042-command pulse "1111 --- high:1" (:doc "F0h-FFh: outputs low for a moment; bit 0 resets the CPU")
  (when (= high 0) (setf (kc-reset-request c) 1)))

(define-commands i8042-command :run ctrl-command :item ctrl-item)

(defun ctrl-data (c v)
  "a byte to port 60h: the data of the command waiting, else to the keyboard ([QEMU-PC] kbd_write_data)"
  (declare (type kbc c) (type u32 v))
  (let ((w (kc-wcmd c)))
    (declare (type u32 w))
    (setf (kc-wcmd c) 0)
    (cond ((/= w 0) (ctrl-item c w 0 v))
          (t (kbd-write c v)
             (setf (kc-mode c) (logand (kc-mode c) (wrap 32 (lognot +mode-kbd-off+))))))
    (lines-update c)
    (ob-fill c))
  nil)

;;; The two ports are the address's bit 2 alone, so each is at four offsets of eight.
(defun data-read (c)
  "60h read: the output buffer emptied, the next byte waiting taken"
  (declare (type kbc c))
  (when (logbitp 0 (kc-status c))                                   ; [QEMU-PC] kbd_read_data
    (setf (kc-status c) (logand (kc-status c) (wrap 32 (lognot (logior +st-obf+ +st-mouse-obf+)))))
    (case (kc-obsrc c)
      (1 (setf (kc-obdata c) (kq-take c)))
      (2 (setf (kc-obdata c) (mq-take c)))
      (t (setf (kc-obdata c) (kc-cbdata c)
               (kc-pending c) (logand (kc-pending c)
                                      (wrap 32 (lognot (logior +pend-ctrl-kbd+ +pend-ctrl-aux+)))))))
    (lines-update c)
    (mouse-sync c 0)
    (ob-fill c))
  (kc-obdata c))

(defdevice i8042 :size 8 :width 8 :state (kbc c :declared t))
(defdevreg i8042 data    (0 :count 4 :stride 1) :keep 0 :read (data-read c) :read-acts t
  :write ((setf (kc-status c) (logand (kc-status c) (wrap 32 (lognot +st-cmd+))))
          (ctrl-data c v)))
(defdevreg i8042 status  (4 :count 4 :stride 1) :access :ro :place (kc-status c))
(defdevreg i8042 command (4 :count 4 :stride 1) :access :wo :keep 0
  :write ((setf (kc-status c) (logior (kc-status c) +st-cmd+))
          (ctrl-command c v)))
(define-device-access i8042 :read kbc-read :write i8042-write)

(defun kbc-write (c port v)
  "a byte to port 60h (data) or 64h (command)"
  (declare (type kbc c) (type u32 port v))
  (i8042-write c port (logand v #xFF))
  nil)

(defun kbc-reset (c)
  "power-on ([QEMU-PC] kbd_reset, ps2 reset): interrupts on, both ports enabled, A20 on, the devices reset"
  (declare (type kbc c))
  (dev-reset c)
  (setf (kc-mode c) (logior +mode-kbd-int+ +mode-mouse-int+)
        (kc-status c) (logior +st-cmd+ +st-unlocked+)
        (kc-outport c) #xCF                                                ; reset, A20, the ones
        (kc-pending c) 0 (kc-wcmd c) 0 (kc-cbdata c) 0 (kc-obdata c) 0 (kc-obsrc c) 0 (kc-reset-request c) 0
        (kc-keys-sent c) 0 (kc-pad c) 0 (kc-kmods c) 0 (kc-khigh c) 0 (kc-hst c) 0
        (kc-mr c) 0 (kc-mn c) 0 (kc-mcmd c) 0 (kc-mstatus c) 0 (kc-mres c) 2 (kc-mrate c) 100 (kc-mtype c) 0
        (kc-mdetect c) 0 (kc-mwrap c) 0 (kc-mdx c) 0 (kc-mdy c) 0 (kc-mbuttons c) 0 (kc-px c) #xFFFFFFFF (kc-py c) 0)
  (kbd-reset c)
  nil)

;;; ---- the host's pad and pointer ------------------------------------------------------------

(defun pad-key (bit)
  "the key the host pad's button BIT (src/lib pad order) stands for, 0 none"
  (declare (type u32 bit))
  (case bit
    (0 +key-backspace+) (3 +key-f1+) (4 +key-up+) (5 +key-right+) (6 +key-down+) (7 +key-left+)
    (8 +key-lctrl+) (9 +key-lshift+) (10 +key-pgup+) (11 +key-pgdn+) (12 +key-tab+) (13 +key-esc+)
    (14 +key-enter+) (15 +key-space+) (t 0)))

(defun kbc-pad (c digital pointer width height)
  "the host's pad (DIGITAL: host-pad-state's 16 button bits) as key presses and releases, and its pointer (POINTER:
   host-pointer's value) as the mouse over a screen of WIDTH x HEIGHT dots"
  (declare (type kbc c) (type u32 digital width height) (type u64 pointer))
  (let ((old (kc-pad c)) (new (logand digital #xFFFF)))
    (declare (type u32 old new))
    (unless (= old new)
      (dotimes (b 16)
        (let ((k (pad-key b)))
          (declare (type u32 k))
          (unless (or (= k 0) (= (ldb (byte 1 b) old) (ldb (byte 1 b) new)))
            (kbc-hid c k (if (logbitp b new) 1 0)))))
      (setf (kc-pad c) new)))
  (let ((x (ldb (byte 16 16) pointer)) (y (ldb (byte 16 0) pointer)) (down (ldb (byte 1 32) pointer)))
    (declare (type u32 x y down))
    (when (or (= down 1) (/= (kc-mbuttons c) 0))
      (if (= (kc-px c) #xFFFFFFFF)
          (kbc-mouse c 0 0 down)
          (let ((nx (ash (* x width) -16)) (ox (ash (* (kc-px c) width) -16))
                (ny (ash (* y height) -16)) (oy (ash (* (kc-py c) height) -16)))
            (declare (type s32 nx ox ny oy))
            (kbc-mouse c (- nx ox) (- oy ny) down)))
      (setf (kc-px c) (if (= down 1) x #xFFFFFFFF) (kc-py c) y)))
  nil)
