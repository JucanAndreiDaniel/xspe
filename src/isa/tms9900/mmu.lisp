;;;; mmu.lisp - TI TIM99610 (SN74LS610) Memory Mapper & TMS99000 privilege / Macrostore memory routing.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; TI TIM99610 / SN74LS610 Memory Mapper ([TMS9900DM], [TMS99000DM], [TIM99610DM]):
;;;;   - 2 map files (Map File 0 = Supervisor, Map File 1 = User) x 16 page registers
;;;;     (each 4 KiB page: VA[15:12] selects map register 0..15).
;;;;   - Each map register holds a 12-bit physical page frame in bits 11..0, giving
;;;;     a 24-bit physical address: PA = (frame << 12) | VA[11:0] (16 MiB space).
;;;;   - Bit 12 = Write Protect (+map-wp+), Bit 13 = Valid (+map-valid+).
;;;;   - Map file selected by ST.M (bit 7), overridden to Map File 1 for one operand
;;;;     by TMS99000 LDS (source) or LDD (destination).
;;;;   - When TMS99000 is executing inside Macrostore (ms-active=1), instruction/data
;;;;     fetches target the 64 KiB Macrostore space (*tms9900-macrostore*).

(in-package :isa.tms9900)

;;; ---- Privilege & Trap Helpers ----------------------------------------------

(defun tms-user-mode-p (cpu)
  "Non-zero when TMS99000 is running in non-privileged User Mode (sys-mode=1, ST.P=1, not in Macrostore)."
  (declare (type tms9900 cpu))
  (if (and (/= (tms9900-sys-mode cpu) 0)
           (= (tms9900-ms-active cpu) 0)
           (/= (logand (tms9900-st cpu) +st-p+) 0))
      1
      0))

(defun tms-raise-trap2 (cpu cause addr)
  "Record Level-2 trap CAUSE (+trap-mid+, +trap-priv+, +trap-ovf+, +trap-map+) and assert EXC.
Synchronous Level-2 traps are delivered directly by tms9900-step-sys without setting irq-mask bit 2
(avoiding a spurious second Level-2 trap after RTWP)."
  (declare (type tms9900 cpu) (type u8 cause) (type u16 addr))
  (setf (tms9900-trap-cause cpu) cause
        (tms9900-fault-addr cpu) addr
        (tms9900-exc cpu) (case cause
                            (2 +exc-priv+)
                            (4 +exc-map+)
                            (t +exc-mid+)))
  nil)

(defun tms-priv-check (cpu)
  "Return 0 if privileged (or legacy mode); return 1 and raise Privilege Violation in TMS99000 User Mode."
  (declare (type tms9900 cpu))
  (if (/= (tms-user-mode-p cpu) 0)
      (progn (tms-raise-trap2 cpu +trap-priv+ (tms9900-pc cpu)) 1)
      0))

