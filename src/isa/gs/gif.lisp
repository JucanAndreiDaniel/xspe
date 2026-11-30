;;;; gif.lisp - GIF packets: GIFtags and their PACKED, REGLIST and IMAGE data, as the GS's command stream.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [GSUM] "GIF" / [EEUM] "GIF": the GS is fed 128-bit quadwords through
;;;; the GIF; a packet is a GIFtag and its data. The tag:
;;;;
;;;;   NLOOP 0-14   loops of the register list (0: no data)
;;;;   EOP   15     the packet's last tag
;;;;   PRE   46     write PRIM's field to PRIM first (PACKED, REGLIST)
;;;;   PRIM  47-57
;;;;   FLG   58-59  0 PACKED, 1 REGLIST, 2 IMAGE (3 is IMAGE too)
;;;;   NREG  60-63  registers in the list (0 means 16)
;;;;   REGS  64-127 the register descriptors, 4 bits each, the first lowest
;;;;
;;;; PACKED: a quadword per descriptor, in a packed form for PRIM (0),
;;;; RGBAQ (1: R G B A at bits 0, 32, 64, 96, Q from the last ST), ST (2:
;;;; S T, and Q at 64 kept for RGBAQ), UV (3: U at 0, V at 32), XYZF2
;;;; (4: X 0, Y 32, Z 68 (24 bits), F 100, ADC at 111: no kick), XYZ2 (5:
;;;; X, Y, Z 64 (32 bits), ADC), FOG (10: F at 100), XYZF3 and XYZ3 (12,
;;;; 13: as 4 and 5, never a kick), A+D (14: the 64-bit value at 0 to the
;;;; register whose address is at 64), NOP (15); 6-9 (TEX0_1, TEX0_2,
;;;; CLAMP_1, CLAMP_2) take the low 64 bits as they are. REGLIST: 64-bit
;;;; values for the descriptors in turn, two a quadword (the last half is
;;;; padding when NLOOP * NREG is odd); A+D is not allowed there. IMAGE:
;;;; NLOOP quadwords for HWREG. The Q of a PACKED ST is 1.0 again at each
;;;; tag (PCSX2's GSState [PCSX2]: m_q at a GIFtag).

(in-package :isa.gs)

(defstruct (gif (:conc-name gif-))
  (active 0 :type (unsigned-byte 1))      ; 1: the tag's data are being received
  (nloop 0 :type (unsigned-byte 32))
  (flg 0 :type (unsigned-byte 8))
  (nreg 16 :type (unsigned-byte 8))
  (regs 0 :type (unsigned-byte 64))
  (ri 0 :type (unsigned-byte 8))          ; the next descriptor
  (eop 0 :type (unsigned-byte 1))         ; the current tag's EOP
  (tags 0 :type (unsigned-byte 64))       ; tags seen
  (qwords 0 :type (unsigned-byte 64)))    ; quadwords seen

(defun gif-reset (f)
  (declare (type gif f))
  (setf (gif-active f) 0 (gif-nloop f) 0 (gif-ri f) 0 (gif-eop f) 0)
  nil)

(defun gif-idle-p (f)
  "between packets: no tag's data pending and the last tag had EOP"
  (declare (type gif f))
  (and (= (gif-active f) 0) (= (gif-eop f) 1)))

(defun gif-packed (g reg lo hi)
  "one PACKED quadword for descriptor REG"
  (declare (type gsm g) (type (unsigned-byte 8) reg) (type (unsigned-byte 64) lo hi))
  (case reg
    (0 (gs-write g #x00 (ldb (byte 11 0) lo)))
    (1 (gs-write g #x01 (logior (ldb (byte 8 0) lo) (ash (ldb (byte 8 32) lo) 8) (ash (ldb (byte 8 0) hi) 16)
                                (ash (ldb (byte 8 32) hi) 24) (ash (f32-bits (gsm-packed-q g)) 32))))
    (2 (setf (gsm-packed-q g) (bits-f32 (ldb (byte 32 0) hi)))
       (gs-write g #x02 lo))
    (3 (gs-write g #x03 (logior (ldb (byte 14 0) lo) (ash (ldb (byte 14 32) lo) 16))))
    ((4 12) (gs-write g (if (or (= reg 12) (logbitp 47 hi)) #x0C #x04)
                      (logior (ldb (byte 16 0) lo) (ash (ldb (byte 16 32) lo) 16)
                              (ash (ldb (byte 24 4) hi) 32) (ash (ldb (byte 8 36) hi) 56))))
    ((5 13) (gs-write g (if (or (= reg 13) (logbitp 47 hi)) #x0D #x05)
                      (logior (ldb (byte 16 0) lo) (ash (ldb (byte 16 32) lo) 16) (ash (ldb (byte 32 0) hi) 32))))
    ((6 7 8 9) (gs-write g reg lo))
    (10 (gs-write g #x0A (ash (ldb (byte 8 36) hi) 56)))
    (14 (gs-write g (ldb (byte 8 0) hi) lo))
    (t nil))
  nil)

(defun gif-reglist (g reg v)
  "one REGLIST value for descriptor REG"
  (declare (type gsm g) (type (unsigned-byte 8) reg) (type (unsigned-byte 64) v))
  (when (<= reg 13)
    (gs-write g reg v))
  nil)

(defun gif-advance (f)
  "the next descriptor; the next loop after the last; the tag ends after the last loop"
  (declare (type gif f))
  (setf (gif-ri f) (+ (gif-ri f) 1))
  (when (>= (gif-ri f) (gif-nreg f))
    (setf (gif-ri f) 0 (gif-nloop f) (- (gif-nloop f) 1))
    (when (= (gif-nloop f) 0)
      (setf (gif-active f) 0)))
  nil)

(defun gif-qword (f g lo hi)
  "the next quadword of the stream (LO the low 64 bits): a tag or its data"
  (declare (type gif f) (type gsm g) (type (unsigned-byte 64) lo hi))
  (setf (gif-qwords f) (wrap 64 (+ (gif-qwords f) 1)))
  (if (= (gif-active f) 0)
      (let ((nloop (ldb (byte 15 0) lo)) (flg (ldb (byte 2 58) lo)) (nreg (ldb (byte 4 60) lo)))
        (setf (gif-tags f) (wrap 64 (+ (gif-tags f) 1))
              (gif-eop f) (ldb (byte 1 15) lo) (gif-flg f) (if (= flg 3) 2 flg)
              (gif-nreg f) (if (= nreg 0) 16 nreg) (gif-regs f) hi (gif-ri f) 0 (gif-nloop f) nloop
              (gsm-packed-q g) 1.0)
        (when (and (logbitp 46 lo) (/= (gif-flg f) 2))
          (gs-write g #x00 (ldb (byte 11 47) lo)))
        (setf (gif-active f) (if (= nloop 0) 0 1)))
      (case (gif-flg f)
        (0 (gif-packed g (ldb (byte 4 (* 4 (gif-ri f))) (gif-regs f)) lo hi)
           (gif-advance f))
        (1 (gif-reglist g (ldb (byte 4 (* 4 (gif-ri f))) (gif-regs f)) lo)
           (gif-advance f)
           (when (= (gif-active f) 1)
             (gif-reglist g (ldb (byte 4 (* 4 (gif-ri f))) (gif-regs f)) hi)
             (gif-advance f)))
        (t (gs-hwreg g lo)
           (gs-hwreg g hi)
           (setf (gif-nloop f) (- (gif-nloop f) 1))
           (when (= (gif-nloop f) 0)
             (setf (gif-active f) 0)))))
  nil)
