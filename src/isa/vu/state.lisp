;;;; state.lisp - a vector unit's state in micro mode, and a VIF's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [VUUM] (VU User's Manual) ch. 2-3: a VU has 32 floating-point vector
;;;; registers vf0-vf31 (x y z w, 32 bits each; vf0 reads 0 0 0 1.0), 16
;;;; integer registers vi0-vi15 (16 bits; vi0 reads 0), the accumulator
;;;; ACC, the special registers Q (FDIV results), P (EFU results, VU1), I
;;;; (an immediate from the lower word), R (the random number), the MAC,
;;;; status and clipping flags, and TPC. Its memories are the machine's:
;;;; the micro (instruction) memory and the data memory live in the core's
;;;; guest memory at MICRO-BASE and DATA-BASE (4 KiB each for VU0, 16 KiB
;;;; for VU1), little-endian, a quadword's x at its lowest address; MASK
;;;; is the size less one (addresses wrap).
;;;;
;;;; A VIF [VUUM] ch. 6 "VIF" decodes the VIF codes a DMA channel sends
;;;; into the VU's memories and registers (vif.lisp): its registers (STAT,
;;;; FBRST, ERR, MARK, CYCLE, MODE, NUM, MASK, CODE, ITOPS, BASE, OFST,
;;;; TOPS, ITOP, TOP, R0-R3, C0-C3) are indexed as their addresses / 16
;;;; (#x10003800 + 16 i for VIF0, #x10003C00 + 16 i for VIF1).

(in-package :isa.vu)

(defstruct (vu (:conc-name vu-))
  (id 0 :type (unsigned-byte 8))
  (vf (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (128)))
  (vi (make-array 16 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (16)))
  (acc (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))
  (q 0 :type (unsigned-byte 32))
  (preg 0 :type (unsigned-byte 32))   ; P (EFU results); not VU-P, the type predicate
  (i 0 :type (unsigned-byte 32))
  (r #x3F800000 :type (unsigned-byte 32))
  (mac 0 :type (unsigned-byte 32))
  (status 0 :type (unsigned-byte 32))
  (clip 0 :type (unsigned-byte 32))
  (tpc 0 :type (unsigned-byte 32))
  (running 0 :type (unsigned-byte 8))
  ;; a branch's target pending for after its delay slot (pc + 8 when none)
  (npc 0 :type (unsigned-byte 32))
  (micro-base 0 :type (unsigned-byte 32))
  (micro-mask #xFFF :type (unsigned-byte 32))
  (data-base 0 :type (unsigned-byte 32))
  (data-mask #xFFF :type (unsigned-byte 32))
  (steps 0 :type (unsigned-byte 64))
  (programs 0 :type (unsigned-byte 64)))

(defun vu-reset (u)
  (declare (type vu u))
  (let ((a (vu-vf u))) (dotimes (i (length a)) (setf (aref a i) 0))) (let ((a (vu-vi u))) (dotimes (i (length a)) (setf (aref a i) 0))) (let ((a (vu-acc u))) (dotimes (i (length a)) (setf (aref a i) 0)))
  (setf (vu-q u) 0 (vu-i u) 0 (vu-r u) #x3F800000 (vu-mac u) 0 (vu-status u) 0 (vu-clip u) 0
        (vu-tpc u) 0 (vu-running u) 0)
  nil)

(defstruct (vif (:conc-name vif-))
  (id 0 :type (unsigned-byte 8))
  (regs (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (cmd 0 :type (unsigned-byte 32))          ; the code whose data are being received
  (left 0 :type (unsigned-byte 32))         ; its data words still to come
  (pos 0 :type (unsigned-byte 32))          ; data words received
  (addr 0 :type (unsigned-byte 32))         ; MPG: the next byte of micro memory
  (qacc (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4)))  ; DIRECT: a quadword being assembled
  (buf (make-array 1024 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (1024)))  ; UNPACK's data
  (codes 0 :type (unsigned-byte 64))
  (unpacks 0 :type (unsigned-byte 64))
  (unknown 0 :type (unsigned-byte 32)))

(defun vif-reset (v)
  (declare (type vif v))
  (let ((a (vif-regs v))) (dotimes (i (length a)) (setf (aref a i) 0)))
  (setf (vif-left v) 0 (vif-pos v) 0 (vif-cmd v) 0)
  nil)
