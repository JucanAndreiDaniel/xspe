;;;; dsi.lisp - Tegra's DSI host: packets out to the panel, its replies after a bus turnaround; the panel's identity.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [HEKATE] bdk/display/di.c and di.h (the T210 TRM "DSI" and MIPI DSI,
;;;; neither read here: *unverified* beyond that use). Registers by word:
;;;;
;;;;   09h RD_DATA: the RX FIFO's next word
;;;;   0Ah WR_DATA: a word into the TX FIFO
;;;;   0Fh HOST_CONTROL: IMM_BTA (3) hands the bus to the panel for its
;;;;       reply and reads 1 until the reply is in (here: at once)
;;;;   13h TRIGGER: HOST (1) sends the TX FIFO's packets, VIDEO (0); both
;;;;       clear themselves when sent (here: at once)
;;;;   15h STATUS: the RX FIFO's words (4:0)
;;;;
;;;; A packet's first word is its data type (5:0) and two bytes (15:8,
;;;; 23:16); a long packet's two bytes are its payload's length and the
;;;; payload follows. The panel takes SET_MAXIMUM_RETURN_PACKET_SIZE (37h)
;;;; and DCS reads (06h) and answers a DCS read at the next IMM_BTA: an
;;;; acknowledge-and-escape word (87h), then a DCS long read response (1Ch,
;;;; the length in 23:8) and the bytes. Every other packet (the panel's
;;;; init and power sequences) is taken without effect.
;;;;
;;;; The panel's identity (DCS 04h GET_DISPLAY_ID, or DAh-DCh a byte each):
;;;; the manufacturer, the version, the module. The model's panel: JDI
;;;; LAM062M109A, which [HEKATE] decodes from manufacturer 10h and module
;;;; 09h (id 0910h); the version byte is the model's, 00h.

(in-package :dev.soc.tegra)

