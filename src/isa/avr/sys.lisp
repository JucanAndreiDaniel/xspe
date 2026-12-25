;;;; sys.lisp - AVR address-space hooks (Flash/SRAM/EEPROM), I/O & extended I/O space, SPM and SLEEP.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AVRISAM] chapters 2-5 and ATmega/XMEGA datasheets:
;;;;   - Overridable notinline hooks for Flash, SRAM, EEPROM, standard I/O (#x00..#x3F),
;;;;     and extended I/O (#x60..#x1FF) so board/MCU models can attach peripherals.
;;;;   - Standard I/O architectural registers: EECR (#x1F), EEDR (#x20), EEARL (#x21),
;;;;     EEARH (#x22), SMCR (#x33), MCUCR (#x35, with 4-cycle IVCE->IVSEL sequence),
;;;;     SPMCSR (#x37), RAMPD (#x38), RAMPX (#x39), RAMPY (#x3A), RAMPZ (#x3B),
;;;;     EIND (#x3C), SPL (#x3D), SPH (#x3E), SREG (#x3F, with 1-insn I=0->1 delay).
;;;;   - SPM page-buffer load, page erase and page write via SPMCSR in system mode.
;;;;   - SLEEP halts CPU until enabled IRQ when SMCR.SE=1 in system mode.

(in-package :isa.avr)

;;; ---- Overridable address-space hooks (Flash, SRAM, EEPROM, I/O, Ext I/O) ---

(declaim (notinline avr-flash-read8-hook avr-flash-write8-hook
                    avr-sram-read-hook avr-sram-write-hook
                    avr-eeprom-read-hook avr-eeprom-write-hook
                    avr-io-read-hook avr-io-write-hook
                    avr-ext-io-read-hook avr-ext-io-write-hook))

(defun avr-flash-read8-hook (byte-addr)
  "Default flash byte read hook (flat memory #x000000..#x7FFFFF)."
  (declare (type (unsigned-byte 32) byte-addr))
  (with-isa (avr) (mem 8 (logand byte-addr #x7FFFFF))))

(defun avr-flash-write8-hook (byte-addr val)
  "Default flash byte write hook (flat memory #x000000..#x7FFFFF)."
  (declare (type (unsigned-byte 32) byte-addr) (type (unsigned-byte 8) val))
  (with-isa (avr) (set-mem 8 (logand byte-addr #x7FFFFF) val))
  0)

(defun avr-sram-read-hook (cpu addr)
  "Default SRAM byte read hook (flat memory +avr-data-base+ + addr)."
  (declare (type avr cpu) (type (unsigned-byte 32) addr) (ignorable cpu))
  (with-isa (avr) (mem 8 (+ +avr-data-base+ (logand addr #xFFFFFF)))))

(defun avr-sram-write-hook (cpu addr val)
  "Default SRAM byte write hook (flat memory +avr-data-base+ + addr)."
  (declare (type avr cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) val)
           (ignorable cpu))
  (with-isa (avr) (set-mem 8 (+ +avr-data-base+ (logand addr #xFFFFFF)) val))
  0)

(defun avr-eeprom-read-hook (cpu addr)
  "Default on-chip EEPROM read hook (4 KiB array)."
  (declare (type avr cpu) (type (unsigned-byte 16) addr))
  (aref (avr-eeprom cpu) (logand addr #x0FFF)))

(defun avr-eeprom-write-hook (cpu addr val)
  "Default on-chip EEPROM write hook (4 KiB array)."
  (declare (type avr cpu) (type (unsigned-byte 16) addr) (type (unsigned-byte 8) val))
  (setf (aref (avr-eeprom cpu) (logand addr #x0FFF)) val)
  0)

(defun avr-io-read-hook (cpu io-addr)
  "Default standard I/O (#x00..#x3F) peripheral read hook."
  (declare (type avr cpu) (type (unsigned-byte 8) io-addr))
  (aref (avr-io cpu) (logand io-addr #x3F)))

(defun avr-io-write-hook (cpu io-addr val)
  "Default standard I/O (#x00..#x3F) peripheral write hook."
  (declare (type avr cpu) (type (unsigned-byte 8) io-addr val))
  (setf (aref (avr-io cpu) (logand io-addr #x3F)) val)
  0)

(defun avr-ext-io-read-hook (cpu data-addr)
  "Default extended I/O (#x60..#x1FF) peripheral read hook."
  (declare (type avr cpu) (type (unsigned-byte 32) data-addr))
  (if (and (>= data-addr #x60) (< data-addr #x200))
      (aref (avr-io-ext cpu) (- data-addr #x60))
      0))

(defun avr-ext-io-write-hook (cpu data-addr val)
  "Default extended I/O (#x60..#x1FF) peripheral write hook."
  (declare (type avr cpu) (type (unsigned-byte 32) data-addr) (type (unsigned-byte 8) val))
  (when (and (>= data-addr #x60) (< data-addr #x200))
    (setf (aref (avr-io-ext cpu) (- data-addr #x60)) val))
  0)

;;; ---- Program flash and EEPROM accessors ------------------------------------

(defun avr-flash-read8 (byte-addr)
  (declare (type (unsigned-byte 32) byte-addr))
  (avr-flash-read8-hook byte-addr))

(defun avr-flash-write8 (byte-addr val)
  (declare (type (unsigned-byte 32) byte-addr) (type (unsigned-byte 8) val))
  (avr-flash-write8-hook byte-addr val)
  0)

(defun avr-flash-read16 (word-addr)
  (declare (type (unsigned-byte 32) word-addr))
  (let* ((ba (logand (ash word-addr 1) #x7FFFFE))
         (lo (avr-flash-read8-hook ba))
         (hi (avr-flash-read8-hook (+ ba 1))))
    (logior lo (ash hi 8))))

(defun avr-flash-write16 (word-addr val)
  (declare (type (unsigned-byte 32) word-addr) (type (unsigned-byte 16) val))
  (let ((ba (logand (ash word-addr 1) #x7FFFFE)))
    (avr-flash-write8-hook ba (bit-field val 0 8))
    (avr-flash-write8-hook (+ ba 1) (bit-field val 8 8)))
  0)

(defun avr-eeprom-read (cpu addr)
  (declare (type avr cpu) (type (unsigned-byte 16) addr))
  (avr-eeprom-read-hook cpu addr))

(defun avr-eeprom-write (cpu addr val)
  (declare (type avr cpu) (type (unsigned-byte 16) addr) (type (unsigned-byte 8) val))
  (avr-eeprom-write-hook cpu addr val)
  0)

;;; ---- EEPROM controller & MCUCR write helpers -------------------------------

(defun avr-write-eecr (cpu val)
  "Handle write to EECR (#x1F): EERE triggers read, EEMPE arms 4-cycle write window, EEPE writes."
  (declare (type avr cpu) (type (unsigned-byte 8) val))
  (when (/= (logand val +eecr-eempe+) 0)
    (setf (avr-eempe-cnt cpu) 4))
  (when (/= (logand val +eecr-eere+) 0)
    (setf (avr-eedr cpu) (avr-eeprom-read-hook cpu (avr-eear cpu))))
  (when (and (/= (logand val +eecr-eepe+) 0) (> (avr-eempe-cnt cpu) 0))
    (avr-eeprom-write-hook cpu (avr-eear cpu) (avr-eedr cpu))
    (setf (avr-eempe-cnt cpu) 0))
  ;; EERE and EEPE self-clear immediately upon completion
  (setf (avr-eecr cpu) (logand val #xFC))
  0)

(defun avr-write-mcucr (cpu val)
  "Handle write to MCUCR (#x35) with ATmega timed IVCE->IVSEL sequence."
  (declare (type avr cpu) (type (unsigned-byte 8) val))
  (cond
    ((/= (logand val +mcucr-ivce+) 0)
     ;; Arm 4-cycle window; IVSEL is held unchanged while IVCE is written 1
     (setf (avr-ivce-cnt cpu) 4
           (avr-mcucr cpu) (logior (logand val #xFD) (logand (avr-mcucr cpu) +mcucr-ivsel+))))
    ((> (avr-ivce-cnt cpu) 0)
     ;; Within 4 cycles with IVCE=0: update IVSEL and close window
     (setf (avr-ivce-cnt cpu) 0
           (avr-mcucr cpu) (logand val #xFE)))
    (t
     ;; Outside IVCE window: keep existing IVSEL bit
     (setf (avr-mcucr cpu) (logior (logand val #xFC) (logand (avr-mcucr cpu) +mcucr-ivsel+)))))
  0)

;;; ---- Standard I/O (#x00..#x3F) dispatch generated via macro ----------------

(defmacro def-avr-io-dispatch (entries)
  "Generate AVR-IO-READ and AVR-IO-WRITE from ((io-addr read-form write-form) ...)."
  `(progn
     (defsemantics avr avr-io-read ((io-addr (unsigned-byte 8)))
       "Read 8-bit I/O register IO-ADDR (0..63)."
       (let ((a (logand io-addr #x3F)))
         (case a
           ,@(loop for e in entries collect `(,(first e) ,(second e)))
           (t (avr-io-read-hook cpu a)))))

     (defsemantics avr avr-io-write ((io-addr (unsigned-byte 8)) (val (unsigned-byte 8)))
       "Write 8-bit I/O register IO-ADDR (0..63)."
       (let ((a (logand io-addr #x3F)) (v (wrap 8 val)))
         (case a
           ,@(loop for e in entries collect `(,(first e) ,(third e)))
           (t (avr-io-write-hook cpu a v))))
       nil)))

(def-avr-io-dispatch
  ((#x1F (avr-eecr cpu)              (avr-write-eecr cpu v))
   (#x20 (avr-eedr cpu)              (setf (avr-eedr cpu) v))
   (#x21 (bit-field (avr-eear cpu) 0 8)
         (setf (avr-eear cpu) (logior (logand (avr-eear cpu) #xFF00) v)))
   (#x22 (bit-field (avr-eear cpu) 8 8)
         (setf (avr-eear cpu) (logior (ash (logand v #x0F) 8) (logand (avr-eear cpu) #x00FF))))
   (#x33 (avr-smcr cpu)              (setf (avr-smcr cpu) v))
   (#x35 (avr-mcucr cpu)             (avr-write-mcucr cpu v))
   (#x37 (avr-spmcsr cpu)            (setf (avr-spmcsr cpu) v))
   (#x38 (reg rampd)                 (set-reg rampd v))
   (#x39 (reg rampx)                 (set-reg rampx v))
   (#x3A (reg rampy)                 (set-reg rampy v))
   (#x3B (reg rampz)                 (set-reg rampz v))
   (#x3C (reg eind)                  (set-reg eind v))
   (#x3D (bit-field (reg sp) 0 8)    (set-reg sp (logior (logand (reg sp) #xFF00) v)))
   (#x3E (bit-field (reg sp) 8 8)    (set-reg sp (logior (ash v 8) (logand (reg sp) #x00FF))))
   (#x3F (reg sreg)
         (progn
           (when (and (= (bit-at (reg sreg) 7) 0) (= (bit-at v 7) 1))
             (setf (avr-sei-delay cpu) 1))
           (set-reg sreg v)))))

;;; ---- Full AVR Data Address Space (GPRs, I/O, Extended I/O, SRAM) -----------

(defsemantics avr avr-data-read ((addr (unsigned-byte 32)))
  "Read 8-bit value from AVR data address space."
  (with-isa (avr)
    (let ((a (logand addr #xFFFFFF)))
      (feature-case
        (:tiny
         (if (< a #x40)
             (avr-io-read cpu (wrap 8 a))
             (avr-sram-read-hook cpu a)))
        (t
         (cond ((< a #x20) (reg gpr a))
               ((< a #x60) (avr-io-read cpu (wrap 8 (- a #x20))))
               ((< a #x200) (avr-ext-io-read-hook cpu a))
               (t (avr-sram-read-hook cpu a))))))))

(defsemantics avr avr-data-write ((addr (unsigned-byte 32)) (val (unsigned-byte 8)))
  "Write 8-bit value to AVR data address space."
  (with-isa (avr)
    (let ((a (logand addr #xFFFFFF)) (v (wrap 8 val)))
      (feature-case
        (:tiny
         (if (< a #x40)
             (avr-io-write cpu (wrap 8 a) v)
             (avr-sram-write-hook cpu a v)))
        (t
         (cond ((< a #x20) (set-reg gpr a v))
               ((< a #x60) (avr-io-write cpu (wrap 8 (- a #x20)) v))
               ((< a #x200) (avr-ext-io-write-hook cpu a v))
               (t (avr-sram-write-hook cpu a v)))))))
  nil)

;;; ---- Pointer pair, stack, 2-word fetch and skip helpers --------------------

(defun avr-pair-read (cpu lo-reg)
  "Read 16-bit little-endian register pair r[LO-REG+1]:r[LO-REG]."
  (declare (type avr cpu) (type (unsigned-byte 8) lo-reg))
  (logior (aref (avr-r cpu) lo-reg)
          (ash (aref (avr-r cpu) (+ lo-reg 1)) 8)))

(defun avr-pair-write (cpu lo-reg val)
  "Write 16-bit little-endian register pair r[LO-REG+1]:r[LO-REG]."
  (declare (type avr cpu) (type (unsigned-byte 8) lo-reg) (type (unsigned-byte 16) val))
  (setf (aref (avr-r cpu) lo-reg) (bit-field val 0 8))
  (setf (aref (avr-r cpu) (+ lo-reg 1)) (bit-field val 8 8))
  nil)

(defun avr-push8 (cpu val)
  "Push one byte onto the stack (post-decrement SP, [AVRISAM] PUSH)."
  (declare (type avr cpu) (type (unsigned-byte 8) val))
  (let ((sp (avr-sp cpu)))
    (avr-data-write cpu sp val)
    (setf (avr-sp cpu) (wrap 16 (- sp 1))))
  nil)

(defun avr-pop8 (cpu)
  "Pop one byte from the stack (pre-increment SP, [AVRISAM] POP)."
  (declare (type avr cpu))
  (let ((sp (wrap 16 (+ (avr-sp cpu) 1))))
    (setf (avr-sp cpu) sp)
    (avr-data-read cpu sp)))

(defun avr-push-pc (cpu ret-pc)
  "Push return word address onto stack (low byte first, [AVRISAM] CALL/RCALL)."
  (declare (type avr cpu) (type (unsigned-byte 32) ret-pc))
  (avr-push8 cpu (bit-field ret-pc 0 8))
  (avr-push8 cpu (bit-field ret-pc 8 8))
  (with-isa (avr)
    (feature-case
      (:eind (avr-push8 cpu (bit-field ret-pc 16 6)))
      (t nil)))
  nil)

(defsemantics avr avr-pop-pc ()
  "Pop return word address from stack (high byte first, [AVRISAM] RET/RETI)."
  (with-isa (avr)
    (feature-case
      (:eind
       (let* ((b2 (avr-pop8 cpu))
              (b1 (avr-pop8 cpu))
              (b0 (avr-pop8 cpu)))
         (logior (ash (logand b2 #x3F) 16) (ash b1 8) b0)))
      (t
       (let* ((b1 (avr-pop8 cpu))
              (b0 (avr-pop8 cpu)))
         (logior (ash b1 8) b0))))))

(defun avr-next-word (cpu)
  "Fetch the extension word of a 32-bit instruction at npc and advance npc by 1 word."
  (declare (type avr cpu))
  (let* ((at (avr-npc cpu))
         (w (avr-flash-read16 at)))
    (setf (avr-npc cpu) (wrap 22 (+ at 1)))
    w))

(defun avr-two-word-p (word)
  "True if 16-bit opcode WORD is the first word of a 2-word instruction (JMP, CALL, LDS, STS)."
  (declare (type (unsigned-byte 16) word))
  (with-isa (avr)
    (feature-case
      (:tiny nil)
      (t (or (= (logand word #xFE0C) #x940C)
             (= (logand word #xFC0F) #x9000))))))

(defun avr-skip-next (cpu)
  "Skip the instruction at npc (1 word, or 2 words for JMP/CALL/LDS/STS)."
  (declare (type avr cpu))
  (let* ((at (avr-npc cpu))
         (w (avr-flash-read16 at))
         (len (if (avr-two-word-p w) 2 1)))
    (setf (avr-npc cpu) (wrap 22 (+ at len))))
  nil)

;;; ---- System-mode SPM (Store Program Memory) and SLEEP helpers --------------

(defun avr-do-spm (cpu)
  "Execute SPM using SPMCSR in system mode (sys-mode=1), or raise :spm in user/unit mode."
  (declare (type avr cpu))
  (if (= (avr-sys-mode cpu) 0)
      (with-isa (avr) (raise :spm))
      (let* ((csr (avr-spmcsr cpu))
             (zaddr (logior (ash (avr-rampz cpu) 16) (avr-pair-read cpu 30)))
             (page-base (logand zaddr #x7FFF00))
             (buf (avr-spm-buf cpu)))
        (declare (type (unsigned-byte 8) csr)
                 (type (unsigned-byte 32) zaddr page-base))
        (when (/= (logand csr +spmcsr-spmen+) 0)
          (cond
            ((/= (logand csr +spmcsr-pgers+) 0)
             ;; Erase 256-byte (128-word) flash page to #xFF
             (dotimes (i 256)
               (avr-flash-write8-hook (+ page-base i) #xFF)))
            ((/= (logand csr +spmcsr-pgwrt+) 0)
             ;; Program 256-byte page buffer into flash and reset buffer to #xFF
             (dotimes (i 256)
               (avr-flash-write8-hook (+ page-base i) (aref buf i))
               (setf (aref buf i) #xFF)))
            (t
             ;; Fill 16-bit word r1:r0 into temporary page buffer at byte offset Z[7:1]<<1
             (let ((off (logand zaddr #xFE)))
               (setf (aref buf off) (aref (avr-r cpu) 0)
                     (aref buf (+ off 1)) (aref (avr-r cpu) 1)))))
          ;; Clear self-programming action bits after SPM completes
          (setf (avr-spmcsr cpu) (logand csr #xE0)))))
  0)

(defun avr-do-sleep (cpu)
  "Execute SLEEP: in system mode halt CPU awaiting enabled IRQ when SMCR.SE=1; else raise :sleep."
  (declare (type avr cpu))
  (if (= (avr-sys-mode cpu) 0)
      (with-isa (avr) (raise :sleep))
      (when (/= (logand (avr-smcr cpu) +smcr-se+) 0)
        (setf (avr-sleeping cpu) 1)))
  0)
