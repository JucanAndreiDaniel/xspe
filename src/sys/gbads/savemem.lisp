;;;; savemem.lisp - a GBA cartridge's save memory: its kind by the ROM's tag, SRAM and flash.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; The GBA's own cartridge (src/sys/gba/save.lisp) and the one in the DS's
;;;; GBA slot (src/sys/nds/gbaslot.lisp). A port of [SCARLETNX-AGB]
;;;; src/agb/board/save.c (GBATEK's "GBA Cart Backup" sections
;;;; *(unverified)*):
;;;;
;;;; - The tags: FLASH1M_V (flash of 128 KiB), FLASH512_V or FLASH_V (64
;;;;   KiB), SRAM_V (32 KiB), EEPROM_V; the first tag in the image, and at one
;;;;   place the first of that list.
;;;; - SRAM and flash are on an 8-bit bus and repeat every 64 KiB; a 32 KiB
;;;;   SRAM has no 16th address line and repeats twice in it.
;;;; - Flash: each command written after the unlock (AAh at 5555h, 55h at
;;;;   2AAAh), at 5555h: 80h an erase's setup (then, unlocked again, 10h the
;;;;   chip or 30h at a 4 KiB sector), 90h and F0h the ID mode in and out (its
;;;;   two bytes: Panasonic's 32h 1Bh for 64 KiB, Sanyo's 62h 13h for 128 KiB),
;;;;   A0h a byte's program (it can only clear bits), B0h the bank (written at
;;;;   0) of a 128 KiB chip. A write out of sequence ends the command pending.
;;;;
;;;; The chip's state is each machine's own variables (its save states name
;;;; them), so DEFINE-SAVE-CHIP makes the machine's functions over them.

(in-package :sys.gbads)

(defconstant +save-none+ 0)
(defconstant +save-sram+ 1)
(defconstant +save-flash64+ 2)
(defconstant +save-flash128+ 3)
(defconstant +save-eeprom+ 4)

(defun save-tag (base size)
  "the save kind the tag in the SIZE bytes of ROM at guest BASE names"
  (declare (type u32 base size))
  (let ((end (if (> size 10) (- size 10) 0)) (i 0) (kind +save-none+) (found 0))
    (declare (type u32 end i) (type u8 kind found))
    (loop while (and (= found 0) (< i end))
          do (let* ((a (+ base i)) (c (mem-read 8 a :le)))
               (declare (type u32 a c))
               (cond ((and (= c 70) (bytes= a "FLASH1M_V")) (setq kind +save-flash128+ found 1))
                     ((and (= c 70) (bytes= a "FLASH512_V")) (setq kind +save-flash64+ found 1))
                     ((and (= c 70) (bytes= a "FLASH_V")) (setq kind +save-flash64+ found 1))
                     ((and (= c 83) (bytes= a "SRAM_V")) (setq kind +save-sram+ found 1))
                     ((and (= c 69) (bytes= a "EEPROM_V")) (setq kind +save-eeprom+ found 1))))
             (setq i (+ i 1)))
    kind))

;;; ---- SRAM and flash ----------------------------------------------------------------------------------

(defconstant +flash-none+ 0)
(defconstant +flash-erase+ 1)
(defconstant +flash-program+ 2)
(defconstant +flash-bank+ 3)

