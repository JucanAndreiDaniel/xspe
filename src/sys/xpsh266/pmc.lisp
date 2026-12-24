;;;; pmc.lisp - the 82441FX PCI and Memory Controller's configuration space (00:00.0), and the byte registers the board's functions share.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [440FX] Table 1 and 3.2: each register at its offset, its default and
;;;; the bits a write changes; a reserved byte reads 0 and takes no write.
;;;;
;;;;   00h  VID 8086h, DID 1237h          08h  RID *(unverified: 02h, the
;;;;   04h  PCICMD 0006h (SERRE 8 and          revision QEMU's i440FX gives;
;;;;        PERRE 6 written)                    [440FX] refers to its
;;;;   06h  PCISTS 0280h (15:12 cleared         specification update)*
;;;;        by a 1)                        09h  class 060000h (host bridge)
;;;;   0Dh  MLT (7:3)                      50h  PMCCFG: WPE 15, EPTE 6, DDIM
;;;;   52h-58h  DETURBO, DBC (80h), AXC,        5:4 written; HFS 9:8 10b (66
;;;;        DRT, DRAMC (01h), DRAMT (10h)       MHz), IOQD 2 set (the A7#
;;;;   59h-5Fh  PAM0-6 (mem.lisp)               strap: depth 4) *(the
;;;;   60h-67h  DRB0-7 (mem.lisp)               straps: this description's
;;;;   68h  FDHC (7:6, mem.lisp)                choice)*
;;;;   70h  MTT, 71h CLT (10h)             72h  SMRAM (mem.lisp)
;;;;   90h  ERRCMD, 91h ERRSTS (a 1 clears) 93h  TRC: RCPU (2) from 0 to 1
;;;;                                            resets the CPU: hard with
;;;;                                            SHRE (1), else INIT
;;;;
;;;; The DRAM's timing, row types and data integrity modes change nothing:
;;;; xspe's DRAM has no timing, and its SIMMs no parity bits (no parity or
;;;; ECC error is ever logged *(a gap: the BIOS's 64- or 72-bit test of
;;;; [440FX] 4.3.5.1 finds 72-bit SIMMs)*).

(in-package :sys.xpsh266)

;;; ---- byte registers: a function's 256 bytes and the bits a write changes -------------------------------

