;;;; smbus.lisp - tests of PIIX4 SMBus block write byte-count and block read count vs payload.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.bus.smbus)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun run-smbus-tests ()
  (let ((s (make-smbus)))
    (smbus-reset s)
    (let ((slave (i2c-attach (smbus-bus s) #x50 +i2c-generic+)))
      (check "attach generic I2C slave at 0x50" slave 0)
      ;; ---- 1. SMBus Block Write of 4 bytes (#x11 #x22 #x33 #x44) at command #x10 ----
      (smbus-read s #x02)               ; reset block buffer index
      (smbus-write s #x07 #x11)
      (smbus-write s #x07 #x22)
      (smbus-write s #x07 #x33)
      (smbus-write s #x07 #x44)
      (smbus-write s #x03 #x10)         ; HST_CMD = 0x10
      (smbus-write s #x04 (ash #x50 1)) ; XMIT_SLVA: addr 0x50, write (0)
      (smbus-write s #x05 4)            ; HST_D0 = byte count 4
      (smbus-write s #x02 (logior #x40 (ash +smb-cmd-block+ 2))) ; START | BLOCK
      (check "SMBus block write completes with INTR"
             (logand (smbus-read s #x00) +smb-sts-intr+) +smb-sts-intr+)
      ;; Wire sent: cmd 0x10, byte-count 4 -> reg 0x10, payload -> regs 0x11..0x14
      (check "SMBus block write sent byte count then payload"
             (list (i2c-reg8 (smbus-bus s) slave #x10)
                   (i2c-reg8 (smbus-bus s) slave #x11)
                   (i2c-reg8 (smbus-bus s) slave #x12)
                   (i2c-reg8 (smbus-bus s) slave #x13)
                   (i2c-reg8 (smbus-bus s) slave #x14))
             '(4 #x11 #x22 #x33 #x44))

      ;; ---- 2. SMBus Block Read at command #x10 with stale HST_D0=99 ----
      (smbus-write s #x00 #xFF)         ; W1C status
      (smbus-write s #x03 #x10)         ; HST_CMD = 0x10
      (smbus-write s #x04 (logior (ash #x50 1) 1)) ; addr 0x50, read (1)
      (smbus-write s #x05 99)           ; stale HST_D0 must be overwritten with slave's count
      (smbus-write s #x02 (logior #x40 (ash +smb-cmd-block+ 2))) ; START | BLOCK
      (check "SMBus block read stores first slave byte (count=4) in HST_D0"
             (smbus-read s #x05) 4)
      (smbus-read s #x02)               ; reset block index
      (check "SMBus block read delivers payload bytes (not count byte)"
             (list (smbus-read s #x07) (smbus-read s #x07)
                   (smbus-read s #x07) (smbus-read s #x07))
             '(#x11 #x22 #x33 #x44)))))

(run-smbus-tests)