(defun save-chip-bytes (kind)
  "the bytes an SRAM or a flash of KIND holds, 0 for another kind"
  (declare (type u8 kind))
  (case kind (1 #x8000) (2 #x10000) (3 #x20000) (t 0)))

(defun save-chip-offset (kind bank a)
  "where in the save memory of KIND, its flash at BANK, bus address A is"
  (declare (type u8 kind bank) (type u32 a))
  (let ((o (logand a #xFFFF)))
    (declare (type u32 o))
    (cond ((= kind +save-sram+) (logand o #x7FFF))
          ((= kind +save-flash128+) (logior o (ash bank 16)))
          (t o))))

(defmacro define-save-chip (&key at read erase write commands store kind size phase cmd id bank dirty)
  "the functions AT (a bus address's place in the store), READ (its byte), ERASE (the chip, or the 4 KiB sector at
   an address) and WRITE (SRAM's byte, or a flash command's), and the command set COMMANDS of flash's, of a save memory at guest STORE: KIND and SIZE are
   forms, PHASE (the unlock: AAh seen (1), then 55h (2)), CMD (the command waiting for its write), ID, BANK and
   DIRTY (written since the file was) the machine's variables"
  `(progn
     (defun ,at (a)
       (declare (type u32 a))
       (+ ,store (save-chip-offset ,kind ,bank a)))

     (defun ,read (a)
       (declare (type u32 a))
       (if (= ,id 1)
           (case (logand a #xFF)
             (0 (if (= ,kind +save-flash128+) #x62 #x32))
             (1 (if (= ,kind +save-flash128+) #x13 #x1B))
             (t #xFF))
           (mem-read 8 (,at a) :le)))

     (defun ,erase (a chip)
       (declare (type u32 a) (type u8 chip))
       (if (= chip 1)
           (dotimes (i ,size) (mem-write 8 (+ ,store i) #xFF :le))
           (let ((base (+ ,store (if (= ,kind +save-flash128+) (ash ,bank 16) 0) (logand a #xF000))))
             (declare (type u32 base))
             (dotimes (i #x1000) (mem-write 8 (+ base i) #xFF :le))))
       (setq ,dirty 1)
       nil)

     ;; what the byte after the unlock says (AAh at 5555h, 55h at 2AAAh): A its address, ERASING 1 after an erase's setup
     (defcommands ,commands :width 8 :with ((a u32) (erasing u8))
       :doc "flash's commands")
     (definsn ,commands flash-chip-erase "00010000" (:when (= (logand a #xFFFF) #x5555))
       (when (= erasing 1) (,erase a 1)))
     (definsn ,commands flash-sector-erase "00110000" (:doc "at the sector's address")
       (when (= erasing 1) (,erase a 0)))
     (definsn ,commands flash-erase-setup "10000000" (:when (= (logand a #xFFFF) #x5555))
       (setq ,cmd +flash-erase+))
     (definsn ,commands flash-id-enter "10010000" (:when (= (logand a #xFFFF) #x5555))
       (setq ,id 1))
     (definsn ,commands flash-id-exit "11110000" (:when (= (logand a #xFFFF) #x5555))
       (setq ,id 0))
     (definsn ,commands flash-program "10100000" (:when (= (logand a #xFFFF) #x5555))
       (setq ,cmd +flash-program+))
     (definsn ,commands flash-bank-switch "10110000" (:when (= (logand a #xFFFF) #x5555))
       (setq ,cmd +flash-bank+))
     (define-commands ,commands :run ,commands)

     (defun ,write (a v)
       (declare (type u32 a) (type u8 v))
       (if (or (= ,kind +save-none+) (= ,kind +save-sram+))
           (let ((g (,at a)))
             (declare (type u32 g))
             (unless (= (mem-read 8 g :le) v) (setq ,dirty 1))
             (mem-write 8 g v :le))
           (let ((o (logand a #xFFFF)))
             (declare (type u32 o))
             (cond ((= ,cmd +flash-program+)
                    (let ((g (,at a)))
                      (declare (type u32 g))
                      (mem-write 8 g (logand (mem-read 8 g :le) v) :le))
                    (setq ,dirty 1 ,cmd +flash-none+ ,phase 0))
                   ((= ,cmd +flash-bank+)
                    (when (= o 0) (setq ,bank (logand v 1)))
                    (setq ,cmd +flash-none+ ,phase 0))
                   ((and (= o #x5555) (= v #xAA) (= ,phase 0)) (setq ,phase 1))
                   ((and (= o #x2AAA) (= v #x55) (= ,phase 1)) (setq ,phase 2))
                   ((= ,phase 2)
                    (let ((erasing (if (= ,cmd +flash-erase+) 1 0)))
                      (setq ,cmd +flash-none+ ,phase 0)
                      (,commands a erasing v)))
                   (t (setq ,cmd +flash-none+ ,phase 0)))))
       nil)))
