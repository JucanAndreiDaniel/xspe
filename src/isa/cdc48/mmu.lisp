;;;; mmu.lisp - CDC 3600 / 3800 / 3300 relocation, storage-protect bounds, OB/IB banking, and 16x2K Page Index File.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C3600RM]: CDC 3600 8x32K banked 48-bit core (OB/IB bank registers),
;;;;     storage-protect lower/upper bounds, and Monitor vs Program mode.
;;;;   - [C3600RM] *(unverified for 3800/3300 extensions)*: CDC 3800 program relocation base/limit
;;;;     registers (reloc-base, reloc-limit) in Program mode.
;;;;   - [C3300RM]: CDC 3300 16x2K-word Page Index File (PIF) translating 15-bit
;;;;     logical addresses into 18-bit physical core with present (#x100) and
;;;;     write-protect (#x80) bits.

(in-package :isa.cdc48)

(defun cdc48-set-banks (cpu ib ob)
  "Set 3-bit Instruction Bank (IB) and Operand Bank (OB) registers (0..7)."
  (declare (type cdc48 cpu) (type (unsigned-byte 8) ib ob))
  (setf (cdc48-ib cpu) (logand ib 7)
        (cdc48-ob cpu) (logand ob 7))
  nil)

(defun cdc48-set-bounds (cpu lo hi protect)
  "Configure storage-protect physical word bounds [LO, HI) and PROTECT enable (0 or 1)."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) lo hi) (type (unsigned-byte 8) protect))
  (setf (cdc48-bounds-lo cpu) (logand lo #x3FFFF)
        (cdc48-bounds-hi cpu) (logand hi #x3FFFF)
        (cdc48-protect cpu) (logand protect 1))
  nil)

(defun cdc48-set-reloc (cpu base limit en)
  "Configure 3600/3800 Program-mode relocation BASE, LIMIT, and enable EN (0 or 1)."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) base limit) (type (unsigned-byte 8) en))
  (setf (cdc48-reloc-base cpu) (logand base #x3FFFF)
        (cdc48-reloc-limit cpu) (logand limit #x3FFFF)
        (cdc48-reloc cpu) (logand en 1))
  nil)

(defun cdc48-pif-load (cpu slot frame present wp)
  "Load CDC 3300 Page Index File SLOT (0..15) with 7-bit FRAME (0..127), PRESENT (0/1), and WP (0/1)."
  (declare (type cdc48 cpu) (type (unsigned-byte 8) slot frame present wp))
  (setf (aref (cdc48-pif cpu) (logand slot 15))
        (logior (ash (logand present 1) 8)
                (ash (logand wp 1) 7)
                (logand frame #x7F)))
  nil)

(defun cdc48-bounds-fault (cpu)
  "Record a bounds/storage-protect fault: latches +fault-bounds+ and asserts +irq-bounds+."
  (declare (type cdc48 cpu))
  (setf (cdc48-fault cpu) (logior (cdc48-fault cpu) +fault-bounds+)
        (cdc48-int-pend cpu) (logior (cdc48-int-pend cpu) (ash 1 +irq-bounds+)))
  (when (= (cdc48-int-en cpu) 0)
    (setf (cdc48-stop cpu) +stop-fault+))
  nil)

(defun cdc48-translate48 (cpu addr is-inst write-p)
  "Translate 15-bit logical word address ADDR on CDC 3600/3800 -> 18-bit physical address (or #xFFFFFFFF on fault).
In Monitor mode (mon=1): uses IB/OB bank directly with no bounds trap.
In Program mode (mon=0): applies reloc-base/reloc-limit if reloc=1, else IB/OB; enforces storage-protect
bounds [bounds-lo, bounds-hi) on writes when protect=1."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) is-inst write-p))
  (let ((la (logand addr #x7FFF))
        (pa 0))
    (declare (type (unsigned-byte 32) la pa))
    (cond
      ((/= (cdc48-mon cpu) 0)
       (let ((bank (logand (if (= is-inst 1) (cdc48-ib cpu) (cdc48-ob cpu)) 7)))
         (declare (type (unsigned-byte 8) bank))
         (setq pa (logior (ash bank 15) la))))
      ((/= (cdc48-reloc cpu) 0)
       (when (and (> (cdc48-reloc-limit cpu) 0) (>= la (cdc48-reloc-limit cpu)))
         (cdc48-bounds-fault cpu)
         (return-from cdc48-translate48 (the (unsigned-byte 32) #xFFFFFFFF)))
       (setq pa (logand (+ (cdc48-reloc-base cpu) la) #x3FFFF)))
      (t
       (let ((bank (logand (if (= is-inst 1) (cdc48-ib cpu) (cdc48-ob cpu)) 7)))
         (declare (type (unsigned-byte 8) bank))
         (setq pa (logior (ash bank 15) la)))))
    (when (and (= (cdc48-mon cpu) 0)
               (/= (cdc48-protect cpu) 0)
               (/= write-p 0)
               (or (< pa (cdc48-bounds-lo cpu)) (>= pa (cdc48-bounds-hi cpu))))
      (cdc48-bounds-fault cpu)
      (return-from cdc48-translate48 (the (unsigned-byte 32) #xFFFFFFFF)))
    (the (unsigned-byte 32) pa)))

(defun cdc48-sys-read48 (cpu addr is-inst)
  "System-mode 48-bit big-endian word read with 3600/3800 relocation and banking."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) is-inst))
  (let ((pa (cdc48-translate48 cpu addr is-inst 0)))
    (declare (type (unsigned-byte 32) pa))
    (if (= pa #xFFFFFFFF)
        (the (unsigned-byte 64) 0)
        (the (unsigned-byte 64) (wrap 48 (mem-read 64 (* 8 pa) :be))))))

(defun cdc48-sys-write48 (cpu addr val)
  "System-mode 48-bit big-endian word write with 3600/3800 relocation and storage-protect enforcement."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 64) val))
  (let ((pa (cdc48-translate48 cpu addr 0 1)))
    (declare (type (unsigned-byte 32) pa))
    (when (/= pa #xFFFFFFFF)
      (mem-write 64 (* 8 pa) (wrap 48 val) :be)))
  nil)

(defun cdc48-sys-read24 (cpu addr is-inst)
  "System-mode 24-bit big-endian word read via CDC 3300 PIF / OB-IB translation."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) is-inst))
  (if (= (cdc48-pif-check cpu addr 0) 0)
      (progn
        (setf (cdc48-int-pend cpu) (logior (cdc48-int-pend cpu) (ash 1 +irq-bounds+)))
        (the (unsigned-byte 32) 0))
      (the (unsigned-byte 32) (wrap 24 (mem-read 32 (* 4 (cdc48-translate24 cpu addr is-inst)) :be)))))

(defun cdc48-sys-write24 (cpu addr val)
  "System-mode 24-bit big-endian word write via CDC 3300 PIF / storage-protect check."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) addr val))
  (if (= (cdc48-pif-check cpu addr 1) 0)
      (setf (cdc48-int-pend cpu) (logior (cdc48-int-pend cpu) (ash 1 +irq-bounds+)))
      (mem-write 32 (* 4 (cdc48-translate24 cpu addr 0)) (wrap 24 val) :be))
  nil)
