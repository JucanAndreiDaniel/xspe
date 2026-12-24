;;;; sc.lisp - the PS3's system controller (syscon) as the Cell sees it: its mailbox and its services.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The transport ([PSDEVSC]: "Syscon lives at the mmio space of
;;;; 0x24000080000"; its table of offsets):
;;;;
;;;;   +C000 .. +CFEF  syscon's packet, which the Cell reads
;;;;   +CFF0           syscon's send count (its low half at +CFF2)
;;;;   +CFF4           syscon's count of the Cell's packets it has taken (+CFF6)
;;;;   +D000 .. +DFEF  the Cell's packet, which syscon reads
;;;;   +DFF0           the Cell's send count (+DFF2)
;;;;   +DFF4           the Cell's count of syscon's packets it has taken (+DFF6)
;;;;   +E100           written by the Cell: a packet is waiting
;;;;
;;;; Each side writes only its own page *(our reading of Rebug 4.84.2's LV0:
;;;; its send path 0x0800BA4C writes +DFF0 and rings +E100, its receive path
;;;; 0x0800B7B8 reads +CFF2 and +DFF6 and writes +DFF4; [PSDEVSC] says which
;;;; side counts, not where)*. A count word holds the count in both halves.
;;;; LV0 also polls +E004 (nonzero: syscon wants attention) and, after
;;;; reading a packet, writes 1 to +E104 *(LV0's code, not in [PSDEVSC])*.
;;;;
;;;; A packet ([PSDEVSC] "Syscon Packet Headers"; the checks of LV0's
;;;; receive path): byte 0 the service, byte 1 the format (1), bytes 2:3 a
;;;; tag the reply repeats, bytes 6:7 0x8000 plus the sum of bytes 0 to 5,
;;;; bytes 8:11 a channel the reply repeats (LV1 4.84 writes N of the
;;;; /dev/scN it sends through, 3 for /dev/sc3, and its dispatcher at
;;;; 0x2F5398 gives a reply to the reader of channel 0 to 4 that the word
;;;; names; LV0 sends 0 and takes a reply only with 0 *(our reading of
;;;; both)*), bytes 12:13 and 14:15 the
;;;; body's length (twice), the body from byte 16, padded to 4 bytes, then 4
;;;; bytes whose low half is 0 minus the 16-bit sum of every byte before
;;;; them. (LV0's first packet, `18 01 00 01 00 00 80 1A ... 01 14 00 00 00
;;;; 00 FF 33`, checks out.)
;;;;
;;;; The interrupt (LV1 4.84's handler 0x20A564, registered for the
;;;; Southbridge's source 14, "Spider SC" in [PSDEVHV]'s table): +E000 is
;;;; its enable, bit 1 (LV1 writes 2 to enable it, and clears bit 1 in its
;;;; handler). +E004 reads bit 1 set while syscon has a packet the Cell has
;;;; not taken (its send count, +CFF2, is not the Cell's count of taken
;;;; packets, +DFF6), and bit 0 set always: LV0 waits for +E004 to be
;;;; nonzero before its first packet (0x0800BF18), when nothing is waiting
;;;; *(bit 0's meaning is our reading: syscon is up, unverified)*. Source 14
;;;; is high while bit 1 of both is set *(our reading of the handler)*.
;;;;
;;;; Syscon takes a packet when the Cell rings +E100, and its reply is in
;;;; place at once (the time syscon takes is not described). The services
;;;; ([PSDEVSC] "Syscon Services") are described one request at a time, as
;;;; a run asks for them; the reply to each is our reading of the LV0 code
;;;; that reads it, and the values are *(unverified)*. A request no rule
;;;; describes is named once and gets no reply: LV0 then waits, and the log
;;;; says what is missing.

(in-package :sys.ps3.hw)

(defconstant +sc-c+ #x2400008C000)         ; syscon's page
(defconstant +sc-d+ #x2400008D000)         ; the Cell's page
(defconstant +sc-ie+ #x2400008E000)
(defconstant +sc-attn+ #x2400008E004)
(defconstant +sc-irq+ 14)                  ; the Southbridge's interrupt source of syscon
(defconstant +sc-ring+ #x2400008E100)
(defconstant +sc-taken+ #x2400008E104)
(defconstant +sc-body-max+ #xFD0)          ; the body room in a page: 0xFF0 less the header and the sum

(declaim (type (simple-array u8 (4096)) *sc-c* *sc-d*)
         (type (simple-array u32 (64)) *sc-named*)
         (type (simple-array u8 (264)) *sc-out*)
         (type u32 *sc-named-n* *sc-out-n* *sc-packets* *sc-line* *sc-line-n*))
(defparameter *sc-c* (make-array 4096 :element-type 'u8 :initial-element 0))
(defparameter *sc-d* (make-array 4096 :element-type 'u8 :initial-element 0))
(defparameter *sc-named* (make-array 64 :element-type 'u32 :initial-element 0))
(defparameter *sc-named-n* 0)
(defparameter *sc-out* (make-array 264 :element-type 'u8 :initial-element 0)) ; the reply's body
(defparameter *sc-out-n* 0)
(defparameter *sc-packets* 0)              ; the Cell's packets taken
;;; The four words after the two pages.
(defdevice sc :size #x200)
(defdevreg sc enable    #x000 :var *sc-enable* :write ((sc-irq)))
(defdevreg sc attention #x004 :access :ro :fields ((up 0 1 :is 1) (waiting 1 1 :is (sc-waiting))))
(defdevreg sc ring      #x100 :keep 0 :write ((sc-take)))
(defdevreg sc taken     #x104 :keep 0)     ; LV0 writes 1 after it read a packet
(defparameter *sc-line* 0)                 ; a staged line for the console service's text
(defparameter *sc-line-n* 0)

;;; ---- the pages, big-endian ------------------------------------------------------------------------

(defun page-get (page off size)
  (declare (type (simple-array u8 (4096)) page) (type u32 off size))
  (let ((v 0))
    (declare (type u64 v))
    (dotimes (i size v)
      (setq v (logior (ash (ldb (byte 56 0) v) 8) (aref page (logand (+ off i) #xFFF)))))))

(defun page-put (page off size v)
  (declare (type (simple-array u8 (4096)) page) (type u32 off size) (type u64 v))
  (dotimes (i size)
    (setf (aref page (logand (+ off i) #xFFF)) (ldb (byte 8 (* 8 (- size 1 i))) v)))
  nil)

(defun page-sum (page off n)
  "the 16-bit sum of N bytes of PAGE from OFF"
  (declare (type (simple-array u8 (4096)) page) (type u32 off n))
  (let ((s 0))
    (declare (type u32 s))
    (dotimes (i n (logand s #xFFFF))
      (setq s (+ s (aref page (logand (+ off i) #xFFF)))))))

(defun pad4 (n) (declare (type u32 n)) (logand (+ n 3) #xFFFFFFFC))

;;; ---- naming what is not described ------------------------------------------------------------------

(defun sc-name (service a b)
  "a request no rule describes: named the first time (the service and the body's first two bytes)"
  (declare (type u32 service a b))
  (let ((key (logior (ash service 16) (ash a 8) b)) (seen nil))
    (declare (type u32 key))
    (dotimes (k *sc-named-n*)
      (when (= (aref *sc-named* k) key) (setq seen t)))
    (unless (or seen (>= *sc-named-n* 64))
      (setf (aref *sc-named* *sc-named-n*) key)
      (setq *sc-named-n* (+ *sc-named-n* 1))
      (say 1 "ps3: syscon: service " (hex service 2) " request " (hex a 2) " " (hex b 2)
           " is not described: no reply (pc " (hex *pc-now* 8) ")")))
  nil)

;;; ---- the services ----------------------------------------------------------------------------------

;; SERV_VERS, 0x18 ([PSDEVSC]: "Version Service - Versioning related (SC Type/Major-,Minor Version)"). The
;; request's body is 1 and a command; the reply's body is 4 bytes: a status (0), a byte LV0 does not read,
;; and a 16-bit value (LV0 0x08003644 reads bytes 0, 2 and 3). Command 0x12 is the version LV0 calls
;; sc_version: above 0x107 LV0 reads sys.hw.config and sys.hw.config_version from syscon's NVS, and
;; otherwise it sets them to -1 (0x080036E4). Command 0x14 is the version LV0 compares with 0x102
;; (0x08011598, "sc_version nvs"): at or below it LV0 does not use NVS, and every EEPROM read fails with
;; -8 (0x08011660). A console reads its EEPROM, so the NVS version is above 0x102; sc_version stays at or
;; below 0x107, so LV0 takes sys.hw.config as -1 *(the PS3's values are not known: unverified)*.
(defconstant +sc-version+ #x0100)
(defconstant +sc-nvs-version+ #x0103)

(defun sc-reply-u16 (v)
  (setf (aref *sc-out* 0) 0 (aref *sc-out* 1) 0
        (aref *sc-out* 2) (ldb (byte 8 8) v) (aref *sc-out* 3) (ldb (byte 8 0) v))
  (setq *sc-out-n* 4)
  1)

;; SERV_CONSOLE, 0x20 ([PSDEVSC] "Debug Output": "Sends string to Syscon TTY ... Start message with
;; 0x00. Will print as much as packet length"): the text after the 0 goes to the log, a "ps3: syscon tty:"
;; line at each 0x0A (LV0 sends its lines in pieces). A 0 byte ends a piece. The reply's body is empty
;; *(LV0's caller 0x0800B540 does not read it: unverified)*.
(defconstant +sc-line-max+ 256)

(defun sc-tty-flush ()
  (when (> *sc-line-n* 0)
    (say 1 "ps3: syscon tty: " (text *sc-line* *sc-line-n*))
    (setq *sc-line-n* 0))
  nil)

(defun sc-console (len)
  (declare (type u32 len))
  (loop for i from 17 below (min (+ 16 len) #xFF0)
        do (let ((c (aref *sc-d* i)))
             (cond ((= c 0) (return))
                   ((= c 10) (sc-tty-flush))
                   ((= c 13) nil)
                   (t (mem-write 8 (+ *sc-line* *sc-line-n*) c)
                      (setq *sc-line-n* (+ *sc-line-n* 1))
                      (when (>= *sc-line-n* +sc-line-max+) (sc-tty-flush))))))
  (setq *sc-out-n* 0)
  1)

;; SERV_SYSPM, 0x13 ([PSDEVSC]: "Power Service - Controls system power and related info. (Power Up/Power
;; Button Mode, Wake Source, RTC too.)"). Request 0x12 sets the wake source ([PSDEVSC]'s packet "Set Wake Up
;; Source to Restart after Shutdown" is 0x13 with body 0x12): the body is 0x12, three zero bytes and the
;; source as a 32-bit value (LV0 0x0800C300). The reply's body is one status byte: 0 is done, 1 gives LV0's
;; -10007 (LV0 0x0800C34C). The source is kept for a later request that reads it. Request 0x10 (body
;; 0x10 alone, LV0 0x0800C398) reads it: the reply's body is 8 bytes (or 16, a later form LV0 also takes),
;; status 0, three bytes LV0 keeps but does not use, then the source as a 32-bit value at byte 4, which LV0
;; gives LV1 as sys.wake_source (0x080071D8) *(unverified: that 0x10 reads what 0x12 sets is our reading,
;; not in a document; the three bytes are 0 here)*.
;; Request 0x33 (body 0x33 alone) is sent by LV1 after its boot's profile check: LV1's own driver for it
;; (LV1 0x002B721C) takes an 8-byte reply, status 0, and keeps the 32-bit value at byte 4 (status 1 gives
;; -10003). No source gives the value's meaning: it is 0 here, and the first request is named *(our choice;
;; the reply's form is our reading of LV1, unverified)*.
(declaim (type u32 *sc-wake*))
(defparameter *sc-wake* 0)
(declaim (type u32 *sc-33-named*))
(defparameter *sc-33-named* 0)

(defun sc-status (st)
  (declare (type u32 st))
  (setf (aref *sc-out* 0) st)
  (setq *sc-out-n* 1)
  1)

;; SERV_NVS, 0x14 ([PSDEVSC]: "NVS Service - Used for eeprom read/write"). LV0 reads with the body 0x20,
;; a block (0 to 3), an offset and a count (0 for 256) (LV0 0x0800C128). The reply's body is a status byte
;; (0: done), three bytes LV0 does not read, then the bytes read (LV0 copies the body less 4). Each block
;; is 256 bytes here. The EEPROM holds each console's own data, and no document gives it: it reads as
;; erased, 0xFF *(unverified)*.
;;
;; LV0 also takes block 0xFF (0x0800C188), and reads one byte of it at offset 0 ("sc_nv_storage",
;; 0x08002810): LV0 keeps its low 2 bits and gives them to LV1 as sys.boot.gos, which LV1's system
;; manager logs as "initial gos boot". No document gives this block: here it is a fifth block, slot 4,
;; that reads 0 *(unverified: our choice, as a console that boots its first OS in the usual way)*.
(defconstant +sc-nvs-own+ #xFF)            ; the block of syscon's own NV storage

;; Block 2, offset 0x13 (EEPROM 0x48C13): LV0 reads this byte (0x08003004, its region 2 at 0x48C00) and
;; gives it to LV1 as sys.flash.ext. LV1's VFLASH storage device (0x0025287C) takes its low 2 bits: bit 0
;; clear sets one flag (+3976), bit 0 set with bit 1 clear sets the other (+3984), and erased (0xFF) sets
;; neither, and /dev/rflash1 does not open. VFLASH sends requests to region 1 of the HDD ([PSDEVHV]
;; "Virtual FLASH device (VFLASH)"). Here the byte is 0: the console whose flash is all on its flash chip,
;; with no VFLASH on the HDD *(unverified: no document gives the bits; the user's choice of 2026-12-19)*.
(defconstant +sc-nvs-flash-ext+ (+ (* 2 256) #x13))

(declaim (type (simple-array u8 (1280)) *sc-nvs*))
(defparameter *sc-nvs* (make-array 1280 :element-type 'u8 :initial-element #xFF))

(defun sc-nvs-read ()
  (let* ((block (aref *sc-d* 17)) (off (aref *sc-d* 18)) (n (aref *sc-d* 19)) (count (if (= n 0) 256 n))
         (slot (cond ((= block +sc-nvs-own+) 4) ((<= block 3) block) (t 5))))
    (declare (type u32 block off n count slot))
    (if (or (> slot 4) (> (+ off count) 256))
        (progn (sc-name #x14 #x20 block) 0)
        (progn
          (dotimes (i 4) (setf (aref *sc-out* i) 0))
          (dotimes (i count) (setf (aref *sc-out* (+ 4 i)) (aref *sc-nvs* (+ (* slot 256) off i))))
          (setq *sc-out-n* (+ 4 count))
          1))))

;; LV1 writes with the body 0x10, a block (0 to 3, or 0xFF), an offset, a count (0 for 256) and the bytes
;; (LV1 0x002B7858). It reads the reply's first byte as a status: 0 is done; 1 to 5 give its errors
;; (LV1 0x002B77D4). Here the reply is that status and three zero bytes, the form of a read's reply
;; *(unverified: LV1 reads only the status)*. The bytes go into the blocks that later reads give.
(defun sc-nvs-write (len)
  (declare (type u32 len))
  (let* ((block (aref *sc-d* 17)) (off (aref *sc-d* 18)) (n (aref *sc-d* 19)) (count (if (= n 0) 256 n))
         (slot (cond ((= block +sc-nvs-own+) 4) ((<= block 3) block) (t 5))))
    (declare (type u32 block off n count slot))
    (if (or (> slot 4) (> (+ off count) 256) (/= len (+ 4 count)))
        (progn (sc-name #x14 #x10 block) 0)
        (progn
          (dotimes (i count) (setf (aref *sc-nvs* (+ (* slot 256) off i)) (aref *sc-d* (+ 20 i))))
          (dotimes (i 4) (setf (aref *sc-out* i) 0))
          (setq *sc-out-n* 4)
          1))))

;; SERV_SETCFG, 0x12 ([PSDEVSC]: "Config Info Service (BE Count, Error Log....)"). The request's body is
;; two bytes; the reply's body is 8 bytes: byte 1 a status (0: done; 1 gives LV0's -10001), the value from
;; byte 4 (LV0 0x0800B074 and 0x0800B338). Request 03 10 is the Cell's reference clock, be.0.ref_clk:
;; LV0 asks with its "less 1/400" flag (0x08003BFC), so 400 MHz gives 399 MHz. Request 03 00 is the core
;; clock multiplier, be.0.nclk = ref_clk * multiplier: the byte indexes LV0's table 2, 4, 6, 8, 10, 12, 16,
;; 20 (0x0800B3A8). Byte 3 (8) gives 3.192 GHz, forty times the 79.8 MHz time base LV0 writes as
;; be.0.tb_clk *(that agreement is our reading; the PS3's values are not in a local document: unverified)*.
(defconstant +sc-ref-clk+ 400000000)
(defconstant +sc-clk-mult+ 3)              ; the index of 8 in LV0's table

;; Request 20 10 is the board's platform ID, eight bytes from body byte 4 (LV0 0x0800B248), which LV0 gives
;; LV1 as plat.id (0x08006F08); when syscon gives none, LV0 takes "unknown". [PSDEVSC2] lists the platform IDs
;; that each syscon firmware supports. Here it is "CokE10", the ID that Mullion's firmware v1.4.4 (COOKIE
;; 302) adds, the factory firmware of a NOR-flash board (DIA-001) *(unverified: which ID that board reports
;; is our choice)*.
(defconstant +sc-plat-id+ #x436F6B4531300000)   ; "CokE10", zero-padded

(defun sc-reply-cfg-8 (v)
  "the reply of a SETCFG request whose value is 8 bytes"
  (declare (type u64 v))
  (dotimes (i 12) (setf (aref *sc-out* i) 0))
  (page-put-out 4 8 v)
  (setq *sc-out-n* 12)
  1)

(defun sc-reply-cfg (v)
  (dotimes (i 8) (setf (aref *sc-out* i) 0))
  (page-put-out 4 4 v)
  (setq *sc-out-n* 8)
  1)

(defun page-put-out (off size v)
  (declare (type u32 off size) (type u64 v))
  (dotimes (i size) (setf (aref *sc-out* (+ off i)) (ldb (byte 8 (* 8 (- size 1 i))) v)))
  nil)

(defun sc-serve (service len)
  "the Cell's packet (its body LEN bytes) taken: its reply's body in *SC-OUT* -> 1, or 0 for no reply"
  (declare (type u32 service len))
  (let ((a (if (> len 0) (aref *sc-d* 16) 0))
        (b (if (> len 1) (aref *sc-d* 17) 0)))
    (declare (type u32 a b))
    (cond ((and (= service #x18) (= len 2) (= a 1) (= b #x12)) (sc-reply-u16 +sc-version+))
          ((and (= service #x18) (= len 2) (= a 1) (= b #x14)) (sc-reply-u16 +sc-nvs-version+))
          ((and (= service #x20) (> len 0) (= a 0)) (sc-console len))
          ((and (= service #x14) (= len 4) (= a #x20)) (sc-nvs-read))
          ((and (= service #x14) (> len 4) (= a #x10)) (sc-nvs-write len))
          ((and (= service #x12) (= len 2) (= a 3) (= b #x10)) (sc-reply-cfg +sc-ref-clk+))
          ((and (= service #x12) (= len 2) (= a 3) (= b 0)) (sc-reply-cfg (ash +sc-clk-mult+ 24)))
          ((and (= service #x12) (= len 2) (= a #x20) (= b #x10)) (sc-reply-cfg-8 +sc-plat-id+))
          ((and (= service #x13) (= len 1) (= a #x10)) (sc-reply-cfg *sc-wake*))
          ((and (= service #x13) (= len 1) (= a #x33))
           (when (= *sc-33-named* 0)
             (setq *sc-33-named* 1)
             (say 1 "ps3: syscon: service 13 request 33 gives 0 (its meaning is not described; our choice)"))
           (sc-reply-cfg 0))
          ((and (= service #x13) (= len 8) (= a #x12))
           (setq *sc-wake* (wrap 32 (page-get *sc-d* 20 4)))
           (sc-status 0))
          (t (sc-name service a b) 0))))

;;; ---- the transport ---------------------------------------------------------------------------------

(defun sc-waiting ()
  "1 while syscon has a packet the Cell has not taken: its send count (+CFF2) is not the Cell's taken count (+DFF6)"
  (if (= (page-get *sc-c* #xFF2 2) (page-get *sc-d* #xFF6 2)) 0 1))

(defun sc-irq ()
  "the Southbridge's source 14: high while +E000's bit 1 enables it and a packet waits"
  (sbpic-input +sc-irq+ (if (and (logbitp 1 *sc-enable*) (= (sc-waiting) 1)) 1 0))
  nil)

(defun sc-send (service tag channel)
  "*SC-OUT* placed in syscon's page as a reply to SERVICE with TAG on CHANNEL, and syscon's send count advanced"
  (declare (type u32 service tag channel))
  (let* ((n *sc-out-n*) (end (+ 16 (pad4 n))))
    (declare (type u32 n end))
    (dotimes (i 16) (setf (aref *sc-c* i) 0))
    (page-put *sc-c* 0 1 service)
    (page-put *sc-c* 1 1 1)
    (page-put *sc-c* 2 2 tag)
    (page-put *sc-c* 6 2 (logior #x8000 (page-sum *sc-c* 0 6)))
    (page-put *sc-c* 8 4 channel)
    (page-put *sc-c* 12 2 n)
    (page-put *sc-c* 14 2 n)
    (loop for i from 16 below end do (setf (aref *sc-c* i) 0))
    (dotimes (i n) (setf (aref *sc-c* (+ 16 i)) (aref *sc-out* i)))
    (page-put *sc-c* end 2 0)
    (page-put *sc-c* (+ end 2) 2 (logand (- #x10000 (page-sum *sc-c* 0 end)) #xFFFF))
    (let ((tc (logand (+ (page-get *sc-c* #xFF2 2) 1) #xFFFF)))
      (page-put *sc-c* #xFF0 4 (logior (ash tc 16) tc))))
  (sc-irq)
  nil)

(defun sc-take ()
  "the Cell rang: its packet checked, taken (counted in +CFF4) and served"
  (let ((tc (page-get *sc-d* #xFF2 2)))
    (declare (type u64 tc))
    (unless (= tc (page-get *sc-c* #xFF6 2))
      (let ((service (page-get *sc-d* 0 1)) (tag (page-get *sc-d* 2 2)) (len (page-get *sc-d* 12 2)))
        (declare (type u64 service tag len))
        (page-put *sc-c* #xFF4 4 (logior (ash tc 16) tc))
        (setq *sc-packets* (+ *sc-packets* 1))
        (when (<= *sc-packets* 32)
          (say 2 "ps3: syscon: packet " (udec *sc-packets*) ": service " (hex service 2) " tag " (hex tag 4) " word 8 " (hex (page-get *sc-d* 8 4) 8) " body "
               (udec len) " bytes, " (hex (page-get *sc-d* 16 4) 8) " " (hex (page-get *sc-d* 20 4) 8) " pc "
               (hex *pc-now* 8)))
        (cond ((or (/= len (page-get *sc-d* 14 2)) (> len +sc-body-max+))
               (say 1 "ps3: syscon: a packet with body lengths " (hex len 4) " and " (hex (page-get *sc-d* 14 2) 4)
                    " is refused"))
              ((/= (page-get *sc-d* 6 2) (logior #x8000 (page-sum *sc-d* 0 6)))
               (say 1 "ps3: syscon: a packet with a bad header sum is refused"))
              ((/= (page-get *sc-d* (+ 18 (pad4 len)) 2)
                   (logand (- #x10000 (page-sum *sc-d* 0 (+ 16 (pad4 len)))) #xFFFF))
               (say 1 "ps3: syscon: a packet with a bad body sum is refused"))
              ((= (sc-serve service len) 1) (sc-send service tag (wrap 32 (page-get *sc-d* 8 4))))))))
  nil)

(defun sc-p (pa)
  "1 when real address PA is syscon's: its two pages and the three words LV0 uses"
  (declare (type u64 pa))
  (if (or (and (>= pa +sc-c+) (< pa (+ +sc-d+ #x1000)))
          (= pa +sc-ie+) (= pa +sc-attn+) (= pa +sc-ring+) (= pa +sc-taken+))
      1 0))

(define-device-access sc :read sc-word :write sc-set-word)

(defun sc-read (pa size)
  (declare (type u64 pa) (type u32 size))
  (cond ((< pa +sc-d+) (page-get *sc-c* (wrap 32 (- pa +sc-c+)) size))
        ((< pa +sc-ie+) (page-get *sc-d* (wrap 32 (- pa +sc-d+)) size))
        (t (sc-word (wrap 32 (- pa +sc-ie+))))))

(defun sc-write (pa size v)
  (declare (type u64 pa v) (type u32 size))
  (cond ((< pa +sc-d+) (page-put *sc-c* (wrap 32 (- pa +sc-c+)) size v))
        ((< pa +sc-ie+)
         (page-put *sc-d* (wrap 32 (- pa +sc-d+)) size v)
         (when (>= (wrap 32 (- pa +sc-d+)) #xFF4) (sc-irq)))          ; the Cell's taken count
        (t (sc-set-word (wrap 32 (- pa +sc-ie+)) (wrap 32 v))))
  nil)

(defun sc-reset ()
  (dotimes (i 4096) (setf (aref *sc-c* i) 0 (aref *sc-d* i) 0))
  (dotimes (i 1280) (setf (aref *sc-nvs* i) (if (< i 1024) #xFF 0)))
  (setf (aref *sc-nvs* +sc-nvs-flash-ext+) 0)
  (setq *sc-named-n* 0 *sc-out-n* 0 *sc-packets* 0 *sc-line* (stage-alloc +sc-line-max+) *sc-line-n* 0 *sc-wake* 0 *sc-33-named* 0)
  (sc-registers-reset)
  nil)
