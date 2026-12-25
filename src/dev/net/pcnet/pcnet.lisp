;;;; pcnet.lisp - AMD Am79C970A PCnet-PCI II Ethernet controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; AMD Am79C970A PCnet-PCI II Single-Chip Full-Duplex Ethernet Controller for
;;;; PCI Local Bus Technical Manual, Publication #19436, Rev. E ([AMD-PCNET]),
;;;; Sections 4 (I/O Resources, WIO/DWIO), 5 (CSR/BCR Registers), and 6
;;;; (Initialization Block and Descriptor Rings).
;;;;
;;;; 32-byte I/O BAR0:
;;;;   00h..0Fh  APROM (MAC address, checksum, 57h 57h)
;;;;   WIO mode (16-bit, default after reset):
;;;;     10h RDP, 12h RAP, 14h RST, 16h BDP
;;;;   DWIO mode (32-bit, entered on first 32-bit write to 10h):
;;;;     10h RDP, 14h RAP, 18h RST, 1Ch BDP
;;;;
;;;; Supports both 16-bit LANCE (SSIZE32=0) and 32-bit PCnet-PCI (SSIZE32=1,
;;;; SWSTYLE 2 and 3) initialization blocks and TX/RX descriptor rings, automatic
;;;; transmit padding (CSR4.APAD_XMT), internal loopback (CSR15.LOOP), and
;;;; 64-bit multicast hash filtering (CSR8..11 LADRF).
;;;;
;;;; Not described yet: MII PHY management via BCR32..34, Magic Packet wake-up,
;;;; and chained receive scatter across more than 64 descriptors.

(in-package :dev.net.pcnet)

(defconstant +pcnet-max-pkt+ 4096)
(defconstant +pcnet-desc-budget+ 512)

