;;;; mmu.lisp - CDC 1700 / Cyber 18 page mapping (APM/PM0/PM1), unprotected bounds (LUB/LLB), and program-protect enforcement.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C1700RM] 3-11, 3-19, 4-6: per-word Program Protect bits, jump-to-protected
;;;;     fault detection, and protected write abort.
;;;;   - [CY18HR] ch. 4 (table 4-12): Cyber 18 page modes APM (0 = absolute),
;;;;     PM0 (1 = page table 0, regs 0..31), PM1 (2 = page table 1, regs 32..63),
;;;;     WPR/RPR 9-bit physical page frame registers, and Lower/Upper Unprotected
;;;;     Bounds registers (LLB/LUB) *(unverified exact 1K vs 2K page offset split)*.

(in-package :isa.cdc16)

(defun cdc16-prot-get (cpu addr)
  "Read per-word program protect bit (0 or 1) for 15-bit word address ADDR."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) addr))
  (let ((x (logand addr #x7FFF)))
    (declare (type (unsigned-byte 32) x))
    (the (unsigned-byte 8) (ldb (byte 1 (logand x 7)) (aref (cdc16-prot cpu) (ash x -3))))))

(defun cdc16-prot-set (cpu addr val)
  "Write per-word program protect bit VAL (0 or 1) for 15-bit word address ADDR."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) val))
  (let* ((x (logand addr #x7FFF))
         (bi (ash x -3))
         (sh (logand x 7))
         (cur (aref (cdc16-prot cpu) bi)))
    (declare (type (unsigned-byte 32) x bi) (type (unsigned-byte 8) sh cur))
    (setf (aref (cdc16-prot cpu) bi)
          (logior (logand cur (logxor #xFF (ash 1 sh)))
                  (ash (logand val 1) sh))))
  nil)

(defun cdc16-translate (cpu addr)
  "Translate logical 16-bit word address ADDR through Cyber 18 PM0/PM1 page registers when active.
In APM (pmode=0), returns (wrap 16 addr). In PM0/PM1, bits 14..10 select one of 32 page
registers (0..31 for PM0, 32..63 for PM1) giving a 9-bit physical frame + 10-bit offset."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) addr))
  (let ((pm (cdc16-pmode cpu)))
    (declare (type (unsigned-byte 8) pm))
    (if (= pm 0)
        (the (unsigned-byte 32) (logand addr #xFFFF))
        (let* ((base (if (= pm 1) 0 32))
               (slot (+ base (logand (ash addr -10) 31)))
               (frame (logand (aref (cdc16-page cpu) slot) #x1FF)))
          (declare (type (unsigned-byte 32) base slot frame))
          (the (unsigned-byte 32) (logior (ash frame 10) (logand addr #x3FF)))))))

(defun cdc16-bounds-ok-p (cpu addr)
  "Check Cyber 18 LLB/LUB unprotected bounds when PROGRAM PROTECT is active and PC is unprotected.
Returns 1 if allowed, 0 if out-of-bounds (sets pfault and asserts IRQ 0 when prot-irq=1)."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) addr))
  (let ((unprot (and (/= (logand (cdc16-keys cpu) +key-protect+) 0)
                     (= (cdc16-prot-get cpu (cdc16-pc cpu)) 0)))
        (lo (cdc16-llb cpu))
        (hi (cdc16-lub cpu))
        (a (logand addr #xFFFF)))
    (declare (type (unsigned-byte 32) lo hi a))
    (if (and unprot (or (/= lo 0) (/= hi 0)) (or (< a lo) (> a hi)))
        (progn
          (setf (cdc16-pfault cpu) 1)
          (when (/= (cdc16-prot-irq cpu) 0)
            (setf (cdc16-irq-pend cpu) (logior (cdc16-irq-pend cpu) 1)))
          (the (unsigned-byte 8) 0))
        (the (unsigned-byte 8) 1))))

(defun cdc16-check-jump-prot (cpu from-pc to-pc)
  "Check [C1700RM] 3-11: jump from unprotected word FROM-PC to protected word TO-PC triggers pfault."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) from-pc to-pc))
  (when (and (/= (logand (cdc16-keys cpu) +key-protect+) 0)
             (= (cdc16-prot-get cpu from-pc) 0)
             (/= (cdc16-prot-get cpu to-pc) 0))
    (setf (cdc16-pfault cpu) 1)
    (when (/= (cdc16-prot-irq cpu) 0)
      (setf (cdc16-irq-pend cpu) (logior (cdc16-irq-pend cpu) 1)))
    (return-from cdc16-check-jump-prot (the (unsigned-byte 8) 0)))
  (the (unsigned-byte 8) 1))

(defun cdc16-sys-read (cpu addr)
  "System-mode 16-bit big-endian word read with Cyber 18 page translation."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) addr))
  (let ((pa (cdc16-translate cpu addr)))
    (declare (type (unsigned-byte 32) pa))
    (the (unsigned-byte 32) (mem-read 16 (* 2 pa) :be))))

(defun cdc16-sys-write (cpu addr val)
  "System-mode 16-bit big-endian word write with page translation, protect bit, and LUB/LLB checks."
  (declare (type cdc16 cpu) (type (unsigned-byte 32) addr val))
  (when (= (cdc16-bounds-ok-p cpu addr) 0)
    (return-from cdc16-sys-write nil))
  (let ((unprot (and (/= (logand (cdc16-keys cpu) +key-protect+) 0)
                     (= (cdc16-prot-get cpu (cdc16-pc cpu)) 0))))
    (if (and unprot (/= (cdc16-prot-get cpu addr) 0))
        (progn
          (setf (cdc16-pfault cpu) 1)
          (when (/= (cdc16-prot-irq cpu) 0)
            (setf (cdc16-irq-pend cpu) (logior (cdc16-irq-pend cpu) 1))))
        (let ((pa (cdc16-translate cpu addr)))
          (declare (type (unsigned-byte 32) pa))
          (mem-write 16 (* 2 pa) (wrap 16 val) :be))))
  nil)
