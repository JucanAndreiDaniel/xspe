;;;; scsi.lisp - tests of generic SCSI target, LSI 53C895A SCRIPTS, and NCR 53C9x ESP DMA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.storage.scsi)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun put-str (ea s)
  (let ((n (length s)))
    (dotimes (i n) (mem-write 8 (+ ea i) (char-code (char s i))))
    n))

(defun put32 (pa v) (dev-dma-write32 pa v))
(defun put8 (pa v) (dev-dma-write8 pa v))
(defun get8 (pa) (dev-dma-read8 pa))
(defun get32 (pa) (dev-dma-read32 pa))

(defun make-mem-blk (name nbytes bs)
  (let ((arr (make-array nbytes :element-type '(unsigned-byte 8) :initial-element 0)))
    (dotimes (i nbytes) (setf (aref arr i) (logand (+ i (ash i -8) 17) #xFF)))
    (ref-host-file-put name arr)
    (let* ((m (make-blk))
           (pa (stage-alloc 128))
           (len (put-str pa name)))
      (blk-open m pa len bs)
      (blk-set-overlay m #x100000000)
      m)))

(defun run-scsi-tests ()
  (host-wmem-reserve 36)
  ;; ---- 1. Non-512B block size (2048 B CD-ROM/4Kn style over 512 B medium) ----
  (let ((m2k (make-mem-blk "scsi-2k.img" 16384 512))
        (tgt (make-scsi-target))
        (cdb (make-array 16 :element-type 'u8 :initial-element 0)))
    (scsi-target-reset tgt)
    (scsi-target-attach tgt m2k 2048 5)
    ;; READ CAPACITY(10)
    (setf (aref cdb 0) #x25)
    (scsi-exec-cdb tgt cdb 10)
    (let ((b0 (scsi-read-byte tgt)) (b1 (scsi-read-byte tgt)) (b2 (scsi-read-byte tgt)) (b3 (scsi-read-byte tgt))
          (b4 (scsi-read-byte tgt)) (b5 (scsi-read-byte tgt)) (b6 (scsi-read-byte tgt)) (b7 (scsi-read-byte tgt)))
      (check "2048B READ CAPACITY(10) last-lba and block-size"
             (list (logior (ash b0 24) (ash b1 16) (ash b2 8) b3)
                   (logior (ash b4 24) (ash b5 16) (ash b6 8) b7))
             '(7 2048)))
    ;; READ(10) 2 blocks at LBA 2 -> 4096 bytes from byte offset 4096
    (dotimes (i 16) (setf (aref cdb i) 0))
    (setf (aref cdb 0) #x28 (aref cdb 5) 2 (aref cdb 8) 2)
    (scsi-exec-cdb tgt cdb 10)
    (check "2048B READ(10) xfer-len is 4096" (scsi-target-xfer-len tgt) 4096)
    (let ((bad 0))
      (dotimes (i 4096)
        (let ((got (scsi-read-byte tgt))
              (want (logand (+ (+ 4096 i) (ash (+ 4096 i) -8) 17) #xFF)))
          (unless (= got want) (incf bad))))
      (check "2048B READ(10) 4096 bytes match image" bad 0))
    ;; WRITE(10) 1 block (2048 bytes) at LBA 3, then read back
    (dotimes (i 16) (setf (aref cdb i) 0))
    (setf (aref cdb 0) #x2A (aref cdb 5) 3 (aref cdb 8) 1)
    (scsi-exec-cdb tgt cdb 10)
    (check "2048B WRITE(10) xfer-len is 2048" (scsi-target-xfer-len tgt) 2048)
    (dotimes (i 2048) (scsi-write-byte tgt (logand (+ (* i 3) 5) #xFF)))
    (scsi-complete-write tgt)
    (dotimes (i 16) (setf (aref cdb i) 0))
    (setf (aref cdb 0) #x28 (aref cdb 5) 3 (aref cdb 8) 1)
    (scsi-exec-cdb tgt cdb 10)
    (let ((bad 0))
      (dotimes (i 2048)
        (unless (= (scsi-read-byte tgt) (logand (+ (* i 3) 5) #xFF)) (incf bad)))
      (check "2048B WRITE(10) round-trip" bad 0)))

  ;; ---- 2. LSI 53C895A: split DATA-OUT (100 + 924), SCRIPTS bits, RMW, ISTAT, SIST0/SIST1 ----
  (let ((mdisk (make-mem-blk "scsi-lsi.img" 16384 512))
        (h (make-lsi53c895a)))
    (blk-set-overlay mdisk #x120000000)
    (lsi53c895a-reset h)
    (lsi53c895a-attach h 2 mdisk 512 0)
    ;; Prepare DSA table at 0x1000:
    ;;   DSA+0x00: SELECT table entry: ID=2 in bits 19:16 -> #x00020000
    ;;   DSA+0x08: Table-indirect CDB move: count=10, addr=0x2000
    ;;   DSA+0x10: Table-indirect DATA-OUT piece 2: count=924, addr=0x3064
    ;;   0x1800:   Indirect pointer -> 0x3000 (DATA-OUT piece 1, 100 bytes)
    (put32 #x1000 #x00020000)
    (put32 #x1008 10)
    (put32 #x100C #x2000)
    (put32 #x1010 924)
    (put32 #x1014 #x3064)
    (put32 #x1800 #x3000)
    ;; WRITE(10) LBA 5, count 2 (1024 bytes) at 0x2000
    (dotimes (i 10) (put8 (+ #x2000 i) 0))
    (put8 #x2000 #x2A) (put8 #x2005 5) (put8 #x2008 2)
    ;; Payload 1024 bytes at 0x3000..0x33FF
    (dotimes (i 1024) (put8 (+ #x3000 i) (logand (+ #xA0 (ash i -4) i) #xFF)))
    ;; Status & Msg buffers at 0x4000, 0x4004
    (put8 #x4000 #xFF) (put8 #x4004 #xFF)
    ;; SCRIPTS program at 0x5000:
    ;;   0: SELECT FROM 0x00 (table indirect bit 25=1, ATN bit 24=0) -> 0x42000000, alt=0
    ;;   1: MOVE FROM 0x08, WHEN CMD (table indirect bit 28=1, phase=2) -> 0x12000000, addr=8
    ;;   2: MOVE 100, [0x1800], WHEN DATA_OUT (indirect bit 29=1, phase=0) -> 0x20000064, addr=0x1800
    ;;   3: MOVE FROM 0x10, WHEN DATA_OUT (table indirect bit 28=1, phase=0) -> 0x10000000, addr=0x10
    ;;   4: MOVE 1, 0x4000, WHEN STATUS (phase=3) -> 0x03000001, addr=0x4000
    ;;   5: MOVE 1, 0x4004, WHEN MSG_IN (phase=7) -> 0x07000001, addr=0x4004
    ;;   6: WAIT DISCONNECT -> 0x48000000, 0
    ;;   7: RMW MOVE 0x55 TO SCRATCHA0 (0x34): op2=1 sub=7 op=0 reg=0x34 imm=0x55 -> 0x78345500, 0
    ;;   8: RMW ADD 0x12 TO SCRATCHA0 (0x34):  op2=1 sub=7 op=6 reg=0x34 imm=0x12 -> 0x7E341200, 0
    ;;   9: RMW MOVE SCRATCHA0 TO SFBR:        op2=1 sub=6 op=0 reg=0x34 imm=0    -> 0x70340000, 0
    ;;  10: RMW MOVE SFBR OR 0x08 TO SCRATCHB0 (0x5C): op2=1 sub=5 op=2 reg=0x5C imm=0x08 -> 0x6A5C0800, 0
    ;;  11: INTFLY (op2=2, sub=3, bit 20=1, true=bit 19=1): 0x98180000, 0x1234 (continues!)
    ;;  12: RMW MOVE 0x77 TO SCRATCHA1 (0x35): 0x78357700, 0
    ;;  13: INT (op2=2, sub=3, bit 20=0, true=bit 19=1): 0x98080000, 0xCAFE (halts!)
    (let ((p #x5000))
      (dolist (pair '((#x42000000 0)
                      (#x12000000 #x08)
                      (#x20000064 #x1800)
                      (#x10000000 #x10)
                      (#x03000001 #x4000)
                      (#x07000001 #x4004)
                      (#x48000000 0)
                      (#x78345500 0)
                      (#x7E341200 0)
                      (#x70340000 0)
                      (#x6A5C0800 0)
                      (#x98180000 #x1234)
                      (#x78357700 0)
                      (#x98080000 #xCAFE)))
        (put32 p (first pair))
        (put32 (+ p 4) (second pair))
        (incf p 8)))
    ;; Keep DIEN=0, SIEN=0 to verify ISTAT.DIP/SIP show unmasked status while dev-irq stays 0 (except INTFLY)
    (lsi53c895a-write h #x10 #x1000 #xFFFFFFFF)
    (lsi53c895a-write h #x2C #x5000 #xFFFFFFFF)
    (check "LSI split 100+924 WRITE(10) status GOOD & msg 0"
           (list (get8 #x4000) (get8 #x4004)) '(0 0))
    (check "LSI RMW SCRATCHA0=0x67 SCRATCHA1=0x77 (ran past INTFLY) SCRATCHB0=0x6F"
           (list (lsi53c895a-read-part h #x34 1)
                 (lsi53c895a-read-part h #x35 1)
                 (lsi53c895a-read-part h #x5C 1))
           '(#x67 #x77 #x6F))
    (check "LSI INTFLY set bit 2 and INT set DIP even with DIEN=0"
           (logand (lsi53c895a-istat h) #x05) #x05)
    ;; Clear INTFLY (W1C bit 2): with DIEN=0, DIP stays 1 in ISTAT while external IRQ drops to 0
    (lsi53c895a-write-part h #x14 1 #x04)
    (check "LSI ISTAT.DIP=1 with DIEN=0, external IRQ=0"
           (list (logand (lsi53c895a-istat h) #x01) (dev-irq h)) '(1 0))
    ;; Reading SSTAT1 (0x0E) must NOT clear DSTAT (0x0C)
    (lsi53c895a-read-part h #x0E 1)
    (check "LSI SSTAT1 byte read preserves DSTAT" (logand (lsi53c895a-dstat h) #x04) #x04)
    ;; Reading DSTAT (0x0C) clears SIR and drops DIP
    (check "LSI DSTAT byte read returns SIR" (logand (lsi53c895a-read-part h #x0C 1) #x04) #x04)
    (check "LSI ISTAT.DIP clears after DSTAT read" (logand (lsi53c895a-istat h) #x01) 0)
    ;; Verify both sectors 5 & 6 were written completely via READ(10)
    (let ((ea (stage-alloc 512)) (bad 0))
      (blk-read mdisk 5 ea)
      (dotimes (i 512) (unless (= (mem-read 8 (+ ea i)) (get8 (+ #x3000 i))) (incf bad)))
      (blk-read mdisk 6 ea)
      (dotimes (i 512) (unless (= (mem-read 8 (+ ea i)) (get8 (+ #x3200 i))) (incf bad)))
      (check "LSI split 100+924 wrote both sector 5 and sector 6" bad 0))
    ;; Verify SIST0 byte read does NOT clear SIST1
    (lsi-set-sist h #x80 #x04)
    (check "LSI ISTAT.SIP=1 with SIEN=0, external IRQ=0"
           (list (logand (lsi53c895a-istat h) #x02) (dev-irq h)) '(2 0))
    (check "LSI SIST0 byte read returns 0x80" (lsi53c895a-read-part h #x42 1) #x80)
    (check "LSI SIST1 survives SIST0 byte read" (lsi53c895a-read-part h #x43 1) #x04)
    (check "LSI ISTAT.SIP clears after both SIST0 and SIST1 read" (logand (lsi53c895a-istat h) #x02) 0))

  ;; ---- 3. NCR 53C9x ESP: DMA-select + split 100+924 DATA-OUT ----
  (let ((mesp (make-mem-blk "scsi-esp.img" 16384 512))
        (e (make-esp53c9x)))
    (blk-set-overlay mesp #x140000000)
    (esp53c9x-reset e)
    (esp53c9x-attach e 3 mesp 512 0)
    ;; Select-by-DMA (SELA+DMA = 0xC2): put IDENTIFY (0x80) + WRITE(10) LBA 7 cnt 2 at 0x6000 (11 bytes)
    (put8 #x6000 #x80)
    (dotimes (i 10) (put8 (+ #x6001 i) 0))
    (put8 #x6001 #x2A) (put8 #x6006 7) (put8 #x6009 2)
    (esp53c9x-write e 4 3)   ; WBUSID = 3
    (esp53c9x-write e 0 11)  ; TCL = 11
    (esp53c9x-write e 1 0)   ; TCM = 0
    (esp53c9x-write e 3 #xC2) ; SELA + DMA
    ;; Must NOT raise IRQ or report GOOD before DMA fetches the command!
    (check "ESP DMA-select waits for DMA step (no premature IRQ)" (dev-irq e) 0)
    (esp53c9x-dma-step e #x6000)
    (check "ESP DMA-select entered DATA-OUT phase"
           (list (dev-irq e) (logand (esp53c9x-read e 4) 7)) (list 1 +scsi-phase-dout+))
    (esp53c9x-read e 5) ; clear RINTR
    ;; Payload 1024 bytes at 0x7000
    (dotimes (i 1024) (put8 (+ #x7000 i) (logand (+ #x33 (* i 7) (ash i -3)) #xFF)))
    ;; Piece 1: 100 bytes
    (esp53c9x-write e 0 100) (esp53c9x-write e 1 0)
    (esp53c9x-write e 3 #x90) ; TI + DMA
    (esp53c9x-dma-step e #x7000)
    (check "ESP after 100B piece stays in DATA-OUT (not STATUS/GOOD)"
           (logand (esp53c9x-read e 4) 7) +scsi-phase-dout+)
    (esp53c9x-read e 5)
    ;; Piece 2: remaining 924 bytes
    (esp53c9x-write e 0 (logand 924 #xFF)) (esp53c9x-write e 1 (ash 924 -8))
    (esp53c9x-write e 3 #x90)
    (esp53c9x-dma-step e #x7064)
    (check "ESP after 924B piece transitions to STATUS"
           (logand (esp53c9x-read e 4) 7) +scsi-phase-stat+)
    (esp53c9x-read e 5)
    ;; ICCS -> GOOD + msg 0
    (esp53c9x-write e 3 #x11)
    (check "ESP ICCS status GOOD and msg 0"
           (list (esp53c9x-read e 2) (esp53c9x-read e 2)) '(0 0))
    ;; Verify sectors 7 & 8 on backing store
    (let ((ea (stage-alloc 512)) (bad 0))
      (blk-read mesp 7 ea)
      (dotimes (i 512) (unless (= (mem-read 8 (+ ea i)) (get8 (+ #x7000 i))) (incf bad)))
      (blk-read mesp 8 ea)
      (dotimes (i 512) (unless (= (mem-read 8 (+ ea i)) (get8 (+ #x7200 i))) (incf bad)))
      (check "ESP split 100+924 wrote both sector 7 and sector 8" bad 0))))

(run-scsi-tests)
