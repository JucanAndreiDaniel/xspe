;;;; rtl8139.lisp - tests of RTL8139 RX ring BUFE modulo arithmetic and 93C46 EEPROM bit-banging.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.net.rtl8139)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun ee-clock (r di)
  ;; EEM=10b (#x80), CS=1 (#x08), SK=0 then SK=1 (#x04), DI (bit 1)
  (let ((base (logior #x88 (if (/= di 0) #x02 0))))
    (rtl8139-write-part r #x50 1 base)
    (rtl8139-write-part r #x50 1 (logior base #x04))
    (logand (rtl8139-read-part r #x50 1) 1)))

(defun ee-read-word (r addr)
  (rtl8139-write-part r #x50 1 #x80) ; CS=0
  (ee-clock r 1)                     ; start bit
  (ee-clock r 1) (ee-clock r 0)      ; READ opcode 10b
  (dotimes (i 6)
    (ee-clock r (ldb (byte 1 (- 5 i)) addr)))
  (let ((word 0))
    (dotimes (i 16)
      (setq word (logior (ash word 1) (ee-clock r 0))))
    (rtl8139-write-part r #x50 1 #x80)
    word))

(defun run-rtl8139-tests ()
  (host-wmem-reserve 36)
  (let ((r (make-rtl8139))
        (pkt (make-array 4096 :element-type 'u8 :initial-element 0)))
    (rtl8139-set-mac r #x52 #x54 #x00 #x12 #x34 #x56)
    (rtl8139-reset r)
    ;; ---- 1. 93C46 serial EEPROM bit-bang read (not shifted left by 1) ----
    (check "RTL8139 93C46 words 0,1,2,7,8,9"
           (list (ee-read-word r 0) (ee-read-word r 1) (ee-read-word r 2)
                 (ee-read-word r 7) (ee-read-word r 8) (ee-read-word r 9))
           '(#x8129 #x10EC #x8139 #x5452 #x1200 #x5634))
    ;; ---- 2. RX ring BUFE modulo ring-size across wrap boundary ----
    ;; 8 KiB ring (RCR RBLEN=00), accept broadcast (AB=bit 3), RBSTART=0x10000
    (rtl8139-write r #x30 #x10000 #xFFFFFFFF)
    (rtl8139-write r #x44 #x00000008 #xFFFFFFFF)
    (rtl8139-write-part r #x37 1 #x08) ; CR.RE = 1
    (dotimes (i 6) (setf (aref pkt i) #xFF))
    (check "BUFE starts 1 when ring empty" (logand (rtl8139-read-part r #x37 1) 1) 1)
    ;; Receive 1024-byte frames: each consumes 4 + 1024 + 4 = 1032 -> aligned 1032?
    ;; Use 1016-byte payload: 4(hdr) + 1016 + 4(fcs) = 1024 bytes exact, so 8 frames wrap CBR to 0!
    (dotimes (k 8)
      (check "receive frame" (rtl8139-receive r pkt 1016) 1)
      (check "BUFE=0 while frame unread" (logand (rtl8139-read-part r #x37 1) 1) 0)
      (let* ((cbr (rtl8139-read-part r #x3A 2))
             ;; Advance CAPR to (next_pos - 16) mod 8192; on the 8th frame cbr=0 and capr=8176 (#x1FF0)
             (capr (if (= cbr 0) (- 8192 16) (- cbr 16))))
        (rtl8139-write-part r #x38 2 capr)
        (check "BUFE=1 after consuming frame (including wrap capr=8176 cbr=0)"
               (logand (rtl8139-read-part r #x37 1) 1) 1)))))

(run-rtl8139-tests)