(defun tms-cru-priv-check (cpu bit-addr)
  "Check CRU privilege on TMS99000: User Mode may not access privileged CRU range >= #x0E00."
  (declare (type tms9900 cpu) (type u32 bit-addr))
  (if (and (/= (tms-user-mode-p cpu) 0) (>= (logand bit-addr #xFFF) #xE00))
      (progn (tms-raise-trap2 cpu +trap-priv+ (logand bit-addr #xFFFF)) 1)
      0))

;;; ---- TIM99610 (SN74LS610) Page Mapper --------------------------------------

(defun tms9900-map-set (cpu file page frame wp valid)
  "Configure TIM99610 map register for FILE (0=Sup, 1=User), PAGE (0..15) -> 12-bit FRAME, WP, VALID."
  (declare (type tms9900 cpu) (type u8 file page wp valid) (type u16 frame))
  (let ((idx (logior (ash (logand file 1) 4) (logand page 15)))
        (val (logior (logand frame #x0FFF)
                     (if (/= wp 0) +map-wp+ 0)
                     (if (/= valid 0) +map-valid+ 0))))
    (declare (type u8 idx) (type u16 val))
    (setf (aref (tms9900-map-regs cpu) idx) val))
  nil)

(defun tms9900-map-get (cpu file page)
  "Read TIM99610 map register for FILE (0/1), PAGE (0..15)."
  (declare (type tms9900 cpu) (type u8 file page))
  (aref (tms9900-map-regs cpu) (logior (ash (logand file 1) 4) (logand page 15))))

(defun tms9900-map-enable (cpu on)
  "Enable (ON=1) or disable (ON=0) TIM99610 memory mapping."
  (declare (type tms9900 cpu) (type u8 on))
  (setf (tms9900-mapper-en cpu) (logand on 1))
  nil)

(defun tms-map-translate (cpu va write-p force-file)
  "Translate 16-bit VA through TIM99610 mapper (FORCE-FILE: 0=use ST.M, 1=force Map File 1 for LDS/LDD).
Returns 24-bit PA, or #xFFFFFFFF on mapper fault."
  (declare (type tms9900 cpu) (type u32 va) (type u8 write-p force-file))
  (let* ((a16 (logand va #xFFFF))
         (file (if (or (/= force-file 0) (/= (logand (tms9900-st cpu) +st-m+) 0)) 1 0))
         (page (logand (ash a16 -12) #x0F))
         (entry (aref (tms9900-map-regs cpu) (logior (ash file 4) page))))
    (declare (type u32 a16) (type u8 file page) (type u16 entry))
    ;; Check valid bit & write-protect bit
    (when (or (= (logand entry +map-valid+) 0)
              (and (/= write-p 0) (/= (logand entry +map-wp+) 0)))
      (tms-raise-trap2 cpu +trap-map+ a16)
      (return-from tms-map-translate #xFFFFFFFF))
    (logior (ash (the u32 (logand entry #x0FFF)) 12) (logand a16 #x0FFF))))

;;; ---- System-Mode Memory Access (Macrostore + TIM99610 + Legacy Bus) --------

(defun tms-mem-read8 (cpu va force-file)
  "Read 8-bit byte at VA: Macrostore if ms-active=1, TIM99610 if mapper-en=1, else legacy bus."
  (declare (type tms9900 cpu) (type u32 va) (type u8 force-file))
  (when (/= (tms9900-exc cpu) 0)
    (return-from tms-mem-read8 0))
  (cond
    ((/= (tms9900-ms-active cpu) 0)
     (tms9900-ms-read8 va))
    ((and (/= (tms9900-sys-mode cpu) 0) (/= (tms9900-mapper-en cpu) 0))
     (let ((pa (tms-map-translate cpu va 0 force-file)))
       (declare (type u32 pa))
       (if (= pa #xFFFFFFFF) 0 (tms9900-phys-read8 pa))))
    (t (tms9900-read8 va))))

(defun tms-mem-write8 (cpu va v force-file)
  "Write 8-bit byte V at VA: Macrostore if ms-active=1, TIM99610 if mapper-en=1, else legacy bus."
  (declare (type tms9900 cpu) (type u32 va) (type u8 v force-file))
  (when (/= (tms9900-exc cpu) 0)
    (return-from tms-mem-write8 nil))
  (cond
    ((/= (tms9900-ms-active cpu) 0)
     (tms9900-ms-write8 va v))
    ((and (/= (tms9900-sys-mode cpu) 0) (/= (tms9900-mapper-en cpu) 0))
     (let ((pa (tms-map-translate cpu va 1 force-file)))
       (declare (type u32 pa))
       (when (/= pa #xFFFFFFFF)
         (tms9900-phys-write8 pa v))))
    (t (tms9900-write8 va v)))
  nil)

(defun tms-mem-read16 (cpu va force-file)
  "Read big-endian 16-bit word at word-aligned VA through active memory routing."
  (declare (type tms9900 cpu) (type u32 va) (type u8 force-file))
  (when (/= (tms9900-exc cpu) 0)
    (return-from tms-mem-read16 0))
  (if (and (= (tms9900-ms-active cpu) 0)
           (or (= (tms9900-sys-mode cpu) 0) (= (tms9900-mapper-en cpu) 0)))
      (tms9900-read16 va)
      (let* ((ea (logand va #xFFFE))
             (hi (tms-mem-read8 cpu ea force-file))
             (lo (tms-mem-read8 cpu (+ ea 1) force-file)))
        (declare (type u32 ea) (type u8 hi lo))
        (logior (ash (the u16 hi) 8) lo))))

(defun tms-mem-write16 (cpu va v force-file)
  "Write big-endian 16-bit word V at word-aligned VA through active memory routing."
  (declare (type tms9900 cpu) (type u32 va) (type u16 v) (type u8 force-file))
  (when (/= (tms9900-exc cpu) 0)
    (return-from tms-mem-write16 nil))
  (if (and (= (tms9900-ms-active cpu) 0)
           (or (= (tms9900-sys-mode cpu) 0) (= (tms9900-mapper-en cpu) 0)))
      (tms9900-write16 va v)
      (let ((ea (logand va #xFFFE)))
        (declare (type u32 ea))
        (tms-mem-write8 cpu ea (logand (ash v -8) #xFF) force-file)
        (tms-mem-write8 cpu (+ ea 1) (logand v #xFF) force-file)))
  nil)