(defconstant +panel-id1+ #x10)
(defconstant +panel-id2+ #x00)
(defconstant +panel-id3+ #x09)

(defstruct (tegra-dsi (:include dev) (:conc-name tdsi-))
  (tx (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (txn 0 :type (unsigned-byte 32))
  (rx (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (rxn 0 :type (unsigned-byte 32))
  (rxr 0 :type (unsigned-byte 32))
  (maxret 1 :type (unsigned-byte 32))     ; the reply size the host allows
  (pending 0 :type (unsigned-byte 32))    ; the DCS command a reply is owed for, #x100 + it; 0 none
  ;; UNVERIFIED panel DCS power/mode/pixel-format/address-mode state
  (sleep 1 :type (unsigned-byte 8))
  (disp 0 :type (unsigned-byte 8))
  (tear 0 :type (unsigned-byte 8))
  (addr-mode 0 :type (unsigned-byte 8))
  (pixfmt #x77 :type (unsigned-byte 8))
  ;; UNVERIFIED against silicon/JDI datasheet
  (brightness 0 :type (unsigned-byte 8))
  (ctrld 0 :type (unsigned-byte 8))
  (cabc 0 :type (unsigned-byte 8))
  (invert 0 :type (unsigned-byte 8)))

(defun tdsi-panel-reset (s)
  "reset all panel DCS state to power-on defaults (UNVERIFIED)"
  (declare (type tegra-dsi s))
  (setf (tdsi-sleep s) 1 (tdsi-disp s) 0 (tdsi-tear s) 0
        (tdsi-addr-mode s) 0 (tdsi-pixfmt s) #x77
        (tdsi-brightness s) 0 (tdsi-ctrld s) 0 (tdsi-cabc s) 0 (tdsi-invert s) 0)
  nil)

(defun tdsi-reset (s)
  (declare (type tegra-dsi s))
  (dev-reset s)
  (dotimes (i 64) (setf (aref (tdsi-tx s) i) 0))
  (dotimes (i 32) (setf (aref (tdsi-rx s) i) 0))
  (setf (tdsi-txn s) 0 (tdsi-rxn s) 0 (tdsi-rxr s) 0
        (tdsi-maxret s) 1 (tdsi-pending s) 0)
  (tdsi-panel-reset s)
  nil)

;;; The panel's DCS commands: what it is told, a command byte and its first parameter (UNVERIFIED), and what it is asked.
(defcommands dsi-panel :width 16 :state (tegra-dsi s))
(definsn dsi-panel soft-reset     "00000001 --------" (tdsi-panel-reset s))
(definsn dsi-panel sleep          "0001000 out:1 --------" (setf (tdsi-sleep s) (- 1 out)))
(definsn dsi-panel inversion      "0010000 on:1 --------" (setf (tdsi-invert s) on))
(definsn dsi-panel display        "0010100 on:1 --------" (setf (tdsi-disp s) on))
(definsn dsi-panel tearing-effect "0011010 on:1 --------" (setf (tdsi-tear s) on))
(definsn dsi-panel address-mode   "00110110 mode:8" (setf (tdsi-addr-mode s) mode))
(definsn dsi-panel pixel-format   "00111010 format:8" (setf (tdsi-pixfmt s) format))
(definsn dsi-panel brightness     "01010001 level:8" (setf (tdsi-brightness s) level))
(definsn dsi-panel control        "01010011 value:8" (setf (tdsi-ctrld s) value))
(definsn dsi-panel cabc           "01010101 value:8" (setf (tdsi-cabc s) value))
(define-commands dsi-panel :run dsi-panel-write)

(defcommands dsi-panel-read :width 8 :state (tegra-dsi s) :answers u32 :unknown (0)
  :doc "the bytes of the panel's reply")
(definsn dsi-panel-read display-id "00000100" (:then +panel-id1+ +panel-id2+ +panel-id3+))
(definsn dsi-panel-read power-mode "00001010"
  (:then ((logior #x80 (if (= (tdsi-sleep s) 0) #x18 0) (if (= (tdsi-disp s) 1) #x04 0)))))
(definsn dsi-panel-read address-mode "00001011" (:then ((tdsi-addr-mode s))))
(definsn dsi-panel-read pixel-format "00001100" (:then ((tdsi-pixfmt s))))
(definsn dsi-panel-read display-mode "00001101"
  (:then ((logior (if (= (tdsi-invert s) 1) #x20 0) (if (= (tdsi-tear s) 1) 1 0)))))
(definsn dsi-panel-read brightness "01010010" (:then ((tdsi-brightness s))))
(definsn dsi-panel-read control "01010100" (:then ((tdsi-ctrld s))))
(definsn dsi-panel-read cabc "01010110" (:then ((tdsi-cabc s))))
(definsn dsi-panel-read id1 "11011010" (:then +panel-id1+))
(definsn dsi-panel-read id2 "11011011" (:then +panel-id2+))
(definsn dsi-panel-read id3 "11011100" (:then +panel-id3+))
(define-commands dsi-panel-read :item dsi-panel-reply)

;;; The packets, from word AT of the TX FIFO on: the data type below, the virtual channel, two bytes or a payload's length
(defcommands dsi-packet :width 32 :state (tegra-dsi s) :with ((at u32)) :items ((k) (aref (tdsi-tx s) (+ at k))))
(definsn dsi-packet max-return "---------------- size:8 -- 110111" (:doc "37h SET_MAXIMUM_RETURN_PACKET_SIZE")
  (setf (tdsi-maxret s) (max 1 size)))
(definsn dsi-packet dcs-read "---------------- command:8 -- 000110" (:doc "06h: a reply is owed")
  (setf (tdsi-pending s) (+ #x100 command)))
(definsn dsi-packet dcs-write "-------- parameter:8 command:8 -- 0-0101" (:doc "05h, 15h: with a parameter and without")
  (dsi-panel-write s (logior (ash command 8) parameter)))
(definsn dsi-packet dcs-long "-------- length:16 -- 111001" (:doc "39h: the command and its parameters are the payload")
  (:takes (floor (+ length 3) 4))
  (when (and (> length 0) (< (+ at 1) (tdsi-txn s)))
    (dsi-panel-write s (logior (ash (ldb (byte 8 0) (item 1)) 8) (ldb (byte 8 8) (item 1))))))
;; the other long packets (data types x9h, xCh-xEh: MIPI DSI *unverified*): their payload skipped
(definsn dsi-packet long-9 "-------- length:16 -- --1001" (:takes (floor (+ length 3) 4)))
(definsn dsi-packet long-c "-------- length:16 -- --110-" (:takes (floor (+ length 3) 4)))
(definsn dsi-packet long-e "-------- length:16 -- --1110" (:takes (floor (+ length 3) 4)))
(define-commands dsi-packet :takes dsi-packet-takes :run dsi-packet-run)

(defun tdsi-send (s)
  "the TX FIFO's packets to the panel"
  (declare (type tegra-dsi s))
  (let ((at 0))
    (declare (type u32 at))
    (loop while (< at (tdsi-txn s)) do
      (dsi-packet-run s at)
      (setq at (+ at 1 (dsi-packet-takes s at (aref (tdsi-tx s) at))))))
  (setf (tdsi-txn s) 0)
  nil)

(defun tdsi-reply (s)
  "the bus turned around: the panel's reply to the DCS read owed, into the RX FIFO"
  (declare (type tegra-dsi s))
  (when (/= (tdsi-pending s) 0)
    (let ((cmd (- (tdsi-pending s) #x100)) (n (tdsi-maxret s)) (w 0))
      (setf (tdsi-rxn s) 0 (tdsi-rxr s) 0)
      (setf (aref (tdsi-rx s) 0) #x87 (aref (tdsi-rx s) 1) (logior #x1C (ash n 8)) (tdsi-rxn s) 2)
      (dotimes (k n)
        (setq w (logior w (ash (dsi-panel-reply s cmd k 0) (* 8 (mod k 4)))))
        (when (or (= (mod k 4) 3) (= k (- n 1)))
          (when (< (tdsi-rxn s) 32)
            (setf (aref (tdsi-rx s) (tdsi-rxn s)) w (tdsi-rxn s) (+ (tdsi-rxn s) 1)))
          (setq w 0)))
      (setf (tdsi-pending s) 0)))
  nil)

;;; ---- the registers -----------------------------------------------------------------------

(defun tdsi-rd-data (s)
  "the RX FIFO's next word, 0 when it is empty"
  (declare (type tegra-dsi s))
  (if (>= (tdsi-rxr s) (tdsi-rxn s))
      0
      (let ((w (aref (tdsi-rx s) (tdsi-rxr s))))
        (setf (tdsi-rxr s) (+ (tdsi-rxr s) 1))
        w)))

(defun tdsi-wr-data (s v)
  "a word into the TX FIFO"
  (declare (type tegra-dsi s) (type u32 v))
  (if (< (tdsi-txn s) 64)
      (setf (aref (tdsi-tx s) (tdsi-txn s)) v (tdsi-txn s) (+ (tdsi-txn s) 1))
      (dev-refuse s 0 "tegra dsi: TX FIFO overflow (> 64 words) dropped"))
  nil)

(defun tdsi-host-control (s)
  "PERIPH_RESET and IMM_BTA, done at once and cleared"
  (declare (type tegra-dsi s))
  (when (logbitp 7 (dev-reg s #x3C))
    ;; PERIPH_RESET (bit 7) resets panel DCS state and self-clears (UNVERIFIED)
    (setf (tdsi-txn s) 0 (tdsi-rxn s) 0 (tdsi-rxr s) 0 (tdsi-maxret s) 1 (tdsi-pending s) 0)
    (tdsi-panel-reset s)
    (dev-clear-bits s #x3C #x80))
  (when (logbitp 3 (dev-reg s #x3C))
    (tdsi-reply s)
    (dev-clear-bits s #x3C 8))
  nil)

;; every other register is kept and no more (DEV-REG)
(defdevice tdsi :size #x40000 :width 32 :lanes t :state (tegra-dsi s :declared t)
  :rest (dev-read s off)
  :rest-write ((dev-store s off v mask)))

(defdevreg tdsi rd-data      #x24 :place (dev-reg s #x24) :read (tdsi-rd-data s) :read-acts t)
(defdevreg tdsi wr-data      #x28 :keep 0 :read (dev-reg s #x28) :write ((tdsi-wr-data s v)))
(defdevreg tdsi host-control #x3C :place (dev-reg s #x3C) :write ((tdsi-host-control s)))
(defdevreg tdsi trigger      #x4C :place (dev-reg s #x4C) :keep #xFFFFFFFC :read 0
  :write ((when (logbitp 1 written) (tdsi-send s))))
(defdevreg tdsi status       #x54 :place (dev-reg s #x54) :read (logand (- (tdsi-rxn s) (tdsi-rxr s)) #x1F))

(define-device-access tdsi :read tdsi-read :write tdsi-write)