;; CSR0 bits ([AMD-PCNET] 5.2.1)
(defconstant +csr0-init+ #x0001)
(defconstant +csr0-strt+ #x0002)
(defconstant +csr0-stop+ #x0004)
(defconstant +csr0-tdmd+ #x0008)
(defconstant +csr0-txon+ #x0010)
(defconstant +csr0-rxon+ #x0020)
(defconstant +csr0-iena+ #x0040)
(defconstant +csr0-intr+ #x0080)
(defconstant +csr0-idon+ #x0100)
(defconstant +csr0-tint+ #x0200)
(defconstant +csr0-rint+ #x0400)
(defconstant +csr0-merr+ #x0800)
(defconstant +csr0-miss+ #x1000)
(defconstant +csr0-cerr+ #x2000)
(defconstant +csr0-babl+ #x4000)
(defconstant +csr0-err+  #x8000)

(defstruct (pcnet (:include dev))
  (dwio 0 :type u32)                      ; 0=16-bit WIO, 1=32-bit DWIO
  (rap 0 :type u32)                       ; Register Address Port (0..127)
  (csr (make-array 128 :element-type 'u16 :initial-element 0) :type (simple-array u16 (128)))
  (bcr (make-array 64 :element-type 'u16 :initial-element 0) :type (simple-array u16 (64)))
  (aprom (make-array 16 :element-type 'u8 :initial-element 0) :type (simple-array u8 (16)))
  (mac (make-array 6 :element-type 'u8 :initial-element 0) :type (simple-array u8 (6)))
  ;; Active ring tracking
  (rdra 0 :type u32)
  (tdra 0 :type u32)
  (rlen 0 :type u32)
  (tlen 0 :type u32)
  (rx-idx 0 :type u32)
  (tx-idx 0 :type u32)
  ;; TX assembly & counters
  (tx-buf (make-array 4096 :element-type 'u8 :initial-element 0) :type (simple-array u8 (4096)))
  (tx-len 0 :type u32)
  (tx-frames 0 :type u64)
  (rx-frames 0 :type u64))

;;; ---- Machine / test hooks -------------------------------------------------------------------

(declaim (notinline pcnet-dma-read8 pcnet-dma-write8 pcnet-tx-hook))

(defun pcnet-dma-read8 (p pa)
  (declare (type pcnet p) (type u64 pa) (ignore p))
  (dev-dma-read8 pa))

(defun pcnet-dma-write8 (p pa v)
  (declare (type pcnet p) (type u64 pa) (type u32 v) (ignore p))
  (dev-dma-write8 pa (logand v #xFF))
  nil)

(defun pcnet-tx-hook (p len)
  "Called when a TX frame of LEN bytes is ready in (pcnet-tx-buf p)."
  (declare (type pcnet p) (type u32 len) (ignore p len))
  nil)

(defun dma-rd16 (p pa)
  (declare (type pcnet p) (type u64 pa))
  (logior (pcnet-dma-read8 p pa) (ash (pcnet-dma-read8 p (+ pa 1)) 8)))

(defun dma-rd32 (p pa)
  (declare (type pcnet p) (type u64 pa))
  (logior (dma-rd16 p pa) (ash (dma-rd16 p (+ pa 2)) 16)))

(defun dma-wr16 (p pa v)
  (declare (type pcnet p) (type u64 pa) (type u32 v))
  (pcnet-dma-write8 p pa (logand v #xFF))
  (pcnet-dma-write8 p (+ pa 1) (logand (ash v -8) #xFF))
  nil)

(defun dma-wr32 (p pa v)
  (declare (type pcnet p) (type u64 pa) (type u32 v))
  (dma-wr16 p pa v)
  (dma-wr16 p (+ pa 2) (ash v -16))
  nil)

;;; ---- Helpers & Interrupts -------------------------------------------------------------------

(defun pcnet-ssize32-p (p)
  "T when 32-bit software structures are selected via BCR20.SSIZE32 (bit 8)."
  (declare (type pcnet p))
  (logbitp 8 (aref (pcnet-bcr p) 20)))

(defun pcnet-swstyle (p)
  (declare (type pcnet p))
  (logand (aref (pcnet-bcr p) 20) #xFF))

(defun pcnet-irq-update (p)
  "Recompute CSR0.ERR, CSR0.INTR, and DEV-IRQ from CSR0 and CSR3 masks ([AMD-PCNET] 5.2.1)."
  (declare (type pcnet p))
  (let* ((c0 (aref (pcnet-csr p) 0))
         (c3 (aref (pcnet-csr p) 3))
         (err (if (/= (logand c0 (logior +csr0-babl+ +csr0-cerr+ +csr0-miss+ +csr0-merr+)) 0)
                  +csr0-err+ 0))
         (unmasked (logior (if (and (logbitp 8 c0) (not (logbitp 8 c3))) 1 0)
                           (if (and (logbitp 9 c0) (not (logbitp 9 c3))) 1 0)
                           (if (and (logbitp 10 c0) (not (logbitp 10 c3))) 1 0)
                           (if (and (logbitp 11 c0) (not (logbitp 11 c3))) 1 0)
                           (if (and (logbitp 12 c0) (not (logbitp 12 c3))) 1 0)
                           (if (and (logbitp 14 c0) (not (logbitp 14 c3))) 1 0)))
         (intr (if (/= unmasked 0) +csr0-intr+ 0))
         (nc0 (logior (logand c0 #x7F7F) err intr)))
    (declare (type u32 c0 c3 err unmasked intr nc0))
    (setf (aref (pcnet-csr p) 0) (logand nc0 #xFFFF)
          (dev-irq p) (if (and (/= intr 0) (logbitp 6 nc0)) 1 0)))
  nil)

(defun pcnet-line (p)
  (declare (type pcnet p))
  (dev-irq p))

(defun pcnet-mcast-hash (buf)
  "AMD LANCE/PCnet 6-bit multicast hash: top 6 bits of IEEE CRC-32 over destination MAC."
  (declare (type (simple-array u8 (4096)) buf))
  (let ((crc #xFFFFFFFF))
    (declare (type u32 crc))
    (dotimes (i 6)
      (setq crc (logxor crc (aref buf i)))
      (dotimes (b 8)
        (if (logbitp 0 crc)
            (setq crc (logxor (ash crc -1) #xEDB88320))
            (setq crc (ash crc -1)))))
    (ldb (byte 6 26) crc)))

;;; ---- Initialization Block ([AMD-PCNET] 6.1) -------------------------------------------------

(defun pcnet-init-block (p)
  "Read 16-bit LANCE (24B) or 32-bit PCnet-PCI (28B) init block at IADR (CSR2:CSR1)."
  (declare (type pcnet p))
  (let* ((csr (pcnet-csr p))
         (iadr (logior (aref csr 1) (ash (aref csr 2) 16))))
    (declare (type (simple-array u16 (128)) csr) (type u64 iadr))
    (if (pcnet-ssize32-p p)
        ;; 32-bit Init Block ([AMD-PCNET] Table 6-2)
        (let* ((w0 (dma-rd32 p iadr))
               (mode (logand w0 #xFFFF))
               (rlen-enc (ldb (byte 4 20) w0))
               (tlen-enc (ldb (byte 4 28) w0))
               (rlen (ash 1 (min rlen-enc 9)))
               (tlen (ash 1 (min tlen-enc 9)))
               (rdra (dma-rd32 p (+ iadr 20)))
               (tdra (dma-rd32 p (+ iadr 24))))
          (declare (type u32 w0 mode rlen-enc tlen-enc rlen tlen rdra tdra))
          (setf (aref csr 15) (logand mode #xFFFF)
                (aref csr 12) (logand (dma-rd16 p (+ iadr 4)) #xFFFF)
                (aref csr 13) (logand (dma-rd16 p (+ iadr 6)) #xFFFF)
                (aref csr 14) (logand (dma-rd16 p (+ iadr 8)) #xFFFF)
                (aref csr 8)  (logand (dma-rd16 p (+ iadr 12)) #xFFFF)
                (aref csr 9)  (logand (dma-rd16 p (+ iadr 14)) #xFFFF)
                (aref csr 10) (logand (dma-rd16 p (+ iadr 16)) #xFFFF)
                (aref csr 11) (logand (dma-rd16 p (+ iadr 18)) #xFFFF)
                (aref csr 24) (logand rdra #xFFFF) (aref csr 25) (ldb (byte 16 16) rdra)
                (aref csr 30) (logand tdra #xFFFF) (aref csr 31) (ldb (byte 16 16) tdra)
                (aref csr 76) (logand (- 65536 rlen) #xFFFF)
                (aref csr 78) (logand (- 65536 tlen) #xFFFF)
                (pcnet-rdra p) (logand rdra #xFFFFFFFC)
                (pcnet-tdra p) (logand tdra #xFFFFFFFC)
                (pcnet-rlen p) rlen
                (pcnet-tlen p) tlen))
        ;; 16-bit LANCE Init Block ([AMD-PCNET] Table 6-1)
        (let* ((mode (dma-rd16 p iadr))
               (rdra-lo (dma-rd16 p (+ iadr 16)))
               (rdra-hi (dma-rd16 p (+ iadr 18)))
               (tdra-lo (dma-rd16 p (+ iadr 20)))
               (tdra-hi (dma-rd16 p (+ iadr 22)))
               (rlen (ash 1 (ldb (byte 3 13) rdra-hi)))
               (tlen (ash 1 (ldb (byte 3 13) tdra-hi)))
               (rdra (logior rdra-lo (ash (logand rdra-hi #xFF) 16)))
               (tdra (logior tdra-lo (ash (logand tdra-hi #xFF) 16))))
          (declare (type u32 mode rdra-lo rdra-hi tdra-lo tdra-hi rlen tlen rdra tdra))
          (setf (aref csr 15) (logand mode #xFFFF)
                (aref csr 12) (logand (dma-rd16 p (+ iadr 2)) #xFFFF)
                (aref csr 13) (logand (dma-rd16 p (+ iadr 4)) #xFFFF)
                (aref csr 14) (logand (dma-rd16 p (+ iadr 6)) #xFFFF)
                (aref csr 8)  (logand (dma-rd16 p (+ iadr 8)) #xFFFF)
                (aref csr 9)  (logand (dma-rd16 p (+ iadr 10)) #xFFFF)
                (aref csr 10) (logand (dma-rd16 p (+ iadr 12)) #xFFFF)
                (aref csr 11) (logand (dma-rd16 p (+ iadr 14)) #xFFFF)
                (aref csr 24) (logand rdra #xFFFF) (aref csr 25) (ldb (byte 16 16) rdra)
                (aref csr 30) (logand tdra #xFFFF) (aref csr 31) (ldb (byte 16 16) tdra)
                (aref csr 76) (logand (- 65536 rlen) #xFFFF)
                (aref csr 78) (logand (- 65536 tlen) #xFFFF)
                (pcnet-rdra p) (logand rdra #xFFFFFFF8)
                (pcnet-tdra p) (logand tdra #xFFFFFFF8)
                (pcnet-rlen p) rlen
                (pcnet-tlen p) tlen)))
    (setf (pcnet-rx-idx p) 0 (pcnet-tx-idx p) 0 (pcnet-tx-len p) 0
          (aref csr 0) (logand (logior (aref csr 0) +csr0-idon+) (lognot +csr0-stop+)))
    (pcnet-irq-update p))
  nil)

;;; ---- Receive Path ([AMD-PCNET] 6.2.1) -------------------------------------------------------

(defun pcnet-rx-accept-p (p buf len)
  (declare (type pcnet p) (type (simple-array u8 (4096)) buf) (type u32 len))
  (when (< len 6) (return-from pcnet-rx-accept-p nil))
  (let ((mode (aref (pcnet-csr p) 15)))
    (declare (type u32 mode))
    (when (logbitp 15 mode) (return-from pcnet-rx-accept-p t)) ; PROM
    ;; Broadcast
    (when (and (= (aref buf 0) #xFF) (= (aref buf 1) #xFF) (= (aref buf 2) #xFF)
               (= (aref buf 3) #xFF) (= (aref buf 4) #xFF) (= (aref buf 5) #xFF))
      (return-from pcnet-rx-accept-p (not (logbitp 14 mode)))) ; DRBA
    ;; Multicast via LADRF (CSR8..11)
    (when (logbitp 0 (aref buf 0))
      (let* ((h (pcnet-mcast-hash buf))
             (reg (aref (pcnet-csr p) (+ 8 (ash h -4)))))
        (declare (type u32 h reg))
        (return-from pcnet-rx-accept-p (logbitp (logand h 15) reg))))
    ;; Unicast match against PADR (CSR12..14)
    (let ((w0 (logior (aref buf 0) (ash (aref buf 1) 8)))
          (w1 (logior (aref buf 2) (ash (aref buf 3) 8)))
          (w2 (logior (aref buf 4) (ash (aref buf 5) 8))))
      (declare (type u32 w0 w1 w2))
      (and (= w0 (aref (pcnet-csr p) 12))
           (= w1 (aref (pcnet-csr p) 13))
           (= w2 (aref (pcnet-csr p) 14))))))

(defun pcnet-receive (p buf len)
  "Deliver Ethernet frame BUF[0..LEN) into PCnet RX descriptor ring -> 1 accepted, 0 dropped."
  (declare (type pcnet p) (type (simple-array u8 (4096)) buf) (type u32 len))
  (let ((c0 (aref (pcnet-csr p) 0)) (rlen (pcnet-rlen p)))
    (declare (type u32 c0 rlen))
    (when (or (not (logbitp 5 c0)) (= rlen 0) (= len 0) (> len (- +pcnet-max-pkt+ 4)))
      (return-from pcnet-receive 0))
    (unless (pcnet-rx-accept-p p buf len) (return-from pcnet-receive 0))
    (let* ((s32 (pcnet-ssize32-p p))
           (sw3 (= (pcnet-swstyle p) 3))
           (dsize (if s32 16 8))
           (total (+ (max len 60) 4))     ; frame + 4-byte FCS
           (sent 0)
           (first-p t)
           (idx (pcnet-rx-idx p)))
      (declare (type u32 dsize total sent idx))
      (loop while (< sent total) do
        (let ((dpa (+ (pcnet-rdra p) (* dsize idx))))
          (declare (type u64 dpa))
          (if s32
              (let* ((w0 (dma-rd32 p dpa))
                     (w1 (dma-rd32 p (+ dpa 4)))
                     (w2 (dma-rd32 p (+ dpa 8)))
                     (status (if sw3 w1 w1))
                     (baddr (if sw3 w2 w0))
                     (bcnt-raw (logand (if sw3 w1 w1) #xFFF))
                     (bsize (logand (- 4096 bcnt-raw) #xFFF)))
                (declare (type u32 w0 w1 w2 status baddr bcnt-raw bsize))
                (when (= bsize 0) (setq bsize 4096))
                (unless (logbitp 31 status) ; OWN bit (bit 31 of RMD1)
                  (setf (aref (pcnet-csr p) 0) (logior (aref (pcnet-csr p) 0) +csr0-miss+))
                  (pcnet-irq-update p)
                  (return-from pcnet-receive 0))
                (let* ((chunk (min bsize (- total sent)))
                       (last-p (= (+ sent chunk) total))
                       (new-st (logior (logand status #x0FFFFFFF)
                                       (if first-p #x02000000 0)  ; STP
                                       (if last-p #x01000000 0)))) ; ENP
                  (declare (type u32 chunk new-st))
                  (dotimes (i chunk)
                    (let ((pos (+ sent i)))
                      (declare (type u32 pos))
                      (pcnet-dma-write8 p (+ baddr i) (if (< pos len) (aref buf pos) 0))))
                  (if sw3
                      (progn (dma-wr32 p dpa (if last-p (logand total #xFFF) 0))
                             (dma-wr32 p (+ dpa 4) new-st))
                      (progn (dma-wr32 p (+ dpa 8) (if last-p (logand total #xFFF) 0))
                             (dma-wr32 p (+ dpa 4) new-st)))
                  (setq sent (+ sent chunk) first-p nil idx (+ idx 1))
                  (when (>= idx rlen) (setq idx 0))))
              ;; 16-bit LANCE RX descriptor (8 bytes: RMD0..RMD3)
              (let* ((rmd0 (dma-rd16 p dpa))
                     (rmd1 (dma-rd16 p (+ dpa 2)))
                     (rmd2 (dma-rd16 p (+ dpa 4)))
                     (baddr (logior rmd0 (ash (logand rmd1 #xFF) 16)))
                     (bsize (logand (- 4096 (logand rmd2 #xFFF)) #xFFF)))
                (declare (type u32 rmd0 rmd1 rmd2 baddr bsize))
                (when (= bsize 0) (setq bsize 4096))
                (unless (logbitp 15 rmd1) ; OWN bit
                  (setf (aref (pcnet-csr p) 0) (logior (aref (pcnet-csr p) 0) +csr0-miss+))
                  (pcnet-irq-update p)
                  (return-from pcnet-receive 0))
                (let* ((chunk (min bsize (- total sent)))
                       (last-p (= (+ sent chunk) total))
                       (new-rmd1 (logior (logand rmd1 #x0FFF)
                                         (if first-p #x0200 0)
                                         (if last-p #x0100 0))))
                  (declare (type u32 chunk new-rmd1))
                  (dotimes (i chunk)
                    (let ((pos (+ sent i)))
                      (declare (type u32 pos))
                      (pcnet-dma-write8 p (+ baddr i) (if (< pos len) (aref buf pos) 0))))
                  (dma-wr16 p (+ dpa 6) (if last-p (logand total #xFFF) 0))
                  (dma-wr16 p (+ dpa 2) new-rmd1)
                  (setq sent (+ sent chunk) first-p nil idx (+ idx 1))
                  (when (>= idx rlen) (setq idx 0)))))))
      (setf (pcnet-rx-idx p) idx
            (pcnet-rx-frames p) (+ (pcnet-rx-frames p) 1)
            (aref (pcnet-csr p) 0) (logior (aref (pcnet-csr p) 0) +csr0-rint+))
      (pcnet-irq-update p)
      1)))

;;; ---- Transmit Path ([AMD-PCNET] 6.2.2) ------------------------------------------------------

(defun pcnet-finish-tx (p)
  (declare (type pcnet p))
  (let ((len (pcnet-tx-len p)) (buf (pcnet-tx-buf p)))
    (declare (type u32 len) (type (simple-array u8 (4096)) buf))
    (when (> len 0)
      (when (and (logbitp 11 (aref (pcnet-csr p) 4)) (< len 60)) ; CSR4.APAD_XMT
        (loop while (< len 60) do
          (setf (aref buf len) 0)
          (setq len (+ len 1))))
      (setf (pcnet-tx-frames p) (+ (pcnet-tx-frames p) 1))
      (pcnet-tx-hook p len)
      (when (logbitp 2 (aref (pcnet-csr p) 15)) ; CSR15.LOOP
        (pcnet-receive p buf len))))
  (setf (pcnet-tx-len p) 0)
  nil)

(defun pcnet-poll-tx (p)
  "Walk TX descriptor ring while descriptors are owned by PCnet (OWN=1)."
  (declare (type pcnet p))
  (let ((c0 (aref (pcnet-csr p) 0)) (tlen (pcnet-tlen p)))
    (declare (type u32 c0 tlen))
    (when (or (not (logbitp 4 c0)) (= tlen 0)) (return-from pcnet-poll-tx nil))
    (let* ((s32 (pcnet-ssize32-p p))
           (sw3 (= (pcnet-swstyle p) 3))
           (dsize (if s32 16 8))
           (idx (pcnet-tx-idx p))
           (sent-any 0)
           (steps 0)
           (go-on 1))
      (declare (type u32 dsize idx sent-any steps go-on))
      (loop while (and (= go-on 1) (< steps +pcnet-desc-budget+)) do
        (let ((dpa (+ (pcnet-tdra p) (* dsize idx))))
          (declare (type u64 dpa))
          (if s32
              (let* ((w0 (dma-rd32 p dpa))
                     (w1 (dma-rd32 p (+ dpa 4)))
                     (w2 (dma-rd32 p (+ dpa 8)))
                     (baddr (if sw3 w2 w0))
                     (bsize (logand (- 4096 (logand w1 #xFFF)) #xFFF)))
                (declare (type u32 w0 w1 w2 baddr bsize))
                (if (not (logbitp 31 w1))
                    (setq go-on 0)
                    (progn
                      (when (= bsize 0) (setq bsize 4096))
                      (when (logbitp 25 w1) (setf (pcnet-tx-len p) 0)) ; STP
                      (dotimes (i bsize)
                        (when (< (pcnet-tx-len p) +pcnet-max-pkt+)
                          (setf (aref (pcnet-tx-buf p) (pcnet-tx-len p)) (pcnet-dma-read8 p (+ baddr i))
                                (pcnet-tx-len p) (+ (pcnet-tx-len p) 1))))
                      (dma-wr32 p (+ dpa 4) (logand w1 #x7FFFFFFF)) ; Clear OWN
                      (when (logbitp 24 w1) ; ENP
                        (pcnet-finish-tx p)
                        (setq sent-any 1))
                      (setq idx (+ idx 1) steps (+ steps 1))
                      (when (>= idx tlen) (setq idx 0)))))
              ;; 16-bit LANCE TX descriptor
              (let* ((tmd0 (dma-rd16 p dpa))
                     (tmd1 (dma-rd16 p (+ dpa 2)))
                     (tmd2 (dma-rd16 p (+ dpa 4)))
                     (baddr (logior tmd0 (ash (logand tmd1 #xFF) 16)))
                     (bsize (logand (- 4096 (logand tmd2 #xFFF)) #xFFF)))
                (declare (type u32 tmd0 tmd1 tmd2 baddr bsize))
                (if (not (logbitp 15 tmd1))
                    (setq go-on 0)
                    (progn
                      (when (= bsize 0) (setq bsize 4096))
                      (when (logbitp 9 tmd1) (setf (pcnet-tx-len p) 0)) ; STP
                      (dotimes (i bsize)
                        (when (< (pcnet-tx-len p) +pcnet-max-pkt+)
                          (setf (aref (pcnet-tx-buf p) (pcnet-tx-len p)) (pcnet-dma-read8 p (+ baddr i))
                                (pcnet-tx-len p) (+ (pcnet-tx-len p) 1))))
                      (dma-wr16 p (+ dpa 2) (logand tmd1 #x7FFF)) ; Clear OWN
                      (when (logbitp 8 tmd1) ; ENP
                        (pcnet-finish-tx p)
                        (setq sent-any 1))
                      (setq idx (+ idx 1) steps (+ steps 1))
                      (when (>= idx tlen) (setq idx 0))))))))
      (setf (pcnet-tx-idx p) idx
            (aref (pcnet-csr p) 0) (logand (aref (pcnet-csr p) 0) (lognot +csr0-tdmd+)))
      (when (= sent-any 1)
        (setf (aref (pcnet-csr p) 0) (logior (aref (pcnet-csr p) 0) +csr0-tint+)))
      (pcnet-irq-update p)))
  nil)

;;; ---- CSR0..124 & BCR0..32 Access ([AMD-PCNET] Section 5) ------------------------------------

(defun pcnet-csr-read (p idx)
  (declare (type pcnet p) (type u32 idx))
  (let ((i (logand idx #x7F)))
    (declare (type u32 i))
    (case i
      (58 (aref (pcnet-bcr p) 20))        ; CSR58 aliases BCR20 (SWSTYLE)
      (88 #x1003)                         ; Chip ID Low (Am79C970A: 0x02621003)
      (89 #x0262)                         ; Chip ID High (Am79C970A: 0x02621003)
      (t (aref (pcnet-csr p) i)))))

(defun pcnet-csr-write (p idx val)
  (declare (type pcnet p) (type u32 idx val))
  (let ((i (logand idx #x7F)) (v (logand val #xFFFF)))
    (declare (type u32 i v))
    (case i
      (0
       (let ((c0 (aref (pcnet-csr p) 0)))
         (declare (type u32 c0))
         ;; W1C bits: IDON (8), TINT (9), RINT (10), MERR (11), MISS (12), CERR (13), BABL (14)
         (setq c0 (logand c0 (lognot (logand v #x7F00))))
         ;; IENA (bit 6) is RW
         (setq c0 (logior (logand c0 (lognot +csr0-iena+)) (logand v +csr0-iena+)))
         (cond
           ((logbitp 2 v)                 ; STOP
            (setq c0 (logior (logand c0 #x7F00) +csr0-stop+))
            (setf (aref (pcnet-csr p) 0) (logand c0 #xFFFF)))
           (t
            (setf (aref (pcnet-csr p) 0) (logand c0 #xFFFF))
            (when (logbitp 0 v) (pcnet-init-block p)) ; INIT
            (when (logbitp 1 v)           ; STRT
              (let ((mode (aref (pcnet-csr p) 15)))
                (declare (type u32 mode))
                (setf (aref (pcnet-csr p) 0)
                      (logior (logand (aref (pcnet-csr p) 0) (lognot +csr0-stop+))
                              +csr0-strt+
                              (if (not (logbitp 1 mode)) +csr0-txon+ 0)
                              (if (not (logbitp 0 mode)) +csr0-rxon+ 0)))))
            (when (logbitp 3 v) (pcnet-poll-tx p)))) ; TDMD
         (pcnet-irq-update p)))
      (3 (setf (aref (pcnet-csr p) 3) (logand v #x7F7F)) (pcnet-irq-update p))
      (58 (pcnet-bcr-write p 20 v))
      ((88 89) nil)
      (t (setf (aref (pcnet-csr p) i) v))))
  nil)

(defun pcnet-bcr-read (p idx)
  (declare (type pcnet p) (type u32 idx))
  (let ((i (logand idx #x3F)))
    (declare (type u32 i))
    (case i
      (18 (logior (logand (aref (pcnet-bcr p) 18) #xFF7F) (if (= (pcnet-dwio p) 1) #x80 0)))
      (t (aref (pcnet-bcr p) i)))))

(defun pcnet-bcr-write (p idx val)
  (declare (type pcnet p) (type u32 idx val))
  (let ((i (logand idx #x3F)) (v (logand val #xFFFF)))
    (declare (type u32 i v))
    (case i
      (18 (setf (aref (pcnet-bcr p) 18) (logand v #xFF7F))) ; DWIO bit 7 is RO
      (20
       (let ((sw (logand v #xFF)))
         (declare (type u32 sw))
         ;; SSIZE32 (bit 8) is set automatically for SWSTYLE 2 and 3 ([AMD-PCNET] 5.3.13)
         (setf (aref (pcnet-bcr p) 20) (logior sw (if (or (= sw 2) (= sw 3)) #x0100 0)))))
      (t (setf (aref (pcnet-bcr p) i) v))))
  nil)

(defun pcnet-soft-reset (p)
  "S_RESET via RST port: returns controller to 16-bit WIO STOP state ([AMD-PCNET] 4.1.4)."
  (declare (type pcnet p))
  (dotimes (i 128) (setf (aref (pcnet-csr p) i) 0))
  (dotimes (i 64) (setf (aref (pcnet-bcr p) i) 0))
  (setf (pcnet-dwio p) 0 (pcnet-rap p) 0
        (pcnet-rdra p) 0 (pcnet-tdra p) 0 (pcnet-rlen p) 0 (pcnet-tlen p) 0
        (pcnet-rx-idx p) 0 (pcnet-tx-idx p) 0 (pcnet-tx-len p) 0
        (aref (pcnet-csr p) 0) +csr0-stop+
        (aref (pcnet-csr p) 4) #x0115
        (aref (pcnet-bcr p) 18) #x0001
        (aref (pcnet-bcr p) 20) #x0000)
  (pcnet-irq-update p)
  nil)

(defun pcnet-set-mac (p b0 b1 b2 b3 b4 b5)
  "Configure 6-byte Ethernet MAC address in APROM with valid checksum and 57h 57h signature."
  (declare (type pcnet p) (type u32 b0 b1 b2 b3 b4 b5))
  (let ((m (pcnet-mac p)) (a (pcnet-aprom p)) (sum 0))
    (declare (type (simple-array u8 (6)) m) (type (simple-array u8 (16)) a) (type u32 sum))
    (setf (aref m 0) (logand b0 #xFF) (aref m 1) (logand b1 #xFF)
          (aref m 2) (logand b2 #xFF) (aref m 3) (logand b3 #xFF)
          (aref m 4) (logand b4 #xFF) (aref m 5) (logand b5 #xFF))
    (dotimes (i 16) (setf (aref a i) 0))
    (dotimes (i 6) (setf (aref a i) (aref m i)))
    (setf (aref a 14) #x57 (aref a 15) #x57)
    (dotimes (i 16)
      (unless (or (= i 12) (= i 13)) (setq sum (logand (+ sum (aref a i)) #xFFFF))))
    (setf (aref a 12) (logand sum #xFF) (aref a 13) (ldb (byte 8 8) sum)))
  nil)

(defun aprom-read-n (p off size)
  (declare (type pcnet p) (type u32 off size))
  (let ((val 0))
    (declare (type u32 val))
    (dotimes (i size)
      (setq val (logior val (ash (aref (pcnet-aprom p) (logand (+ off i) 15)) (* 8 i)))))
    val))

;;; ---- Declarative WIO / DWIO I/O Port Map ([AMD-PCNET] 4.1) ----------------------------------

(defdevice pcnet :size #x20 :width 32 :order :le :ports t :state (pcnet p :declared t)
  :rest #xFFFFFFFF)

;; APROM bytes 00h..0Fh (readable as 8/16/32-bit in both WIO and DWIO modes)
(defdevreg pcnet aprom (#x00 :count 16 :stride 1) :access :ro
  :read (aprom-read-n p i size))

;; 16-bit WIO mode (dwio = 0): 10h RDP, 12h RAP, 14h RST, 16h BDP
;; Note: a 32-bit write to 10h switches the controller into 32-bit DWIO mode ([AMD-PCNET] 4.1.2).
(defdevreg pcnet wio-rdp #x10 :when (= (pcnet-dwio p) 0) :access :ro
  :read (pcnet-csr-read p (pcnet-rap p))
  :write ((if (= size 4)
              (setf (pcnet-dwio p) 1)
              (pcnet-csr-write p (pcnet-rap p) v))))
(defdevreg pcnet wio-rap #x12 :when (= (pcnet-dwio p) 0) :place (pcnet-rap p) :keep #x7F)
(defdevreg pcnet wio-rst #x14 :when (= (pcnet-dwio p) 0) :access :ro :read-acts t
  :read (progn (pcnet-soft-reset p) 0))
(defdevreg pcnet wio-bdp #x16 :when (= (pcnet-dwio p) 0) :access :ro
  :read (pcnet-bcr-read p (pcnet-rap p))
  :write ((pcnet-bcr-write p (pcnet-rap p) v)))

;; 32-bit DWIO mode (dwio = 1): 10h RDP, 14h RAP, 18h RST, 1Ch BDP
(defdevreg pcnet dwio-rdp #x10 :when (= (pcnet-dwio p) 1) :access :ro
  :read (pcnet-csr-read p (pcnet-rap p))
  :write ((pcnet-csr-write p (pcnet-rap p) v)))
(defdevreg pcnet dwio-rap #x14 :when (= (pcnet-dwio p) 1) :place (pcnet-rap p) :keep #x7F)
(defdevreg pcnet dwio-rst #x18 :when (= (pcnet-dwio p) 1) :access :ro :read-acts t
  :read (progn (pcnet-soft-reset p) 0))
(defdevreg pcnet dwio-bdp #x1C :when (= (pcnet-dwio p) 1) :access :ro
  :read (pcnet-bcr-read p (pcnet-rap p))
  :write ((pcnet-bcr-write p (pcnet-rap p) v)))

(define-device-access pcnet :read pcnet-read :write pcnet-write)

(defun pcnet-reset (p)
  "Full power-on reset of the Am79C970A PCnet-PCI II controller."
  (declare (type pcnet p))
  (dev-reset p)
  (setf (pcnet-tx-frames p) 0 (pcnet-rx-frames p) 0)
  (when (and (= (aref (pcnet-mac p) 0) 0) (= (aref (pcnet-mac p) 1) 0)
             (= (aref (pcnet-mac p) 2) 0) (= (aref (pcnet-mac p) 3) 0)
             (= (aref (pcnet-mac p) 4) 0) (= (aref (pcnet-mac p) 5) 0))
    (pcnet-set-mac p #x52 #x54 #x00 #x12 #x34 #x59))
  (pcnet-soft-reset p))
