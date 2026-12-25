;;;; smbus.lisp - Intel PIIX4 / ICH SMBus host controller driving dev.bus.i2c.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [PIIX4] (Intel 82371AB PIIX4 Datasheet, Section 7.2) and [SMBUS20]
;;;; (System Management Bus Specification Version 2.0):
;;;;   00h  HST_STS      Host Status (W1C: BYTE_DONE 7, INUSE 6, SMBALERT 5, FAILED 4,
;;;;                     BUS_ERR 3, DEV_ERR 2, INTR 1; RO: HOST_BUSY 0)
;;;;   02h  HST_CNT      Host Control (START 6, LAST_BYTE 5, SMB_CMD 4:2, KILL 1, INTREN 0;
;;;;                     reading HST_CNT resets the internal 32-byte block buffer pointer to 0)
;;;;   03h  HST_CMD      Host Command (register / command byte)
;;;;   04h  XMIT_SLVA    Transmit Slave Address (7-bit addr in 7:1, R/nW in bit 0)
;;;;   05h  HST_D0       Host Data 0 (byte data / word low / block count)
;;;;   06h  HST_D1       Host Data 1 (word high)
;;;;   07h  HOST_BLK_DB  Host Block Data Byte (32-byte FIFO with auto-incrementing index)
;;;;   08h  PEC          Packet Error Check
;;;;   09h  RCV_SLVA     Receive Slave Address
;;;;   0Ah  SLV_DATA_LO  Receive Slave Data 0
;;;;   0Bh  SLV_DATA_HI  Receive Slave Data 1
;;;;   0Ch  AUX_STS      Auxiliary Status (CRC error bit 0)
;;;;   0Dh  AUX_CTL      Auxiliary Control (E32B bit 1, AAC bit 0)
;;;;
;;;; PCI configuration (PIIX4 Function 3, 8086:7113, Class 0C0500h):
;;;;   90h  SMBBA        SMBus I/O Base Address (16-byte/32-byte aligned, bit 0 = 1)
;;;;   D2h  HOSTC        Host Configuration (HST_EN bit 0, SMB_SMI_EN bit 1, I2C_EN bit 2).

(in-package :dev.bus.smbus)

