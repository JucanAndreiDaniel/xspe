;;;; rsx.lisp - the RSX's MMIO registers at 0x280_0000_0000 (IOIF0): the endian switch, its ID, the rest kept.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The RSX is an NV40-family GPU, chipset 0x4D ([ENVYTOOLS]
;;;; docs/hw/gpu.rst: "the special snowflake", on a FlexIO bus). LV1 reaches
;;;; its registers ("BAR0", 16 MiB, [ENVYTOOLS] rnndb/nv_mmio.xml) at real
;;;; 0x280_0000_0000 *(our reading of Rebug 4.84.2's LV1, 0x003A1D80)*. The
;;;; units at their NV40 offsets: PMC at 0, PBUS at 0x1000, PFIFO at 0x2000,
;;;; PTIMER at 0x9000, PFB at 0x100000, PGRAPH at 0x400000, PCRTC at
;;;; 0x600000, PRAMDAC at 0x680000 (rnndb/nv_mmio.xml).
;;;;
;;;; The endian switch, PMC.ENDIAN at +4 ([ENVYTOOLS] docs/hw/bus/pmc.rst
;;;; "pmc-endian"): a read gives 0x01000001 in big-endian mode and 0 in
;;;; little-endian mode; a write with bit 24 set flips the mode. The card
;;;; starts little-endian ("pre-NV1A cards ... are always little-endian";
;;;; the mode at reset is *(unverified)* for the RSX). The switch sets the
;;;; byte order of the registers as the bus carries them: in little-endian
;;;; mode a 32-bit load of the big-endian Cell sees the register's bytes
;;;; reversed. LV1 writes 0x01000001 when it reads 0 (0x003A1D9C), then
;;;; reads it back.
;;;;
;;;; PMC.ID at +0 ([ENVYTOOLS] "pmc-id-nv10"): bits 20:27 the chipset
;;;; (0x4D), bits 0:7 the stepping. LV1 takes bits 8:11 and wants 2 or
;;;; less (0x003A1DD4: as bits 16:19 of the value it reads before the
;;;; switch, as bits 8:11 after); [ENVYTOOLS] gives no field there. The
;;;; value is 0x04D00000 *(unverified: the RSX's stepping and bits 8:11 are
;;;; not in a document here)*.
;;;;
;;;; +C000 is a command port *(our reading of LV1, 0x003A15E4; [ENVYTOOLS]
;;;; has no NV40 register there)*: LV1 waits until bit 0 reads 0, writes a
;;;; command with bit 0 set (bits 16:25 from a table entry), waits until bit
;;;; 0 reads 0 again, then reads +C010 to +C01C. What a command does is not
;;;; known: here it completes at once (bit 0 reads 0) and the words it
;;;; would fill keep their values *(unverified)*. The first commands are
;;;; named.
;;;;
;;;; Every other 32-bit register keeps what is written (as the RSX sees
;;;; it) and reads 0 until then *(unverified: their values at reset and
;;;; their effects are not described yet)*. The first access to each is
;;;; named (level 2), with its [ENVYTOOLS] name when rsxregs.lisp has one.

(in-package :sys.ps3.hw)

(defconstant +rsx-base+ #x28000000000)
(defconstant +rsx-size+ #x1000000)           ; BAR0, 16 MiB
(defconstant +rsx-id+ #x04D00000)            ; PMC.ID: chipset 0x4D (unverified above)
(defconstant +rsx-max+ 4096)

(declaim (type u32 *rsx-be* *rsx-n*) (type (simple-array u32 (4096)) *rsx-at* *rsx-v*))
(defparameter *rsx-be* 0)                    ; the endian switch: 1 big-endian
(declaim (type u32 *rsx-cmds*))
(defparameter *rsx-cmds* 0)                  ; the commands written at +C000
(defparameter *rsx-n* 0)
(defparameter *rsx-at* (make-array 4096 :element-type 'u32 :initial-element 0))
(defparameter *rsx-v* (make-array 4096 :element-type 'u32 :initial-element 0))

(defun rsx-reset ()
  (setq *rsx-be* 0 *rsx-n* 0 *rsx-cmds* 0)
  nil)

(defun rsx-p (pa size)
  "1 when PA is a 32-bit register of the RSX's BAR0, accessed as 32 bits"
  (declare (type u64 pa size))
  (if (and (>= pa +rsx-base+) (< pa (+ +rsx-base+ +rsx-size+)) (= size 4) (= (logand pa 3) 0)) 1 0))

(defun rsx-slot (o write v)
  "the index of the register at offset O, made (and named) on its first access; +RSX-MAX+ when full"
  (declare (type u32 o write) (type u64 v))
  (let ((k +rsx-max+))
    (declare (type u32 k))
    (dotimes (i *rsx-n*) (when (= (aref *rsx-at* i) o) (setq k i)))
    (when (and (= k +rsx-max+) (< *rsx-n* +rsx-max+))
      (setq k *rsx-n* *rsx-n* (+ *rsx-n* 1))
      (setf (aref *rsx-at* k) o (aref *rsx-v* k) 0)
      (rsx-say-first o write v))             ; rsxregs.lisp: the line, with the register's name
    k))

(defun rsx-kept (off)
  "the register at OFF as it was written, 0 before that"
  (declare (type u32 off))
  (let ((k (rsx-slot off 0 0)))
    (declare (type u32 k))
    (if (= k +rsx-max+) 0 (aref *rsx-v* k))))

(defun rsx-keep (off v)
  (declare (type u32 off v))
  (let ((k (rsx-slot off 1 v)))
    (declare (type u32 k))
    (unless (= k +rsx-max+) (setf (aref *rsx-v* k) v)))
  nil)

(defun rsx-command (v)
  "V written at +C000: done at once, so its bit 0 reads 0"
  (declare (type u32 v))
  (setq *rsx-cmds* (+ *rsx-cmds* 1))
  (when (<= *rsx-cmds* 8)
    (say 2 "ps3: rsx: command " (hex v 8) " at +C000: not described, done at once (pc " (hex *pc-now* 8) ")"))
  (let ((k (rsx-slot #xC000 1 v)))
    (declare (type u32 k))
    (unless (= k +rsx-max+) (setf (aref *rsx-v* k) (logand v #xFFFFFFFE))))
  nil)

;;; The registers as the RSX sees them, whatever the processor's byte order is set to (RSX-READ, RSX-WRITE). All others
;;; keep what is written, each named on its first access.
(defdevice rsx :size #x1000000 :rest (rsx-kept off) :rest-write ((rsx-keep off v)))
(defdevreg rsx pmc-id  #x0000 :access :ro :read +rsx-id+)
(defdevreg rsx endian  #x0004                ; it reads 01000001 when big-endian; a 1 at bit 24 turns the order over
  :fields ((big-low 0 1 :is *rsx-be*) (big 24 1 :is *rsx-be*) (turn 24 1 :act ((setq *rsx-be* (- 1 *rsx-be*))))))
(defdevreg rsx command #xC000 :keep 0 :read (rsx-kept #xC000) :write ((rsx-command v)))
(define-device-access rsx :read rsx-word :write rsx-set-word)

(defun rsx-read (pa)
  (declare (type u64 pa))
  (let ((v (rsx-word (wrap 32 (- pa +rsx-base+)))))
    (declare (type u32 v))
    (if (= *rsx-be* 1) v (bswap 32 v))))

(defun rsx-write (pa v)
  (declare (type u64 pa v))
  (let ((w (wrap 32 v)))
    (declare (type u32 w))
    (rsx-set-word (wrap 32 (- pa +rsx-base+)) (if (= *rsx-be* 1) w (bswap 32 w))))
  nil)
