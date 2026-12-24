;;;; ilink.lisp - the i.LINK (IEEE 1394) link controller on the IOP: its registers at 1F808400h, its PHY's registers, its line 24.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; No node is ever on the bus: the controller only answers as a ready one
;;;; does, so that a driver that brings it up goes on. As [PCSX2]
;;;; pcsx2/FW.cpp (read, not copied):
;;;;
;;;; - The registers at 1F808400h-1F80854Fh ([PCSX2] IopHw.h: "end addr for
;;;;   FW is a guess"), words kept as written, except:
;;;;   - 00h, the node ID: reads FFC00001h (bus 3FFh, node 1);
;;;;   - 08h, control 0: its bit 23 (bus reset) reads 0 again;
;;;;   - 10h, control 2: any write makes it 8 (SCLK OK, the link ready);
;;;;   - 14h, PHY access: a write with bit 30 sets the PHY's register (bits
;;;;     8-11) to bits 0-7, and clears bits 30 and 0-15; one with bit 31
;;;;     reads the PHY's register (bits 24-27) into bits 0-7, its number into
;;;;     bits 8-11, clears bit 31, and sets interrupt 0's bit 30 (RRx), with
;;;;     line 24, when its mask has it;
;;;;   - 20h, 28h, 30h, interrupts 0-2: a write's 1s clear their bits;
;;;;   - 7Ch: reads 10000001h ([PCSX2]: "my home console always returns this
;;;;     value"; *(unverified)* what it is).
;;;; - The PHY: 16 registers of 8 bits, 0 at reset.
;;;; - Its interrupt is line 24 ([PCSX2] IopIrq.cpp's fwIrq).

(in-package :sys.ps2)

(defconstant +ilink-base+ #x1F808400)
(defconstant +ilink-end+ #x1F808550)
(defconstant +ilink-line+ 24)
(declaim (type (simple-array (unsigned-byte 32) (84)) *ilink-reg*)
         (type (simple-array (unsigned-byte 8) (16)) *ilink-phy*))
(defvar *ilink-reg* (make-array 84 :element-type '(unsigned-byte 32) :initial-element 0))
(defvar *ilink-phy* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))

(defun ilink-reset ()
  (dotimes (i 84) (setf (aref *ilink-reg* i) 0))
  (dotimes (i 16) (setf (aref *ilink-phy* i) 0))
  nil)

;;; A word each, kept as written in *ILINK-REG* except where a line says otherwise
(defdevice ilink :size #x200 :width 32)
(defdevreg ilink node-id #x00 :place (aref *ilink-reg* 0) :read #xFFC00001)
(defdevreg ilink reg-04 #x04 :place (aref *ilink-reg* 1))
(defdevreg ilink control0 #x08 :place (aref *ilink-reg* 2) :keep #xFF7FFFFF)  ; bit 23, bus reset, reads 0 again
(defdevreg ilink reg-0c #x0C :place (aref *ilink-reg* 3))
(defdevreg ilink control2 #x10 :access :ro :place (aref *ilink-reg* 4) :write ((setf (aref *ilink-reg* 4) 8)))  ; SCLK OK
(defdevreg ilink phy-access #x14 :access :ro :place (aref *ilink-reg* 5) :write ((ilink-phy-access v)))
(defdevreg ilink reg-18 (#x18 :count 2) :place (aref *ilink-reg* (+ 6 i)))
(defdevreg ilink intr0 #x20 :place (aref *ilink-reg* 8) :fields ((bits 0 32 :w1c)))
(defdevreg ilink intr0-mask #x24 :place (aref *ilink-reg* 9))
(defdevreg ilink intr1 #x28 :place (aref *ilink-reg* 10) :fields ((bits 0 32 :w1c)))
(defdevreg ilink reg-2c #x2C :place (aref *ilink-reg* 11))
(defdevreg ilink intr2 #x30 :place (aref *ilink-reg* 12) :fields ((bits 0 32 :w1c)))
(defdevreg ilink reg-34 (#x34 :count 18) :place (aref *ilink-reg* (+ 13 i)))
(defdevreg ilink reg-7c #x7C :place (aref *ilink-reg* 31) :read #x10000001)  ; *(unverified)* what it is
(defdevreg ilink reg-80 (#x80 :count 52) :place (aref *ilink-reg* (+ 32 i)))
(define-device-access ilink :read ilink-reg-read :write ilink-reg-write)

(defun ilink-phy-access (v)
  "the PHY access register written with V: bit 30 writes a PHY register, bit 31 reads one"
  (declare (type (unsigned-byte 32) v))
  (cond ((logbitp 30 v)
         (setf (aref *ilink-phy* (ldb (byte 4 8) v)) (ldb (byte 8 0) v))
         (setf (aref *ilink-reg* 5) (logand v (lognot #x4000FFFF))))
        ((logbitp 31 v)
         (let ((r (ldb (byte 4 24) v)))
           (setf (aref *ilink-reg* 5)
                 (logior (logand v (lognot #x80000000)) (aref *ilink-phy* r) (ash r 8))))
         (when (logbitp 30 (aref *ilink-reg* 9))
           (setf (aref *ilink-reg* 8) (logior (aref *ilink-reg* 8) #x40000000))
           (iop-intc-raise +ilink-line+)))
        (t (setf (aref *ilink-reg* 5) v)))
  nil)

(defun ilink-read32 (p)
  "the word of the controller's register at physical P"
  (declare (type (unsigned-byte 32) p))
  (ilink-reg-read (- p +ilink-base+)))

(defun ilink-write32 (p v)
  "a word V to the controller's register at physical P"
  (declare (type (unsigned-byte 32) p v))
  (ilink-reg-write (- p +ilink-base+) v)
  nil)