;; HST_STS bits ([PIIX4] 7.2.1)
(defconstant +smb-sts-busy+ #x01)
(defconstant +smb-sts-intr+ #x02)
(defconstant +smb-sts-dev-err+ #x04)
(defconstant +smb-sts-bus-err+ #x08)
(defconstant +smb-sts-failed+ #x10)
(defconstant +smb-sts-alert+ #x20)
(defconstant +smb-sts-inuse+ #x40)
(defconstant +smb-sts-byte-done+ #x80)

;; HST_CNT protocol encodings (bits 4:2)
(defconstant +smb-cmd-quick+ 0)
(defconstant +smb-cmd-byte+ 1)
(defconstant +smb-cmd-byte-data+ 2)
(defconstant +smb-cmd-word-data+ 3)
(defconstant +smb-cmd-proc-call+ 4)
(defconstant +smb-cmd-block+ 5)
(defconstant +smb-cmd-i2c-read+ 6)

(defconstant +smbus-vid+ #x8086)
(defconstant +smbus-did+ #x7113)
(defconstant +rf-smb-cmd+ 0)

(defstruct (smbus (:include dev))
  (bus (make-i2c-bus) :type i2c-bus)
  (cfg (make-pci-cfg) :type pci-cfg)
  ;; Declared SMBus I/O registers
  (hst-sts 0 :type u8)
  (hst-cnt 0 :type u8)
  (hst-cmd 0 :type u8)
  (xmit-slva 0 :type u8)
  (hst-d0 0 :type u8)
  (hst-d1 0 :type u8)
  (pec 0 :type u8)
  (rcv-slva 0 :type u8)
  (slv-data0 0 :type u8)
  (slv-data1 0 :type u8)
  (aux-sts 0 :type u8)
  (aux-ctl 0 :type u8)
  ;; 32-byte block data buffer & pointer
  (blk-buf (make-array 32 :element-type 'u8 :initial-element 0) :type (simple-array u8 (32)))
  (blk-idx 0 :type u32)
  ;; PCI config fields (SMBBA at 90h, HOSTC at D2h)
  (smb-base #x0001 :type u32)
  (hostc 0 :type u8))

(defun smbus-update-irq (s)
  (declare (type smbus s))
  (let ((cause (logand (smbus-hst-sts s) (logior +smb-sts-intr+ +smb-sts-dev-err+ +smb-sts-bus-err+ +smb-sts-failed+))))
    (declare (type u32 cause))
    (setf (dev-irq s) (if (and (logbitp 0 (smbus-hst-cnt s)) (/= cause 0)) 1 0)))
  nil)

(defun smbus-finish (s ok)
  (declare (type smbus s) (type u32 ok))
  (i2c-stop (smbus-bus s))
  (setf (smbus-hst-sts s)
        (logior (logand (smbus-hst-sts s) (logxor #xFF +smb-sts-busy+))
                (if (/= ok 0) +smb-sts-intr+ +smb-sts-dev-err+)))
  (smbus-update-irq s)
  nil)

(defun smbus-exec (s)
  "Execute SMBus protocol selected in HST_CNT[4:2] over DEV.BUS.I2C."
  (declare (type smbus s))
  (let* ((bus (smbus-bus s))
         (proto (ldb (byte 3 2) (smbus-hst-cnt s)))
         (slva (smbus-xmit-slva s))
         (addr (ldb (byte 7 1) slva))
         (is-read (logand slva 1))
         (cmd (smbus-hst-cmd s)))
    (declare (type u32 proto slva addr is-read cmd))
    (cond ((= proto +smb-cmd-quick+)
           (smbus-finish s (i2c-start bus addr is-read)))
          ((= proto +smb-cmd-byte+)
           (if (= (i2c-start bus addr is-read) 0)
               (smbus-finish s 0)
               (progn
                 (if (= is-read 1)
                     (setf (smbus-hst-d0 s) (logand (i2c-get bus) #xFF))
                     (i2c-put bus cmd))
                 (smbus-finish s 1))))
          ((= proto +smb-cmd-byte-data+)
           (if (= (i2c-start bus addr 0) 0)
               (smbus-finish s 0)
               (progn
                 (i2c-put bus cmd)
                 (if (= is-read 1)
                     (if (= (i2c-start bus addr 1) 0)
                         (smbus-finish s 0)
                         (progn
                           (setf (smbus-hst-d0 s) (logand (i2c-get bus) #xFF))
                           (smbus-finish s 1)))
                     (progn
                       (i2c-put bus (smbus-hst-d0 s))
                       (smbus-finish s 1))))))
          ((= proto +smb-cmd-word-data+)
           (if (= (i2c-start bus addr 0) 0)
               (smbus-finish s 0)
               (progn
                 (i2c-put bus cmd)
                 (if (= is-read 1)
                     (if (= (i2c-start bus addr 1) 0)
                         (smbus-finish s 0)
                         (progn
                           (setf (smbus-hst-d0 s) (logand (i2c-get bus) #xFF)
                                 (smbus-hst-d1 s) (logand (i2c-get bus) #xFF))
                           (smbus-finish s 1)))
                     (progn
                       (i2c-put bus (smbus-hst-d0 s))
                       (i2c-put bus (smbus-hst-d1 s))
                       (smbus-finish s 1))))))
          ((= proto +smb-cmd-proc-call+)
           (if (= (i2c-start bus addr 0) 0)
               (smbus-finish s 0)
               (progn
                 (i2c-put bus cmd)
                 (i2c-put bus (smbus-hst-d0 s))
                 (i2c-put bus (smbus-hst-d1 s))
                 (if (= (i2c-start bus addr 1) 0)
                     (smbus-finish s 0)
                     (progn
                       (setf (smbus-hst-d0 s) (logand (i2c-get bus) #xFF)
                             (smbus-hst-d1 s) (logand (i2c-get bus) #xFF))
                       (smbus-finish s 1))))))
          ((= proto +smb-cmd-block+)
           (if (= (i2c-start bus addr 0) 0)
               (smbus-finish s 0)
               (progn
                 (i2c-put bus cmd)
                 (if (= is-read 1)
                     (if (= (i2c-start bus addr 1) 0)
                         (smbus-finish s 0)
                         ;; [SMBUS20] 5.5.7 / [PIIX4] 7.2.2: first byte from slave is byte count -> HST_D0
                         (let* ((raw-cnt (logand (i2c-get bus) #xFF))
                                (cnt (min 32 raw-cnt)))
                           (declare (type u32 raw-cnt cnt))
                           (setf (smbus-hst-d0 s) (logand raw-cnt #xFF))
                           (dotimes (i cnt)
                             (setf (aref (smbus-blk-buf s) i) (logand (i2c-get bus) #xFF)))
                           (setf (smbus-blk-idx s) 0)
                           (smbus-finish s 1)))
                     ;; [SMBUS20] 5.5.7 / [PIIX4] 7.2.2: send byte count before block payload bytes
                     (let ((cnt (min 32 (smbus-hst-d0 s))))
                       (declare (type u32 cnt))
                       (i2c-put bus cnt)
                       (dotimes (i cnt)
                         (i2c-put bus (aref (smbus-blk-buf s) i)))
                       (setf (smbus-blk-idx s) 0)
                       (smbus-finish s 1))))))
          ((= proto +smb-cmd-i2c-read+)
           (if (= (i2c-start bus addr 0) 0)
               (smbus-finish s 0)
               (progn
                 (i2c-put bus (smbus-hst-d1 s))
                 (if (= (i2c-start bus addr 1) 0)
                     (smbus-finish s 0)
                     (let ((cnt (min 32 (max 1 (smbus-hst-d0 s)))))
                       (declare (type u32 cnt))
                       (dotimes (i cnt)
                         (setf (aref (smbus-blk-buf s) i) (logand (i2c-get bus) #xFF)))
                       (setf (smbus-blk-idx s) 0)
                       (smbus-finish s 1))))))
          (t
           (dev-refuse s +rf-smb-cmd+ "smbus: unsupported protocol " (udec proto))
           (smbus-finish s 0))))
  nil)

(defun smbus-cnt-read (s)
  "Reading HST_CNT resets the 32-byte block buffer index to 0 ([PIIX4] 7.2.2)."
  (declare (type smbus s))
  (setf (smbus-blk-idx s) 0)
  (smbus-hst-cnt s))

(defun smbus-cnt-write (s v)
  (declare (type smbus s) (type u8 v))
  (cond ((logbitp 1 v)                                      ; KILL
         (i2c-stop (smbus-bus s))
         (setf (smbus-hst-sts s) (logior (logand (smbus-hst-sts s) (logxor #xFF +smb-sts-busy+)) +smb-sts-failed+))
         (smbus-update-irq s))
        ((logbitp 6 v)                                      ; START
         (setf (smbus-hst-cnt s) (logand v (logxor #xFF #x40))) ; START is self-clearing
         (smbus-exec s))
        (t (smbus-update-irq s)))
  nil)

(defun smbus-blk-read (s)
  (declare (type smbus s))
  (let* ((idx (logand (smbus-blk-idx s) 31))
         (b (aref (smbus-blk-buf s) idx)))
    (declare (type u32 idx) (type u8 b))
    (setf (smbus-blk-idx s) (logand (+ idx 1) 31))
    b))

(defun smbus-blk-write (s v)
  (declare (type smbus s) (type u8 v))
  (let ((idx (logand (smbus-blk-idx s) 31)))
    (declare (type u32 idx))
    (setf (aref (smbus-blk-buf s) idx) v
          (smbus-blk-idx s) (logand (+ idx 1) 31)))
  nil)

(defdevice smbus-io :size 32 :width 8 :state (smbus s :declared t) :rest 0)

(defdevreg smbus-io hst-sts   #x00
  :fields ((busy 0 1 :ro) (intr 1 1 :w1c) (dev-err 2 1 :w1c) (bus-err 3 1 :w1c)
           (failed 4 1 :w1c) (alert 5 1 :w1c) (inuse 6 1 :w1c) (byte-done 7 1 :w1c))
  :write ((smbus-update-irq s)))
(defdevreg smbus-io hst-cnt   #x02 :keep #x3F :read (smbus-cnt-read s) :read-acts t
  :write ((smbus-cnt-write s written)))
(defdevreg smbus-io hst-cmd   #x03)
(defdevreg smbus-io xmit-slva #x04)
(defdevreg smbus-io hst-d0    #x05)
(defdevreg smbus-io hst-d1    #x06)
(defdevreg smbus-io blk-db    #x07 :keep 0 :read (smbus-blk-read s) :read-acts t
  :write ((smbus-blk-write s v)))
(defdevreg smbus-io pec       #x08)
(defdevreg smbus-io rcv-slva  #x09)
(defdevreg smbus-io slv-data0 #x0A)
(defdevreg smbus-io slv-data1 #x0B)
(defdevreg smbus-io aux-sts   #x0C :fields ((crce 0 1 :w1c)))
(defdevreg smbus-io aux-ctl   #x0D :keep #x03)

(define-device-access smbus-io :read smbus-read :write smbus-write :reset smbus-io-registers-reset)

(defun smbus-io-base (s)
  (declare (type smbus s))
  (logand (smbus-smb-base s) #xFFE0))

(defun smbus-enabled-p (s)
  (declare (type smbus s))
  (and (pci-cfg-io-p (smbus-cfg s)) (logbitp 0 (smbus-hostc s))))

(defun smbus-pci-read (s off)
  (declare (type smbus s) (type u32 off))
  (cond ((= (logand off #xFC) #x90) (smbus-smb-base s))
        ((= (logand off #xFC) #xD0) (ash (smbus-hostc s) 16))
        (t (pci-cfg-read (smbus-cfg s) off))))

(defun smbus-pci-write (s off v mask)
  (declare (type smbus s) (type u32 off v mask))
  (let ((w (logand off #xFC)))
    (declare (type u32 w))
    (cond ((= w #x90)
           (let ((merged (dev-merge (smbus-smb-base s) v mask)))
             (declare (type u32 merged))
             (setf (smbus-smb-base s) (logior (logand merged #xFFE0) 1))))
          ((= w #xD0)
           (when (/= (logand mask #x00FF0000) 0)
             (setf (smbus-hostc s) (logand (ldb (byte 8 16) v) #x07))))
          (t (pci-cfg-write (smbus-cfg s) off v mask))))
  nil)

(defun smbus-reset (s)
  (declare (type smbus s))
  (dev-reset s)
  (smbus-io-registers-reset s)
  (setf (smbus-blk-idx s) 0 (smbus-smb-base s) #x0001 (smbus-hostc s) 0)
  (dotimes (i 32) (setf (aref (smbus-blk-buf s) i) 0))
  (pci-cfg-init (smbus-cfg s) +smbus-vid+ +smbus-did+ #x03 #x0C0500 #x0001)
  (pci-cfg-pin (smbus-cfg s) 1)
  nil)
