;;;; hidkbd.lisp - USB 1.1 Full-Speed HID Boot Keyboard device ([USB20], [HID111]).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared USB peripheral reusable by any host controller under src/dev/usb/
;;;; (OHCI, EHCI, xHCI). Answers standard USB 1.1 device/config/string and
;;;; HID class requests on EP0 and produces 8-byte HID Boot Keyboard reports
;;;; on interrupt IN EP1 from xspe's abstract HID keyboard (host-hid-key) and
;;;; pad 0 (host-hid-sample: D-pad -> arrow keys, Cross/Start -> Enter,
;;;; Circle/Select -> Escape).

(in-package :dev.usb.core)

(defstruct (usb-hid-kbd (:conc-name uhk-))
  (addr 0 :type u32)                      ; assigned USB device address (0 after reset)
  (pend-addr 0 :type u32)                 ; pending SET_ADDRESS applied on status stage
  (cfg 0 :type u32)                       ; active configuration (0: unconfigured, 1: active)
  (sent 0 :type u32)                      ; 1 once initial idle report has been sent
  (ep0-len 0 :type u32)                   ; bytes staged in ep0 for next IN data stage
  (ep0-pos 0 :type u32)                   ; read cursor inside ep0
  (enum-said 0 :type u32)                 ; 1 once configuration has been logged
  (reports 0 :type u32)                   ; interrupt IN reports emitted
  (ep0 (make-array 128 :element-type 'u8 :initial-element 0) :type (simple-array u8 (128)))
  (cur (make-array 8 :element-type 'u8 :initial-element 0) :type (simple-array u8 (8)))
  (last (make-array 8 :element-type 'u8 :initial-element 0) :type (simple-array u8 (8))))

(defun usb-hid-kbd-addr (k) (declare (type usb-hid-kbd k)) (uhk-addr k))
(defun usb-hid-kbd-cfg (k) (declare (type usb-hid-kbd k)) (uhk-cfg k))
(defun usb-hid-kbd-reports (k) (declare (type usb-hid-kbd k)) (uhk-reports k))

(defun usb-hid-kbd-reset (k)
  "USB bus/port reset: address 0, unconfigured, empty report state"
  (declare (type usb-hid-kbd k))
  (setf (uhk-addr k) 0 (uhk-pend-addr k) 0 (uhk-cfg k) 0 (uhk-sent k) 0
        (uhk-ep0-len k) 0 (uhk-ep0-pos k) 0 (uhk-enum-said k) 0)
  (dotimes (i 8) (setf (aref (uhk-cur k) i) 0 (aref (uhk-last k) i) 0))
  nil)

(defmacro uhk-fill-ep0 (k bytes)
  `(progn
     ,@(loop for b in bytes for i from 0 collect `(setf (aref (uhk-ep0 ,k) ,i) ,b))
     ,(length bytes)))

(defun uhk-load-desc (k dtype didx)
  "stage descriptor (DTYPE, DIDX) in K's EP0 buffer -> byte length (0 if unsupported)"
  (declare (type usb-hid-kbd k) (type u32 dtype didx))
  (cond
    ;; Device descriptor (18 bytes, [USB20] 9.6.1): USB 1.10, MPS0 = 8, 1 configuration
    ((= dtype +usb-desc-device+)
     (uhk-fill-ep0 k (#x12 #x01 #x10 #x01 #x00 #x00 #x00 #x08
                      #x4C #x05 #x69 #x02 #x00 #x01 #x01 #x02 #x00 #x01)))
    ;; Configuration (9) + Interface (9: HID/Boot/Kbd) + HID (9: 63B report) + Endpoint (7: EP1 IN, 8B, 10ms)
    ((= dtype +usb-desc-config+)
     (uhk-fill-ep0 k (#x09 #x02 #x22 #x00 #x01 #x01 #x00 #xA0 #x32
                      #x09 #x04 #x00 #x00 #x01 #x03 #x01 #x01 #x00
                      #x09 #x21 #x11 #x01 #x00 #x01 #x22 #x3F #x00
                      #x07 #x05 #x81 #x03 #x08 #x00 #x0A)))
    ;; String descriptors ([USB20] 9.6.7): langID 0x0409, "xspe", "USB Keyboard"
    ((and (= dtype +usb-desc-string+) (= didx 0))
     (uhk-fill-ep0 k (#x04 #x03 #x09 #x04)))
    ((and (= dtype +usb-desc-string+) (= didx 1))
     (uhk-fill-ep0 k (#x0A #x03 #x78 #x00 #x73 #x00 #x70 #x00 #x65 #x00)))
    ((and (= dtype +usb-desc-string+) (= didx 2))
     (uhk-fill-ep0 k (#x1A #x03 #x55 #x00 #x53 #x00 #x42 #x00 #x20 #x00
                      #x4B #x00 #x65 #x00 #x79 #x00 #x62 #x00 #x6F #x00
                      #x61 #x00 #x72 #x00 #x64 #x00)))
    ;; HID Report descriptor (63 bytes, standard Boot Keyboard [HID111] Appendix B.1)
    ((= dtype #x22)
     (uhk-fill-ep0 k (#x05 #x01 #x09 #x06 #xA1 #x01 #x05 #x07 #x19 #xE0 #x29 #xE7 #x15 #x00 #x25 #x01
                      #x75 #x01 #x95 #x08 #x81 #x02 #x95 #x01 #x75 #x08 #x81 #x01 #x95 #x05 #x75 #x01
                      #x05 #x08 #x19 #x01 #x29 #x05 #x91 #x02 #x95 #x01 #x75 #x03 #x91 #x01 #x95 #x06
                      #x75 #x08 #x15 #x00 #x25 #xE7 #x05 #x07 #x19 #x00 #x29 #xE7 #x81 #x00 #xC0)))
    (t 0)))

(defun uhk-sample (k)
  "sample host keyboard and pad 0 into K's 8-byte HID Boot Keyboard report buffer"
  (declare (type usb-hid-kbd k))
  (let ((mod 0) (n 0) (cur (uhk-cur k)))
    (declare (type u32 mod n) (type (simple-array u8 (8)) cur))
    (dotimes (i 8) (setf (aref cur i) 0))
    ;; modifier keys: HID usages 0xE0..0xE7
    (dotimes (m 8)
      (when (/= (host-hid-key (+ #xE0 m)) 0)
        (setq mod (logior mod (ash 1 m)))))
    (setf (aref cur 0) mod)
    ;; regular keys: HID usages 0x04..0x65 (up to 6 simultaneous keys)
    (loop for u from #x04 to #x65 do
      (when (and (< n 6) (/= (host-hid-key u) 0))
        (setf (aref cur (+ 2 n)) u)
        (setq n (+ n 1))))
    ;; pad 0 (live gamepad or --pad-script): D-pad -> arrows, Cross/Start -> Enter, Circle/Select -> Esc
    (let ((pad (host-hid-sample 0)))
      (declare (type u64 pad))
      (when (and (< n 6) (logbitp 4 pad)) (setf (aref cur (+ 2 n)) #x52) (setq n (+ n 1)))
      (when (and (< n 6) (logbitp 6 pad)) (setf (aref cur (+ 2 n)) #x51) (setq n (+ n 1)))
      (when (and (< n 6) (logbitp 7 pad)) (setf (aref cur (+ 2 n)) #x50) (setq n (+ n 1)))
      (when (and (< n 6) (logbitp 5 pad)) (setf (aref cur (+ 2 n)) #x4F) (setq n (+ n 1)))
      (when (and (< n 6) (or (logbitp 14 pad) (logbitp 3 pad)))
        (setf (aref cur (+ 2 n)) #x28) (setq n (+ n 1)))
      (when (and (< n 6) (or (logbitp 13 pad) (logbitp 0 pad)))
        (setf (aref cur (+ 2 n)) #x29) (setq n (+ n 1)))))
  nil)

;;; SETUP's requests by their bRequest ([USB20] table 9-4; the class's [HID111] 7.2); WVAL is wValue, WLEN wLength.

(defcommands uhk-standard
  :width 8 :state (usb-hid-kbd k) :with ((wval u32) (wlen u32)) :unknown (nil)
  :doc "the standard requests that the keyboard answers")
(definsn uhk-standard get-status "00000000" (:doc "GET_STATUS")
  (setf (aref (uhk-ep0 k) 0) 0 (aref (uhk-ep0 k) 1) 0 (uhk-ep0-len k) (min 2 wlen)))
(definsn uhk-standard set-address "00000101" (:doc "SET_ADDRESS: taken at the status stage")
  (setf (uhk-pend-addr k) (logand wval #x7F)))
(definsn uhk-standard get-descriptor "00000110" (:doc "GET_DESCRIPTOR: type, then index")
  (let ((dlen (uhk-load-desc k (ash wval -8) (logand wval #xFF))))
    (declare (type u32 dlen))
    (setf (uhk-ep0-len k) (min dlen wlen))))
(definsn uhk-standard get-config "00001000" (:doc "GET_CONFIGURATION")
  (setf (aref (uhk-ep0 k) 0) (logand (uhk-cfg k) #xFF) (uhk-ep0-len k) (min 1 wlen)))
(definsn uhk-standard set-config "00001001" (:doc "SET_CONFIGURATION")
  (setf (uhk-cfg k) (logand wval #xFF) (uhk-sent k) 0)
  (when (= (uhk-enum-said k) 0)
    (setf (uhk-enum-said k) 1)
    (say 1 "usb: HID boot keyboard configured (addr " (udec (uhk-addr k)) ")")))
(define-commands uhk-standard :run uhk-standard-request)

(defcommands uhk-class
  :width 8 :state (usb-hid-kbd k) :with ((wlen u32)) :unknown (nil)
  :doc "the HID class requests that the keyboard answers: SET_REPORT, SET_IDLE and SET_PROTOCOL do nothing")
(definsn uhk-class get-report "00000001" (:doc "GET_REPORT: the keys as they are now")
  (uhk-sample k)
  (dotimes (i 8) (setf (aref (uhk-ep0 k) i) (aref (uhk-cur k) i)))
  (setf (uhk-ep0-len k) (min 8 wlen)))
(define-commands uhk-class :run uhk-class-request)

(defun usb-hid-kbd-setup (k setup-lo setup-hi)
  "handle an 8-byte EP0 SETUP packet (little-endian words SETUP-LO, SETUP-HI)"
  (declare (type usb-hid-kbd k) (type u32 setup-lo setup-hi))
  (let ((b0 (usb-setup-bmrequesttype setup-lo))
        (req (usb-setup-brequest setup-lo))
        (wval (usb-setup-wvalue setup-lo))
        (wlen (usb-setup-wlength setup-hi)))
    (declare (type u32 b0 req wval wlen))
    (setf (uhk-ep0-len k) 0 (uhk-ep0-pos k) 0)
    (cond ((= (logand b0 #x60) 0) (uhk-standard-request k wval wlen req))      ; bmRequestType[6:5]
          ((= (logand b0 #x60) #x20) (uhk-class-request k wlen req))))
  nil)

(defun usb-hid-kbd-ep0-rem (k)
  "remaining bytes staged in K's EP0 IN buffer"
  (declare (type usb-hid-kbd k))
  (if (< (uhk-ep0-pos k) (uhk-ep0-len k)) (- (uhk-ep0-len k) (uhk-ep0-pos k)) 0))

(defun usb-hid-kbd-ep0-take (k)
  "consume and return the next staged EP0 IN byte"
  (declare (type usb-hid-kbd k))
  (let* ((pos (uhk-ep0-pos k))
         (b (if (< pos (uhk-ep0-len k)) (aref (uhk-ep0 k) pos) 0)))
    (declare (type u32 pos b))
    (when (< pos (uhk-ep0-len k)) (setf (uhk-ep0-pos k) (+ pos 1)))
    b))

(defun usb-hid-kbd-ep0-status-in (k)
  "complete an EP0 IN status stage, committing any pending SET_ADDRESS ([USB20] 9.4.6)"
  (declare (type usb-hid-kbd k))
  (when (/= (uhk-pend-addr k) 0)
    (setf (uhk-addr k) (uhk-pend-addr k) (uhk-pend-addr k) 0))
  nil)

(defun usb-hid-kbd-poll (k)
  "sample keyboard state; return 1 and latch report if changed (or initial report), else 0 (NAK)"
  (declare (type usb-hid-kbd k))
  (uhk-sample k)
  (let ((diff (if (= (uhk-sent k) 0) 1 0))
        (cur (uhk-cur k)) (last (uhk-last k)))
    (declare (type u32 diff) (type (simple-array u8 (8)) cur last))
    (when (= diff 0)
      (dotimes (i 8)
        (when (/= (aref cur i) (aref last i)) (setq diff 1))))
    (when (= diff 1)
      (dotimes (i 8) (setf (aref last i) (aref cur i)))
      (setf (uhk-sent k) 1 (uhk-reports k) (+ (uhk-reports k) 1))
      (when (<= (uhk-reports k) 16)
        (say 2 "usb: hid-kbd report #" (udec (uhk-reports k)) " mod=" (hex (aref last 0) 2)
             " key0=" (hex (aref last 2) 2))))
    diff))

(defun usb-hid-kbd-report-byte (k i)
  "byte I (0..7) of K's most recently latched 8-byte HID Boot Keyboard report"
  (declare (type usb-hid-kbd k) (type u32 i))
  (if (< i 8) (aref (uhk-last k) i) 0))