(defstruct (cfg8 (:conc-name c8-))
  (v (make-array 256 :element-type 'u8 :initial-element 0) :type (simple-array u8 (256)))
  (rw (make-array 256 :element-type 'u8 :initial-element 0) :type (simple-array u8 (256)))     ; bits a write sets
  (w1c (make-array 256 :element-type 'u8 :initial-element 0) :type (simple-array u8 (256))))   ; bits a 1 clears

(defun c8-clear (c)
  (declare (type cfg8 c))
  (dotimes (k 256) (setf (aref (c8-v c) k) 0 (aref (c8-rw c) k) 0 (aref (c8-w1c c) k) 0))
  nil)

(defun c8-set (c off n v rw)
  "N bytes at OFF: the value V at reset, RW the bits a write changes"
  (declare (type cfg8 c) (type u32 off n v rw))
  (dotimes (k n)
    (setf (aref (c8-v c) (+ off k)) (ldb (byte 8 (* 8 k)) v) (aref (c8-rw c) (+ off k)) (ldb (byte 8 (* 8 k)) rw)))
  nil)

(defun c8-w1c-set (c off n bits)
  (declare (type cfg8 c) (type u32 off n bits))
  (dotimes (k n) (setf (aref (c8-w1c c) (+ off k)) (ldb (byte 8 (* 8 k)) bits)))
  nil)

(defun c8-ids (c vid did rid class header)
  "the header's read-only words: IDs, revision, class code, header type"
  (declare (type cfg8 c) (type u32 vid did rid class header))
  (c8-set c 0 2 vid 0) (c8-set c 2 2 did 0) (c8-set c 8 1 rid 0) (c8-set c 9 3 class 0) (c8-set c #xE 1 header 0)
  nil)

(defun c8-read (c reg)
  "the dword at REG (aligned)"
  (declare (type cfg8 c) (type u32 reg))
  (logior (aref (c8-v c) reg) (ash (aref (c8-v c) (+ reg 1)) 8)
          (ash (aref (c8-v c) (+ reg 2)) 16) (ash (aref (c8-v c) (+ reg 3)) 24)))

(defun c8-byte (c off) (declare (type cfg8 c) (type u32 off)) (aref (c8-v c) (logand off 255)))

(defun c8-put (c off b)
  "byte OFF written B: its writable bits set, its write-1-to-clear bits cleared by a 1"
  (declare (type cfg8 c) (type u32 off b))
  (let ((old (aref (c8-v c) off)) (rw (aref (c8-rw c) off)) (w1c (aref (c8-w1c c) off)))
    (declare (type u32 old rw w1c))
    (setf (aref (c8-v c) off)
          (logand #xFF (logior (logand old (lognot rw) (lognot (logand w1c b))) (logand b rw)))))
  nil)

;;; ---- the 82441FX --------------------------------------------------------------------------------

;; a reset the program asked for: 0 none, 1 hard (the machine), 2 INIT (the CPU only)
(declaim (type u32 *reset-req*))
(defparameter *reset-req* 0)

(defun trc-write (old v)
  "TRC written V over OLD: RCPU from 0 to 1 ([440FX] 3.2.26) resets, hard when SHRE says so, else INIT"
  (declare (type u32 old v))
  (when (and (not (logbitp 2 old)) (logbitp 2 v))
    (setq *reset-req* (if (logbitp 1 v) 1 2)))
  nil)

;; the 256 bytes of 00:00.0; a byte with no register reads 0 and takes no write
(defdevice pmc-regs :size 256 :width 8)
(defdevreg pmc-regs vid-low #x00 :access :ro :reset #x86)           ; 8086h
(defdevreg pmc-regs vid-high #x01 :access :ro :reset #x80)
(defdevreg pmc-regs did-low #x02 :access :ro :reset #x37)           ; 1237h
(defdevreg pmc-regs did-high #x03 :access :ro :reset #x12)
(defdevreg pmc-regs pcicmd-low #x04 :keep #x40 :reset 0 :ones #x06)  ; PERRE; bus master and memory always on
(defdevreg pmc-regs pcicmd-high #x05 :keep #x01 :reset 0)           ; SERRE
(defdevreg pmc-regs pcists-low #x06 :access :ro :reset #x80)
(defdevreg pmc-regs pcists-high #x07 :reset #x02 :fields ((devsel 1 1 :ro) (errors 4 4 :w1c)))
(defdevreg pmc-regs rid #x08 :access :ro :reset #x02)
(defdevreg pmc-regs class-base #x0B :access :ro :reset #x06)         ; 060000h, a host bridge
(defdevreg pmc-regs mlt #x0D :keep #xF8 :reset 0)
(defdevreg pmc-regs pmccfg-low #x50 :keep #x70 :reset 0 :ones #x04)  ; IOQD 2: a depth of 4
(defdevreg pmc-regs pmccfg-high #x51 :keep #x80 :reset 0 :ones #x02) ; HFS 10b: 66 MHz; WPE
(defdevreg pmc-regs deturbo #x52 :reset 0)
(defdevreg pmc-regs dbc #x53 :reset #x80)
(defdevreg pmc-regs axc #x54 :reset 0)
(defdevreg pmc-regs drt #x55 :reset 0)
(defdevreg pmc-regs drt-high #x56 :reset 0)
(defdevreg pmc-regs dramc #x57 :reset #x01)
(defdevreg pmc-regs dramt #x58 :reset #x10)
(defdevreg pmc-regs pam (#x59 :count 7) :keep 0 :read (pam-get i) :write ((pam-set i v)))
(defdevreg pmc-regs drb (#x60 :count 8) :keep 0 :read (aref *drb* i) :write ((drb-set i v)))
(defdevreg pmc-regs fdhc #x68 :place *fdhc* :keep #xC0 :write ((map-changed)))
(defdevreg pmc-regs mtt #x70 :reset 0)
(defdevreg pmc-regs clt #x71 :reset #x10)
(defdevreg pmc-regs smram #x72 :keep 0 :read *smram* :write ((smram-set v)))
(defdevreg pmc-regs errcmd #x90 :reset 0)
(defdevreg pmc-regs errsts #x91 :reset 0 :fields ((errors 0 8 :w1c)))
(defdevreg pmc-regs trc #x93 :keep #x0B :reset 0 :write ((trc-write old v)))
(define-device-access pmc-regs :read pmc-regs-read :write pmc-regs-write)

(defun pmc-reset ()
  (pmc-regs-registers-reset)
  nil)

(defun pmc-cfg-read (reg)
  "the dword at REG (aligned)"
  (declare (type u32 reg))
  (logior (pmc-regs-read reg) (ash (pmc-regs-read (+ reg 1)) 8)
          (ash (pmc-regs-read (+ reg 2)) 16) (ash (pmc-regs-read (+ reg 3)) 24)))

(defun pmc-cfg-write (reg v mask)
  "the dword at REG written V in the byte lanes MASK (dev-lane-mask: FFh a byte)"
  (declare (type u32 reg v mask))
  (dotimes (k 4)
    (when (logbitp (* 8 k) mask) (pmc-regs-write (+ reg k) (ldb (byte 8 (* 8 k)) v))))
  nil)
