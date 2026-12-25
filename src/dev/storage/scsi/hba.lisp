;;;; hba.lisp - LSI/Symbios 53C895A PCI SCSI HBA and NCR 53C9x ESP HBA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 1. LSI/Symbios 53C895A ([LSI895A] SYM53C895A PCI-Ultra2 SCSI I/O
;;;;    Processor Technical Manual):
;;;;      - PCI function 1000:0012, class 010000h (SCSI controller), BAR0 256B I/O,
;;;;        BAR1 1 KiB MMIO, BAR2 8 KiB SCRIPTS RAM.
;;;;      - Declarative 32-bit lane-aware register file (00h..7Ch): SCNTL0..3,
;;;;        SCID/SXFER/SDID/GPREG, SFBR/SOCL/SSID/SBCL, DSTAT/SSTAT0..2, DSA,
;;;;        ISTAT/CTEST0..2, CTEST3..5, TEMP, DFIFO/CTEST4..6, DBC/DCMD, DNAD,
;;;;        DSP (writing launches SCRIPTS), DSPS, SCRATCHA..J, DMODE/DIEN/SBR/DCNTL,
;;;;        ADDER, SIEN/SIST, STEST0..4.
;;;;      - SCRIPTS processor executes Block Move (DATA_IN/OUT, CMD, STATUS,
;;;;        MSG_IN/OUT), I/O (SELECT, DISCONNECT, SET/CLEAR), Read-Modify-Write,
;;;;        and Transfer Control (JUMP, CALL, RETURN, INT) over guest DMA.
;;;;
;;;; 2. NCR 53C9x / AM53C974 ESP ([NCR53C9X] NCR 53C90A/53C94/53C96 Data Manual):
;;;;      - 8-bit register file (00h..0Fh): TCL, TCM, FIFO, CMD, RSTAT/WBUSID,
;;;;        RINTR/WSEL, RSEQ/WSYNTP, RFLAGS/WSYNO, CFG1..4, TCH, RSTAT2.
;;;;      - 16-byte FIFO and command engine (NOP, FLUSH, RESET CHIP/BUS, TI,
;;;;        ICCS, MSGACC, SEL, SELA, SELAS) over up to 8 attached SCSI targets.

(in-package :dev.storage.scsi)

;;; ==========================================================================================
;;; Part 1: LSI / Symbios 53C895A PCI Ultra2 SCSI HBA
;;; ==========================================================================================

