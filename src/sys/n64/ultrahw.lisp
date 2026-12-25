;;;; ultrahw.lisp - N64 board wiring for the src/os/ultra libultra HLE layer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Defines the OS.ULTRA board hooks (ULTRA-HW-*) against SYS.N64's real
;;;; RCP interfaces, memory size, TV clock, pads, EEPROM, Controller Paks,
;;;; and Rumble Paks (src/sys/n64/interfaces.lisp, bus.lisp, rdram.lisp).

(in-package :sys.n64)

(defun os.ultra:ultra-hw-io-read32 (pa)
  (declare (type u32 pa))
  (wrap 32 (mips-bus-read32 pa)))

(defun os.ultra:ultra-hw-io-write32 (pa v)
  (declare (type u32 pa v))
  (mips-bus-write32 pa v)
  nil)

(defun os.ultra:ultra-hw-mem-size ()
  *rdram-size*)

(defun os.ultra:ultra-hw-tv-type ()
  *tv*)

(defun os.ultra:ultra-hw-rom-size ()
  *rom-size*)

(defun os.ultra:ultra-hw-vi-clock ()
  (vi-clock-hz))

(defun os.ultra:ultra-hw-vi-field ()
  *vi-field*)

(defun os.ultra:ultra-hw-pad-present (port)
  (declare (type u8 port))
  (aref *pad-on* (logand port 3)))

(defun os.ultra:ultra-hw-pad-buttons (port)
  (declare (type u8 port))
  (aref *pad-buttons* (logand port 3)))

(defun os.ultra:ultra-hw-pad-x (port)
  (declare (type u8 port))
  (wrap 8 (aref *pad-x* (logand port 3))))

(defun os.ultra:ultra-hw-pad-y (port)
  (declare (type u8 port))
  (wrap 8 (aref *pad-y* (logand port 3))))

(defun os.ultra:ultra-hw-pak-type (port)
  (declare (type u8 port))
  (aref *pak* (logand port 3)))

(defun os.ultra:ultra-hw-pak-read32 (port addr dst-pa)
  (declare (type u8 port) (type u16 addr) (type u32 dst-pa))
  (let ((p (logand port 3)) (a (logand addr #xFFE0)))
    (declare (type u8 p) (type u16 a))
    (cond ((and (= (aref *pak* p) pak-memory) (< a +mempak-size+))
           (guest-move dst-pa (+ +mempak-mem+ (* p +mempak-size+) a) 32)
           0)
          (t
           (guest-zero dst-pa 32)
           -1))))

(defun os.ultra:ultra-hw-pak-write32 (port addr src-pa)
  (declare (type u8 port) (type u16 addr) (type u32 src-pa))
  (let ((p (logand port 3)) (a (logand addr #xFFE0)))
    (declare (type u8 p) (type u16 a))
    (cond ((and (= (aref *pak* p) pak-memory) (< a +mempak-size+))
           (guest-move (+ +mempak-mem+ (* p +mempak-size+) a) src-pa 32)
           (setf (aref *mempak-dirty* p) 1)
           0)
          (t -1))))

(defun os.ultra:ultra-hw-rumble (port on)
  (declare (type u8 port on))
  (let ((p (logand port 3)))
    (declare (type u8 p))
    (if (= (aref *pak* p) pak-rumble)
        (progn (setf (aref *rumble-on* p) 1 (aref *rumble* p) (logand on 1)) 0)
        1)))

(defun os.ultra:ultra-hw-eeprom-size ()
  *eeprom-size*)

(defun os.ultra:ultra-hw-eeprom-read (block dst-pa)
  (declare (type u32 block dst-pa))
  (if (= *eeprom-size* 0)
      -1
      (progn
        (guest-move dst-pa (eeprom-block block) 8)
        0)))

(defun os.ultra:ultra-hw-eeprom-write (block src-pa)
  (declare (type u32 block src-pa))
  (if (= *eeprom-size* 0)
      -1
      (progn
        (guest-move (eeprom-block block) src-pa 8)
        (setq *eeprom-dirty* 1)
        0)))