(defconstant +lsi-vid+ #x1000)
(defconstant +lsi-did+ #x0012)
(defconstant +lsi-max-steps+ 1024)

;; ISTAT bits ([LSI895A] 5.1)
(defconstant +istat-dip+ #x01)
(defconstant +istat-sip+ #x02)
(defconstant +istat-intfly+ #x04)
(defconstant +istat-con+ #x08)
(defconstant +istat-sem+ #x10)
(defconstant +istat-sigp+ #x20)
(defconstant +istat-srst+ #x40)
(defconstant +istat-abrt+ #x80)

;; DSTAT bits
(defconstant +dstat-iid+ #x01)
(defconstant +dstat-sir+ #x04)
(defconstant +dstat-ssi+ #x08)
(defconstant +dstat-abrt+ #x10)
(defconstant +dstat-dfe+ #x80)

;; SIST0 bits
(defconstant +sist0-par+ #x01)
(defconstant +sist0-rst+ #x02)
(defconstant +sist0-udc+ #x04)
(defconstant +sist0-sge+ #x08)
(defconstant +sist0-rsl+ #x10)
(defconstant +sist0-sel+ #x20)
(defconstant +sist0-cmp+ #x40)
(defconstant +sist0-ma+ #x80)

(defconstant +rf-lsi-script+ 0)

(defstruct (lsi53c895a (:include dev))
  (cfg (make-pci-cfg) :type pci-cfg)
  (pirq (make-pci-irq) :type pci-irq)
  ;; Register words declared via defdevice (32-bit little-endian words)
  (scntl 0 :type u32)                       ; 00h: SCNTL0..3
  (scid-word 0 :type u32)                   ; 04h: SCID, SXFER, SDID, GPREG
  (sfbr-word 0 :type u32)                   ; 08h: SFBR, SOCL, SSID, SBCL
  (stat-word #x80 :type u32)                ; 0Ch: DSTAT, SSTAT0, SSTAT1, SSTAT2
  (dsa 0 :type u32)                         ; 10h: DSA
  (istat-word 0 :type u32)                  ; 14h: ISTAT, CTEST0, CTEST1, CTEST2
  (ctest3-word 0 :type u32)                 ; 18h: CTEST3, CTEST4, CTEST5, CTEST6
  (temp 0 :type u32)                        ; 1Ch: TEMP
  (dfifo-word 0 :type u32)                  ; 20h: DFIFO, CTEST4/5 mirror
  (dbc-dcmd 0 :type u32)                    ; 24h: DBC (23:0) + DCMD (31:24)
  (dnad 0 :type u32)                        ; 28h: DNAD
  (dsp 0 :type u32)                         ; 2Ch: DSP
  (dsps 0 :type u32)                        ; 30h: DSPS
  (scratcha 0 :type u32)                    ; 34h: SCRATCHA
  (dmode-word 0 :type u32)                  ; 38h: DMODE, DIEN, SBR, DCNTL
  (adder 0 :type u32)                       ; 3Ch: ADDER
  (sien-sist 0 :type u32)                   ; 40h: SIEN0, SIEN1, SIST0, SIST1
  (slpar-word 0 :type u32)                  ; 44h: SLPAR, SWIDE, MACNTL, GPCNTL
  (stime-word 0 :type u32)                  ; 48h: STIME0, STIME1, RESPID0, RESPID1
  (stest-word 0 :type u32)                  ; 4Ch: STEST0..3
  (sidl-word 0 :type u32)                   ; 50h: SIDL0..1, STEST4, rsvd
  (sodl 0 :type u32)                        ; 54h
  (sbdl 0 :type u32)                        ; 58h
  (scratchb 0 :type u32)                    ; 5Ch: SCRATCHB
  (scratch (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8))) ; 60h..7Ch: C..J
  ;; Bus / SCRIPTS runtime state
  (cur-id #xFF :type u8)
  (cur-phase 0 :type u8)
  (carry 0 :type u8)
  (cdb (make-array 16 :element-type 'u8 :initial-element 0) :type (simple-array u8 (16)))
  (msg-in 0 :type u8)
  ;; 8 attached targets (IDs 0..7)
  (t0 (make-scsi-target) :type scsi-target)
  (t1 (make-scsi-target) :type scsi-target)
  (t2 (make-scsi-target) :type scsi-target)
  (t3 (make-scsi-target) :type scsi-target)
  (t4 (make-scsi-target) :type scsi-target)
  (t5 (make-scsi-target) :type scsi-target)
  (t6 (make-scsi-target) :type scsi-target)
  (t7 (make-scsi-target) :type scsi-target))

(defun lsi-target (h id)
  (declare (type lsi53c895a h) (type u32 id))
  (case (logand id 7)
    (0 (lsi53c895a-t0 h)) (1 (lsi53c895a-t1 h)) (2 (lsi53c895a-t2 h)) (3 (lsi53c895a-t3 h))
    (4 (lsi53c895a-t4 h)) (5 (lsi53c895a-t5 h)) (6 (lsi53c895a-t6 h)) (t (lsi53c895a-t7 h))))

(defun lsi53c895a-attach (h id m block-size pdt)
  "Attach block medium M to SCSI target ID (0..7) on LSI 53C895A H."
  (declare (type lsi53c895a h) (type blk m) (type u32 id block-size pdt))
  (when (< id 8)
    (scsi-target-attach (lsi-target h id) m block-size pdt))
  nil)

(defun lsi53c895a-istat (h)
  (declare (type lsi53c895a h))
  (logand (lsi53c895a-istat-word h) #xFF))

(defun lsi53c895a-dstat (h)
  (declare (type lsi53c895a h))
  (logand (lsi53c895a-stat-word h) #xFF))

(defun lsi-update-irq (h)
  (declare (type lsi53c895a h))
  (let* ((dstat (logand (lsi53c895a-stat-word h) #x7F))
         (dien (ldb (byte 8 8) (lsi53c895a-dmode-word h)))
         (sien (logand (lsi53c895a-sien-sist h) #xFFFF))
         (sist (ldb (byte 16 16) (lsi53c895a-sien-sist h)))
         ;; ISTAT.DIP and ISTAT.SIP reflect unmasked DSTAT/SIST status ([LSI895A] 5.1)
         (dip (if (/= dstat 0) +istat-dip+ 0))
         (sip (if (/= sist 0) +istat-sip+ 0))
         (ist (logior (logand (lsi53c895a-istat-word h) (wrap 32 (lognot (logior +istat-dip+ +istat-sip+))))
                      dip sip))
         ;; External IRQ pin is gated by DIEN / SIEN (plus INTFLY)
         (level (if (or (/= (logand dstat dien) 0) (/= (logand sist sien) 0) (logbitp 2 ist)) 1 0)))
    (declare (type u32 dstat dien sien sist dip sip ist level))
    (setf (lsi53c895a-istat-word h) ist
          (dev-irq h) level)
    (pci-irq-levels (lsi53c895a-pirq h) level)
    (pci-cfg-int-status (lsi53c895a-cfg h) level))
  nil)

(defun lsi-set-dstat (h bits)
  (declare (type lsi53c895a h) (type u32 bits))
  (setf (lsi53c895a-stat-word h) (logior (lsi53c895a-stat-word h) (logand bits #xFF)))
  (lsi-update-irq h)
  nil)

(defun lsi-set-sist (h sist0 sist1)
  (declare (type lsi53c895a h) (type u32 sist0 sist1))
  (setf (lsi53c895a-sien-sist h)
        (logior (lsi53c895a-sien-sist h) (ash (logand sist0 #xFF) 16) (ash (logand sist1 #xFF) 24)))
  (lsi-update-irq h)
  nil)

(defun lsi-set-phase (h ph)
  (declare (type lsi53c895a h) (type u32 ph))
  (setf (lsi53c895a-cur-phase h) (logand ph 7)
        ;; Reflect phase in SSTAT1 bits 2:0 (bits 18:16 of stat-word)
        (lsi53c895a-stat-word h) (logior (logand (lsi53c895a-stat-word h) (wrap 32 (lognot #x70000)))
                                         (ash (logand ph 7) 16)))
  nil)

(defun lsi-do-move (h insn addr)
  "Execute SCRIPTS Block Move instruction (bits 31:30 = 00)."
  (declare (type lsi53c895a h) (type u32 insn addr))
  (let* ((phase (ldb (byte 3 24) insn))
         ;; [LSI895A] Block Move: bit 28 = Table Indirect, bit 29 = Indirect Data Address
         (table-ind (ldb (byte 1 28) insn))
         (indirect (ldb (byte 1 29) insn))
         (cnt (logand insn #x00FFFFFF))
         (buf-pa addr))
    (declare (type u32 phase table-ind indirect cnt buf-pa))
    (when (= table-ind 1)
      (let ((taddr (wrap 32 (+ (lsi53c895a-dsa h) addr))))
        (declare (type u32 taddr))
        (setq cnt (logand (dev-dma-read32 taddr) #x00FFFFFF)
              buf-pa (dev-dma-read32 (wrap 32 (+ taddr 4))))))
    (when (and (= table-ind 0) (= indirect 1))
      (setq buf-pa (dev-dma-read32 addr)))
    (setf (lsi53c895a-dbc-dcmd h) (logior (ash (ldb (byte 8 24) insn) 24) cnt)
          (lsi53c895a-dnad h) buf-pa)
    (if (or (>= (lsi53c895a-cur-id h) 8) (/= phase (lsi53c895a-cur-phase h)))
        (progn (lsi-set-sist h +sist0-ma+ 0) 0)
        (let ((tgt (lsi-target h (lsi53c895a-cur-id h))))
          (cond ((= phase +scsi-phase-cmd+)
                 (let ((n (min cnt 16)))
                   (declare (type u32 n))
                   (dotimes (i 16) (setf (aref (lsi53c895a-cdb h) i) 0))
                   (dotimes (i n) (setf (aref (lsi53c895a-cdb h) i) (dev-dma-read8 (+ buf-pa i))))
                   (scsi-exec-cdb tgt (lsi53c895a-cdb h) n)
                   (cond ((= (scsi-target-dir tgt) +scsi-dir-in+) (lsi-set-phase h +scsi-phase-din+))
                         ((= (scsi-target-dir tgt) +scsi-dir-out+) (lsi-set-phase h +scsi-phase-dout+))
                         (t (lsi-set-phase h +scsi-phase-stat+)))))
                ((= phase +scsi-phase-din+)
                 (dotimes (i cnt) (dev-dma-write8 (+ buf-pa i) (scsi-read-byte tgt)))
                 (when (= (scsi-target-xfer-len tgt) 0) (lsi-set-phase h +scsi-phase-stat+)))
                ((= phase +scsi-phase-dout+)
                 (dotimes (i cnt) (scsi-write-byte tgt (dev-dma-read8 (+ buf-pa i))))
                 (when (= (scsi-target-xfer-len tgt) 0)
                   (scsi-complete-write tgt)
                   (lsi-set-phase h +scsi-phase-stat+)))
                ((= phase +scsi-phase-stat+)
                 (when (> cnt 0)
                   (let ((st (scsi-target-status tgt)))
                     (declare (type u8 st))
                     (dev-dma-write8 buf-pa st)
                     (setf (lsi53c895a-sfbr-word h) (dpb st (byte 8 0) (lsi53c895a-sfbr-word h)))))
                 (setf (lsi53c895a-msg-in h) 0)
                 (lsi-set-phase h +scsi-phase-min+))
                ((= phase +scsi-phase-min+)
                 (when (> cnt 0)
                   (dev-dma-write8 buf-pa (lsi53c895a-msg-in h))
                   (setf (lsi53c895a-sfbr-word h) (dpb (lsi53c895a-msg-in h) (byte 8 0) (lsi53c895a-sfbr-word h)))))
                ((= phase +scsi-phase-mout+)
                 (lsi-set-phase h +scsi-phase-cmd+)))
          1))))

(defun lsi-do-rmw (h insn sub)
  "Execute SCRIPTS Read-Modify-Write register instruction (op2=1, sub=5..7, [LSI895A] Ch. 6)."
  (declare (type lsi53c895a h) (type u32 insn sub))
  (let* ((op (ldb (byte 3 24) insn))
         (reg-off (ldb (byte 7 16) insn))
         (sfbr (logand (lsi53c895a-sfbr-word h) #xFF))
         (imm (ldb (byte 8 8) insn))
         (rhs (if (logbitp 23 insn) sfbr imm))
         ;; sub=5: SFBR op data -> reg; sub=6: reg op data -> SFBR; sub=7: reg op data -> reg (op=0 MOVE skips reg read)
         (src (if (or (= sub 5) (and (= sub 7) (= op 0))) sfbr (lsi53c895a-read-part h reg-off 1)))
         (res 0))
    (declare (type u32 op reg-off sfbr imm rhs src res))
    (case op
      (0 (setq res (if (= sub 7) rhs src))) ; MOVE
      (1 (let ((c (lsi53c895a-carry h)))    ; SHL through carry
           (declare (type u32 c))
           (setf (lsi53c895a-carry h) (ldb (byte 1 7) src))
           (setq res (logior (logand (ash src 1) #xFF) c))))
      (2 (setq res (logior src rhs)))       ; OR
      (3 (setq res (logxor src rhs)))       ; XOR
      (4 (setq res (logand src rhs)))       ; AND
      (5 (let ((c (lsi53c895a-carry h)))    ; SHR through carry
           (declare (type u32 c))
           (setf (lsi53c895a-carry h) (logand src 1))
           (setq res (logior (ash src -1) (ash c 7)))))
      (6 (let ((sum (+ src rhs)))           ; ADD
           (declare (type u32 sum))
           (setf (lsi53c895a-carry h) (if (> sum #xFF) 1 0))
           (setq res (logand sum #xFF))))
      (t (let ((sum (+ src rhs (lsi53c895a-carry h)))) ; ADDC
           (declare (type u32 sum))
           (setf (lsi53c895a-carry h) (if (> sum #xFF) 1 0))
           (setq res (logand sum #xFF)))))
    (if (= sub 6)
        (setf (lsi53c895a-sfbr-word h) (dpb res (byte 8 0) (lsi53c895a-sfbr-word h)))
        (lsi53c895a-write-part h reg-off 1 res)))
  nil)

(defun lsi-run-scripts (h)
  "Execute SCRIPTS from DSP until INT, WAIT DISCONNECT, error, or step limit."
  (declare (type lsi53c895a h))
  (let ((steps 0) (run 1))
    (declare (type u32 steps run))
    (loop while (and (= run 1) (< steps +lsi-max-steps+))
          do (let* ((pc (lsi53c895a-dsp h))
                    (insn (dev-dma-read32 pc))
                    (addr (dev-dma-read32 (wrap 32 (+ pc 4))))
                    (op2 (ldb (byte 2 30) insn)))
               (declare (type u32 pc insn addr op2))
               (setf (lsi53c895a-dsp h) (wrap 32 (+ pc 8))
                     (lsi53c895a-dsps h) addr)
               (setq steps (+ steps 1))
               (cond ((= op2 0)                             ; Block Move
                      (when (= (lsi-do-move h insn addr) 0) (setq run 0)))
                     ((= op2 1)                             ; I/O or Register RMW Instruction
                      (let ((sub (ldb (byte 3 27) insn)))
                        (declare (type u32 sub))
                        (cond ((= sub 0)                    ; SELECT / SELECT WITH ATN
                               ;; [LSI895A] bit 25 = Table Indirect (offset in insn[23:0]), bit 24 = ATN
                               (let ((id (ldb (byte 4 16) insn)))
                                 (declare (type u32 id))
                                 (when (logbitp 25 insn)
                                   (let ((toff (wrap 32 (+ (lsi53c895a-dsa h) (sext 24 (logand insn #xFFFFFF))))))
                                     (declare (type u32 toff))
                                     (setq id (ldb (byte 4 16) (dev-dma-read32 toff)))))
                                 (if (and (< id 8) (= (scsi-target-present (lsi-target h id)) 1))
                                     (progn
                                       (setf (lsi53c895a-cur-id h) id
                                             (lsi53c895a-istat-word h) (logior (lsi53c895a-istat-word h) +istat-con+))
                                       (lsi-set-phase h (if (logbitp 24 insn) +scsi-phase-mout+ +scsi-phase-cmd+)))
                                     (progn
                                       ;; Selection timeout (SIST1 bit 2 = STO)
                                       (lsi-set-sist h 0 #x04)
                                       (setq run 0)))))
                              ((= sub 1)                    ; WAIT DISCONNECT
                               (setf (lsi53c895a-cur-id h) #xFF
                                     (lsi53c895a-istat-word h) (logand (lsi53c895a-istat-word h)
                                                                       (wrap 32 (lognot +istat-con+)))))
                              ((= sub 2) (setq run 0))      ; WAIT RESELECT
                              ((= sub 3)                    ; SET flags
                               (when (logbitp 10 insn) (setf (lsi53c895a-carry h) 1)))
                              ((= sub 4)                    ; CLEAR flags
                               (when (logbitp 10 insn) (setf (lsi53c895a-carry h) 0)))
                              ((or (= sub 5) (= sub 6) (= sub 7)) ; Register Read-Modify-Write
                               (lsi-do-rmw h insn sub))
                              (t nil))))
                     ((= op2 2)                             ; Transfer Control (JUMP/CALL/RETURN/INT/INTFLY)
                      (let* ((sub (ldb (byte 3 27) insn))
                             (want-true (ldb (byte 1 19) insn))
                             (cond-ok t))
                        (declare (type u32 sub want-true))
                        (when (logbitp 17 insn)             ; compare phase
                          (setq cond-ok (= (ldb (byte 3 24) insn) (lsi53c895a-cur-phase h))))
                        (when (and cond-ok (logbitp 18 insn)) ; compare data against SFBR
                          (let ((mask (logxor (ldb (byte 8 8) insn) #xFF))
                                (val (logand insn #xFF))
                                (sfbr (logand (lsi53c895a-sfbr-word h) #xFF)))
                            (declare (type u32 mask val sfbr))
                            (setq cond-ok (= (logand sfbr mask) (logand val mask)))))
                        (when (and cond-ok (logbitp 21 insn)) ; compare carry
                          (setq cond-ok (= (lsi53c895a-carry h) 1)))
                        (let ((take (if (= want-true 1) cond-ok (not cond-ok))))
                          (when take
                            (cond ((= sub 0)                ; JUMP
                                   (setf (lsi53c895a-dsp h)
                                         (if (logbitp 23 insn) (wrap 32 (+ (lsi53c895a-dsp h) addr)) addr)))
                                  ((= sub 1)                ; CALL
                                   (setf (lsi53c895a-temp h) (lsi53c895a-dsp h)
                                         (lsi53c895a-dsp h)
                                         (if (logbitp 23 insn) (wrap 32 (+ (lsi53c895a-dsp h) addr)) addr)))
                                  ((= sub 2)                ; RETURN
                                   (setf (lsi53c895a-dsp h) (lsi53c895a-temp h)))
                                  ((= sub 3)                ; INT (bit 20 = 0) / INTFLY (bit 20 = 1)
                                   (if (logbitp 20 insn)
                                       (progn
                                         (setf (lsi53c895a-istat-word h)
                                               (logior (lsi53c895a-istat-word h) +istat-intfly+))
                                         (lsi-update-irq h))
                                       (progn
                                         (lsi-set-dstat h +dstat-sir+)
                                         (setq run 0))))
                                  (t nil))))))
                     (t                                     ; Memory Move / Load-Store (op2 = 3)
                      (dev-refuse h +rf-lsi-script+ "lsi53c895a: unhandled SCRIPTS op " (hex insn 8))
                      (lsi-set-dstat h +dstat-iid+)
                      (setq run 0))))))
  nil)

(defun lsi-stat-read (h mask)
  "Reading DSTAT (bits 7:0) clears latched DSTAT bits (except DFE bit 7) and refreshes IRQ."
  (declare (type lsi53c895a h) (type u32 mask))
  (let ((w (lsi53c895a-stat-word h)))
    (declare (type u32 w))
    (when (/= (logand mask #xFF) 0)
      (setf (lsi53c895a-stat-word h) (logior (logand w #xFFFFFF00) +dstat-dfe+))
      (lsi-update-irq h))
    w))

(defun lsi-sien-sist-read (h mask)
  "Reading SIST0 (bits 23:16) or SIST1 (bits 31:24) clears only the read lane(s) and refreshes IRQ."
  (declare (type lsi53c895a h) (type u32 mask))
  (let ((w (lsi53c895a-sien-sist h))
        (clr (logand mask #xFFFF0000)))
    (declare (type u32 w clr))
    (when (/= clr 0)
      (setf (lsi53c895a-sien-sist h) (logand w (wrap 32 (lognot clr))))
      (lsi-update-irq h))
    w))

(defun lsi-istat-write (h written mask)
  (declare (type lsi53c895a h) (type u32 written mask))
  (when (/= (logand mask #xFF) 0)
    (when (logbitp 6 written)                               ; SRST
      (lsi53c895a-soft-reset h))
    (when (logbitp 7 written)                               ; ABRT
      (lsi-set-dstat h +dstat-abrt+))
    (when (logbitp 2 written)                               ; INTFLY W1C
      (setf (lsi53c895a-istat-word h) (logand (lsi53c895a-istat-word h) (wrap 32 (lognot +istat-intfly+)))))
    (lsi-update-irq h))
  nil)

(defdevice lsi53c895a :size #x100 :width 32 :order :le :lanes :both :state (lsi53c895a h :declared t)
  :rest (dev-read h off) :rest-write ((dev-store h off v mask)))

(defdevreg lsi53c895a scntl       #x00)
(defdevreg lsi53c895a scid-word   #x04)
(defdevreg lsi53c895a sfbr-word   #x08)
(defdevreg lsi53c895a stat-word   #x0C :access :ro :slot t :reset #x80 :read (lsi-stat-read h mask) :read-acts t)
(defdevreg lsi53c895a dsa         #x10)
(defdevreg lsi53c895a istat-word  #x14 :write ((lsi-istat-write h written mask)))
(defdevreg lsi53c895a ctest3-word #x18)
(defdevreg lsi53c895a temp        #x1C)
(defdevreg lsi53c895a dfifo-word  #x20)
(defdevreg lsi53c895a dbc-dcmd    #x24)
(defdevreg lsi53c895a dnad        #x28)
(defdevreg lsi53c895a dsp         #x2C
  :write ((when (/= (logand mask #xFF000000) 0) (lsi-run-scripts h))))
(defdevreg lsi53c895a dsps        #x30)
(defdevreg lsi53c895a scratcha    #x34)
(defdevreg lsi53c895a dmode-word  #x38 :write ((lsi-update-irq h)))
(defdevreg lsi53c895a adder       #x3C :access :ro)
(defdevreg lsi53c895a sien-sist   #x40 :keep #x0000FFFF :read (lsi-sien-sist-read h mask) :read-acts t
  :write ((lsi-update-irq h)))
(defdevreg lsi53c895a slpar-word  #x44)
(defdevreg lsi53c895a stime-word  #x48)
(defdevreg lsi53c895a stest-word  #x4C)
(defdevreg lsi53c895a sidl-word   #x50)
(defdevreg lsi53c895a sodl        #x54)
(defdevreg lsi53c895a sbdl        #x58)
(defdevreg lsi53c895a scratchb    #x5C)
(defdevreg lsi53c895a scratch     (#x60 :count 8 :stride 4))

(define-device-access lsi53c895a :parts (lsi53c895a-read-part lsi53c895a-write-part))

(defun lsi53c895a-soft-reset (h)
  (declare (type lsi53c895a h))
  (lsi53c895a-registers-reset h)
  (setf (lsi53c895a-cur-id h) #xFF (lsi53c895a-cur-phase h) 0 (lsi53c895a-carry h) 0)
  (lsi-update-irq h)
  nil)

(defun lsi53c895a-reset (h)
  (declare (type lsi53c895a h))
  (dev-reset h)
  (lsi53c895a-soft-reset h)
  (pci-cfg-init (lsi53c895a-cfg h) +lsi-vid+ +lsi-did+ #x01 #x010000 #x0407)
  (pci-cfg-pin (lsi53c895a-cfg h) 1)
  (pci-cfg-bar (lsi53c895a-cfg h) 0 +pci-bar-io+ 256)
  (pci-cfg-bar (lsi53c895a-cfg h) 1 +pci-bar-mem32+ 1024)
  (pci-cfg-bar (lsi53c895a-cfg h) 2 +pci-bar-mem32+ 8192)
  (pci-irq-reset (lsi53c895a-pirq h))
  nil)

(defun lsi53c895a-pci-read (h off)
  (declare (type lsi53c895a h) (type u32 off))
  (pci-cfg-read (lsi53c895a-cfg h) off))

(defun lsi53c895a-pci-write (h off v mask)
  (declare (type lsi53c895a h) (type u32 off v mask))
  (pci-cfg-write (lsi53c895a-cfg h) off v mask)
  (pci-irq-command (lsi53c895a-pirq h) (pci-cfg-cmd (lsi53c895a-cfg h)))
  nil)

;;; ==========================================================================================
;;; Part 2: NCR 53C9x / AM53C974 ESP SCSI HBA
;;; ==========================================================================================

;; ESP status bits (reg 4 read, [NCR53C9X] 4.2)
(defconstant +esp-stat-tc+ #x10)
(defconstant +esp-stat-int+ #x80)

;; ESP interrupt status bits (reg 5 read)
(defconstant +esp-intr-fc+ #x08)
(defconstant +esp-intr-bs+ #x10)
(defconstant +esp-intr-dc+ #x20)
(defconstant +esp-intr-ic+ #x40)
(defconstant +esp-intr-rst+ #x80)

;; ESP commands (reg 3, low 7 bits; bit 7 = DMA)
(defconstant +esp-cmd-nop+ #x00)
(defconstant +esp-cmd-flush+ #x01)
(defconstant +esp-cmd-rst-chip+ #x02)
(defconstant +esp-cmd-rst-bus+ #x03)
(defconstant +esp-cmd-ti+ #x10)
(defconstant +esp-cmd-iccs+ #x11)
(defconstant +esp-cmd-msgacc+ #x12)
(defconstant +esp-cmd-setatn+ #x1A)
(defconstant +esp-cmd-sela+ #x41)
(defconstant +esp-cmd-sel+ #x42)
(defconstant +esp-cmd-selas+ #x43)
(defconstant +esp-cmd-ensel+ #x44)

(defconstant +rf-esp-cmd+ 0)

(defstruct (esp53c9x (:include dev))
  ;; Transfer counter (24-bit: TCL, TCM, TCH)
  (tc-load 0 :type u32)
  (tc-cur 0 :type u32)
  ;; Control / status registers
  (cmd 0 :type u8)
  (rstat 0 :type u8)
  (wbusid 0 :type u8)
  (rintr 0 :type u8)
  (wsel 0 :type u8)
  (rseq 0 :type u8)
  (wsyntp 0 :type u8)
  (wsyno 0 :type u8)
  (cfg1 0 :type u8)
  (wccf 0 :type u8)
  (wtest 0 :type u8)
  (cfg2 0 :type u8)
  (cfg3 0 :type u8)
  (cfg4 0 :type u8)
  ;; 16-byte FIFO
  (fifo (make-array 16 :element-type 'u8 :initial-element 0) :type (simple-array u8 (16)))
  (fifo-head 0 :type u32)
  (fifo-cnt 0 :type u32)
  ;; Active target, pending DMA selection mode (0=none, 1=SEL, 2=SELA, 3=SELAS), & CDB buffer
  (cur-id #xFF :type u8)
  (dma-sel 0 :type u8)
  (cdb (make-array 16 :element-type 'u8 :initial-element 0) :type (simple-array u8 (16)))
  ;; 8 attached targets
  (t0 (make-scsi-target) :type scsi-target)
  (t1 (make-scsi-target) :type scsi-target)
  (t2 (make-scsi-target) :type scsi-target)
  (t3 (make-scsi-target) :type scsi-target)
  (t4 (make-scsi-target) :type scsi-target)
  (t5 (make-scsi-target) :type scsi-target)
  (t6 (make-scsi-target) :type scsi-target)
  (t7 (make-scsi-target) :type scsi-target))

(defun esp-target (e id)
  (declare (type esp53c9x e) (type u32 id))
  (case (logand id 7)
    (0 (esp53c9x-t0 e)) (1 (esp53c9x-t1 e)) (2 (esp53c9x-t2 e)) (3 (esp53c9x-t3 e))
    (4 (esp53c9x-t4 e)) (5 (esp53c9x-t5 e)) (6 (esp53c9x-t6 e)) (t (esp53c9x-t7 e))))

(defun esp53c9x-attach (e id m block-size pdt)
  (declare (type esp53c9x e) (type blk m) (type u32 id block-size pdt))
  (when (< id 8)
    (scsi-target-attach (esp-target e id) m block-size pdt))
  nil)

(defun esp-fifo-clear (e)
  (declare (type esp53c9x e))
  (setf (esp53c9x-fifo-head e) 0 (esp53c9x-fifo-cnt e) 0)
  nil)

(defun esp-fifo-push (e b)
  (declare (type esp53c9x e) (type u32 b))
  (when (< (esp53c9x-fifo-cnt e) 16)
    (let ((tail (logand (+ (esp53c9x-fifo-head e) (esp53c9x-fifo-cnt e)) 15)))
      (declare (type u32 tail))
      (setf (aref (esp53c9x-fifo e) tail) (logand b #xFF)
            (esp53c9x-fifo-cnt e) (+ (esp53c9x-fifo-cnt e) 1))))
  nil)

(defun esp-fifo-pop (e)
  (declare (type esp53c9x e))
  (if (= (esp53c9x-fifo-cnt e) 0)
      0
      (let ((b (aref (esp53c9x-fifo e) (esp53c9x-fifo-head e))))
        (declare (type u8 b))
        (setf (esp53c9x-fifo-head e) (logand (+ (esp53c9x-fifo-head e) 1) 15)
              (esp53c9x-fifo-cnt e) (- (esp53c9x-fifo-cnt e) 1))
        b)))

(defun esp-raise-irq (e intr phase seq)
  (declare (type esp53c9x e) (type u32 intr phase seq))
  (setf (esp53c9x-rintr e) (logior (esp53c9x-rintr e) (logand intr #xFF))
        (esp53c9x-rseq e) (logand seq #x07)
        (esp53c9x-rstat e) (logior (logand (esp53c9x-rstat e) #x78) +esp-stat-int+ (logand phase 7))
        (dev-irq e) 1)
  nil)

(defun esp-rintr-read (e)
  "Reading RINTR clears RINTR, RSEQ, and RSTAT.INT ([NCR53C9X] 4.2.5)."
  (declare (type esp53c9x e))
  (let ((v (esp53c9x-rintr e)))
    (declare (type u8 v))
    (setf (esp53c9x-rintr e) 0
          (esp53c9x-rseq e) 0
          (esp53c9x-rstat e) (logand (esp53c9x-rstat e) (logxor #xFF +esp-stat-int+))
          (dev-irq e) 0)
    v))

(defun esp-exec-select (e with-atn dma mode)
  "Select target on ESP; when DMA is non-zero, defer CDB fetch until ESP53C9X-DMA-STEP."
  (declare (type esp53c9x e) (type u32 with-atn dma mode))
  (let ((id (logand (esp53c9x-wbusid e) 7)))
    (declare (type u32 id))
    (if (= (scsi-target-present (esp-target e id)) 0)
        (progn
          (esp-fifo-clear e)
          (setf (esp53c9x-dma-sel e) 0)
          (esp-raise-irq e +esp-intr-dc+ 0 0))
        (if (/= dma 0)
            (setf (esp53c9x-cur-id e) id
                  (esp53c9x-dma-sel e) (logand mode #xFF))
            (let ((tgt (esp-target e id)) (n 0))
              (declare (type u32 n))
              (setf (esp53c9x-cur-id e) id
                    (esp53c9x-dma-sel e) 0)
              (when (and (= with-atn 1) (> (esp53c9x-fifo-cnt e) 0))
                (esp-fifo-pop e))                           ; discard IDENTIFY message byte
              (dotimes (i 16) (setf (aref (esp53c9x-cdb e) i) 0))
              (loop while (and (> (esp53c9x-fifo-cnt e) 0) (< n 16))
                    do (setf (aref (esp53c9x-cdb e) n) (esp-fifo-pop e) n (+ n 1)))
              (scsi-exec-cdb tgt (esp53c9x-cdb e) n)
              (let ((ph (cond ((= (scsi-target-dir tgt) +scsi-dir-in+) +scsi-phase-din+)
                              ((= (scsi-target-dir tgt) +scsi-dir-out+) +scsi-phase-dout+)
                              (t +scsi-phase-stat+))))
                (declare (type u32 ph))
                (esp-raise-irq e (logior +esp-intr-fc+ +esp-intr-bs+) ph 4))))))
  nil)

(defun esp53c9x-dma-step (e dma-pa)
  "Perform ESP DMA transfer between target and physical address DMA-PA for TC-CUR bytes."
  (declare (type esp53c9x e) (type u64 dma-pa))
  (when (< (esp53c9x-cur-id e) 8)
    (let* ((tgt (esp-target e (esp53c9x-cur-id e)))
           (cnt (if (= (esp53c9x-tc-cur e) 0) 65536 (esp53c9x-tc-cur e))))
      (declare (type u32 cnt))
      (cond ((/= (esp53c9x-dma-sel e) 0)
             ;; Complete deferred DMA SELECT / SELA / SELAS: fetch IDENTIFY (if ATN) + CDB from DMA
             (let ((mode (esp53c9x-dma-sel e)) (n 0) (start 0))
               (declare (type u32 mode n start))
               (setf (esp53c9x-dma-sel e) 0)
               (dotimes (i 16) (setf (aref (esp53c9x-cdb e) i) 0))
               (when (/= mode 1)                            ; SELA / SELAS: consume IDENTIFY byte
                 (if (> (esp53c9x-fifo-cnt e) 0)
                     (esp-fifo-pop e)
                     (when (> cnt 0) (setq start 1))))
               (loop while (and (> (esp53c9x-fifo-cnt e) 0) (< n 16))
                     do (setf (aref (esp53c9x-cdb e) n) (esp-fifo-pop e) n (+ n 1)))
               (let ((i start))
                 (declare (type u32 i))
                 (loop while (and (< i cnt) (< n 16))
                       do (setf (aref (esp53c9x-cdb e) n) (dev-dma-read8 (+ dma-pa i))
                                n (+ n 1) i (+ i 1))))
               (setf (esp53c9x-tc-cur e) 0
                     (esp53c9x-rstat e) (logior (esp53c9x-rstat e) +esp-stat-tc+))
               (if (and (= mode 3) (= n 0))
                   ;; SELAS with only IDENTIFY byte: stop in CMD phase awaiting CDB via TI
                   (esp-raise-irq e (logior +esp-intr-fc+ +esp-intr-bs+) +scsi-phase-cmd+ 1)
                   (progn
                     (scsi-exec-cdb tgt (esp53c9x-cdb e) n)
                     (let ((ph (cond ((= (scsi-target-dir tgt) +scsi-dir-in+) +scsi-phase-din+)
                                     ((= (scsi-target-dir tgt) +scsi-dir-out+) +scsi-phase-dout+)
                                     (t +scsi-phase-stat+))))
                       (declare (type u32 ph))
                       (esp-raise-irq e (logior +esp-intr-fc+ +esp-intr-bs+) ph 4))))))
            ((= (logand (esp53c9x-rstat e) 7) +scsi-phase-cmd+)
             ;; DMA Transfer Information during CMD phase (after SELAS): fetch CDB
             (let ((n (min cnt 16)))
               (declare (type u32 n))
               (dotimes (i 16) (setf (aref (esp53c9x-cdb e) i) 0))
               (dotimes (i n) (setf (aref (esp53c9x-cdb e) i) (dev-dma-read8 (+ dma-pa i))))
               (setf (esp53c9x-tc-cur e) (if (>= cnt n) (- cnt n) 0))
               (when (= (esp53c9x-tc-cur e) 0)
                 (setf (esp53c9x-rstat e) (logior (esp53c9x-rstat e) +esp-stat-tc+)))
               (scsi-exec-cdb tgt (esp53c9x-cdb e) n)
               (let ((ph (cond ((= (scsi-target-dir tgt) +scsi-dir-in+) +scsi-phase-din+)
                               ((= (scsi-target-dir tgt) +scsi-dir-out+) +scsi-phase-dout+)
                               (t +scsi-phase-stat+))))
                 (declare (type u32 ph))
                 (esp-raise-irq e +esp-intr-bs+ ph 0))))
            (t
             (cond ((= (scsi-target-dir tgt) +scsi-dir-in+)
                    (let ((n (min cnt (scsi-target-xfer-len tgt))))
                      (declare (type u32 n))
                      (dotimes (i n) (dev-dma-write8 (+ dma-pa i) (scsi-read-byte tgt)))
                      (setf (esp53c9x-tc-cur e) (if (>= cnt n) (- cnt n) 0))))
                   ((= (scsi-target-dir tgt) +scsi-dir-out+)
                    (let ((n (min cnt (scsi-target-xfer-len tgt))))
                      (declare (type u32 n))
                      (dotimes (i n) (scsi-write-byte tgt (dev-dma-read8 (+ dma-pa i))))
                      (when (= (scsi-target-xfer-len tgt) 0) (scsi-complete-write tgt))
                      (setf (esp53c9x-tc-cur e) (if (>= cnt n) (- cnt n) 0)))))
             (when (= (esp53c9x-tc-cur e) 0)
               (setf (esp53c9x-rstat e) (logior (esp53c9x-rstat e) +esp-stat-tc+)))
             (let ((ph (cond ((= (scsi-target-dir tgt) +scsi-dir-in+) +scsi-phase-din+)
                             ((= (scsi-target-dir tgt) +scsi-dir-out+) +scsi-phase-dout+)
                             (t +scsi-phase-stat+))))
               (declare (type u32 ph))
               (esp-raise-irq e +esp-intr-bs+ ph 0))))))
  nil)

(defun esp-cmd-write (e v)
  (declare (type esp53c9x e) (type u8 v))
  (let ((op (logand v #x7F)) (dma (logbitp 7 v)))
    (declare (type u32 op))
    (when dma
      (setf (esp53c9x-tc-cur e) (esp53c9x-tc-load e)
            (esp53c9x-rstat e) (logand (esp53c9x-rstat e) (logxor #xFF +esp-stat-tc+))))
    (case op
      (#x00 nil)                                            ; NOP
      (#x01 (esp-fifo-clear e))                             ; FLUSH FIFO
      (#x02 (esp53c9x-reset e))                             ; RESET CHIP
      (#x03                                                 ; RESET BUS
       (esp-fifo-clear e)
       (setf (esp53c9x-cur-id e) #xFF (esp53c9x-dma-sel e) 0)
       (unless (logbitp 6 (esp53c9x-cfg1 e))                ; SCSI Reset Reporting Disable
         (esp-raise-irq e +esp-intr-rst+ 0 0)))
      (#x10                                                 ; Transfer Information (TI)
       (when (< (esp53c9x-cur-id e) 8)
         (let ((tgt (esp-target e (esp53c9x-cur-id e))))
           (unless dma
             (cond ((= (scsi-target-dir tgt) +scsi-dir-in+)
                    (loop while (and (< (esp53c9x-fifo-cnt e) 16) (> (scsi-target-xfer-len tgt) 0))
                          do (esp-fifo-push e (scsi-read-byte tgt))))
                   ((= (scsi-target-dir tgt) +scsi-dir-out+)
                    (loop while (and (> (esp53c9x-fifo-cnt e) 0) (> (scsi-target-xfer-len tgt) 0))
                          do (scsi-write-byte tgt (esp-fifo-pop e)))
                    (when (= (scsi-target-xfer-len tgt) 0) (scsi-complete-write tgt))))
             (let ((ph (cond ((= (scsi-target-dir tgt) +scsi-dir-in+) +scsi-phase-din+)
                             ((= (scsi-target-dir tgt) +scsi-dir-out+) +scsi-phase-dout+)
                             (t +scsi-phase-stat+))))
               (declare (type u32 ph))
               (esp-raise-irq e +esp-intr-bs+ ph 0))))))
      (#x11                                                 ; Initiator Command Complete Sequence (ICCS)
       (when (< (esp53c9x-cur-id e) 8)
         (let ((tgt (esp-target e (esp53c9x-cur-id e))))
           (esp-fifo-clear e)
           (esp-fifo-push e (scsi-target-status tgt))
           (esp-fifo-push e 0)                              ; Command Complete message
           (esp-raise-irq e +esp-intr-fc+ +scsi-phase-min+ 0))))
      (#x12                                                 ; Message Accepted (MSGACC)
       (setf (esp53c9x-cur-id e) #xFF (esp53c9x-dma-sel e) 0)
       (esp-raise-irq e +esp-intr-dc+ 0 0))
      (#x1A nil)                                            ; SET ATN
      (#x41 (esp-exec-select e 0 (if dma 1 0) 1))           ; Select without ATN
      (#x42 (esp-exec-select e 1 (if dma 1 0) 2))           ; Select with ATN
      (#x43 (esp-exec-select e 1 (if dma 1 0) 3))           ; Select with ATN & Stop
      (#x44 nil)                                            ; Enable Selection/Reselection
      (t (dev-refuse e +rf-esp-cmd+ "esp53c9x: unsupported command " (hex v 2))
         (esp-raise-irq e +esp-intr-ic+ (logand (esp53c9x-rstat e) 7) 0))))
  nil)

(defdevice esp53c9x :size #x10 :width 8 :state (esp53c9x e :declared t) :rest 0)
(defdevreg esp53c9x tcl    #x00 :keep 0 :read (ldb (byte 8 0) (esp53c9x-tc-cur e))
  :write ((setf (esp53c9x-tc-load e) (dpb v (byte 8 0) (esp53c9x-tc-load e)))))
(defdevreg esp53c9x tcm    #x01 :keep 0 :read (ldb (byte 8 8) (esp53c9x-tc-cur e))
  :write ((setf (esp53c9x-tc-load e) (dpb v (byte 8 8) (esp53c9x-tc-load e)))))
(defdevreg esp53c9x fifo   #x02 :keep 0 :read (esp-fifo-pop e) :read-acts t
  :write ((esp-fifo-push e v)))
(defdevreg esp53c9x cmd    #x03 :write ((esp-cmd-write e v)))
(defdevreg esp53c9x rstat  #x04 :access :ro)
(defdevreg esp53c9x wbusid #x04 :access :wo :keep #x07)
(defdevreg esp53c9x rintr  #x05 :access :ro :slot t :read (esp-rintr-read e) :read-acts t)
(defdevreg esp53c9x wsel   #x05 :access :wo)
(defdevreg esp53c9x rseq   #x06 :access :ro)
(defdevreg esp53c9x wsyntp #x06 :access :wo)
(defdevreg esp53c9x rflags #x07 :access :ro :read (logand (esp53c9x-fifo-cnt e) #x1F))
(defdevreg esp53c9x wsyno  #x07 :access :wo)
(defdevreg esp53c9x cfg1   #x08)
(defdevreg esp53c9x wccf   #x09 :access :wo)
(defdevreg esp53c9x wtest  #x0A :access :wo)
(defdevreg esp53c9x cfg2   #x0B)
(defdevreg esp53c9x cfg3   #x0C)
(defdevreg esp53c9x tch    #x0E :keep 0 :read (ldb (byte 8 16) (esp53c9x-tc-cur e))
  :write ((setf (esp53c9x-tc-load e) (dpb v (byte 8 16) (esp53c9x-tc-load e)))))
(defdevreg esp53c9x rstat2 #x0F :access :ro :read 0)
(defdevreg esp53c9x cfg4   #x0F :access :wo)

(define-device-access esp53c9x)

(defun esp53c9x-reset (e)
  (declare (type esp53c9x e))
  (dev-reset e)
  (esp53c9x-registers-reset e)
  (esp-fifo-clear e)
  (setf (esp53c9x-tc-load e) 0 (esp53c9x-tc-cur e) 0 (esp53c9x-cur-id e) #xFF (esp53c9x-dma-sel e) 0)
  nil)
