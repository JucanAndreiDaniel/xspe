;;;; sbpic.lisp - the Southbridge's interrupt controller at 0x240_0000_8000: Spider's register layout.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; No document of the PS3's Southbridge is public. Its interrupt
;;;; controller has the register layout of Toshiba's Spider interrupt
;;;; controller, which Linux describes from "Spider spec, table 7.4-4"
;;;; ([LINUX37] arch/powerpc/platforms/cell/spider-pic.c): LV1 writes 1 to
;;;; +508, +004 and +444 (Spider's REISWAITEN, TIR_DEN and TIR_PIEN) after
;;;; it starts the block, clears the edge logic of sources 47 to 50 through
;;;; +0C0 (TIR_EDC) and the packet pending bits through +400 and +404
;;;; (TIR_PPNDA, TIR_PPNDB) *(our reading of Rebug 4.84.2's LV1,
;;;; 0x002BF6DC; that the PS3's block is a Spider is unverified)*. Its
;;;; interrupt handler reads +100 and +104 (TIR_PNDA, TIR_PNDB) ([PSDEVHV]
;;;; "SB Bus Interrupt Handling"). There are 64 sources ([LINUX37]
;;;; SPIDER_SRC_COUNT; [PSDEVHV]: a table of 64 handlers).
;;;;
;;;; Offsets from 0x240_0000_8000, 32 bits each ([LINUX37]):
;;;;
;;;;   +004 TIR_DEN    detection enable       +084 TIR_MSK   mask level
;;;;   +0C0 TIR_EDC    edge detection clear: a write of 0x100 | (source &
;;;;                   0xF) clears the edge logic of source 47 to 50
;;;;   +100 TIR_PNDA   pending, A             +104 TIR_PNDB  pending, B
;;;;   +144 TIR_CS     current status: bits 31:24 the source, 63 for none
;;;;   +150 .. +15C    TIR_LCSA to TIR_LCSD, level current status
;;;;   +200 + 8n       TIR_CFGA of source n: bits 29:28 enable it (Linux's
;;;;                   unmask sets both), 25:24 its sense (0 level low, 1
;;;;                   level high, 2 falling edge, 3 rising edge; only 47
;;;;                   to 50 take an edge), 23:16 a priority, 7:0 the
;;;;                   destination (BIF node << 4 | x'E', the IIC's thread 0)
;;;;   +204 + 8n       TIR_CFGB of source n (Linux writes 2 << 16 | n)
;;;;   +400 TIR_PPNDA  packet pending, A      +404 TIR_PPNDB packet pending, B
;;;;   +408 TIR_PIERA  packet output error A  +40C TIR_PIERB packet output error B
;;;;   +444 TIR_PIEN   packet output enable   +454 TIR_PIPND packet output pending
;;;;   +484 TIRDID     the device ID          +500 REISTIM   reissue timeout
;;;;   +504 REISTIMEN  reissue timeout enable +508 REISWAITEN reissue wait
;;;;
;;;; +FF0 is the block's clock and reset control: LV1 writes 0, then
;;;; 0x00010001, and waits until bit 16 reads 1 (0x002BF70C). Toshiba's SCC,
;;;; Spider's successor, has such a register at +FF0 in each block, whose
;;;; enable bits read back as written once the block runs ([LINUX37]
;;;; celleb_scc.h SCC_UHC_CKRCTRL, celleb_scc_uhc.c uhc_clkctrl_ready).
;;;; Here the block runs at once: the register reads what was written
;;;; *(unverified)*.
;;;;
;;;; Each register keeps what is written, except TIR_EDC (an action) and
;;;; the pending and status registers, which the sources set. A write to a
;;;; pending or status register, or to an offset not named above, is named
;;;; once.
;;;;
;;;; The sources. A device drives source n's input (sbpic-input); a source
;;;; no device drives never asserts (so the level-low sources LV1 sets, 46
;;;; and 48, stay quiet with nothing behind them). CFGA's sense (25:24)
;;;; decides: a level source asserts while its input is at the level, an
;;;; edge source latches the edge until TIR_EDC clears it (0x100 | (n AND
;;;; 0xF), for 47 to 50). An asserted source whose CFGA enables it (bit 29:
;;;; LV1 4.84 sets 29 alone, Linux both 29 and 28; bit 28 alone, as LV1's
;;;; source 40, is kept and does not enable *(unverified)*) is pending:
;;;; TIR_PNDA and TIR_PNDB read as one big-endian 64-bit register, source
;;;; n at its LSB-0 bit n: TIR_PNDA holds sources 63 to 32, TIR_PNDB 31 to
;;;; 0 *(our reading of LV1 4.84: with source 49 at TIR_PNDB's bit 14,
;;;; LV1's dispatcher ran source 14's handler, its syscon handler, which
;;;; panics on "[spider_sc] syscon sends other port interrupt"; the
;;;; Spider's register tables are not public)*.
;;;; TIR_CS gives the lowest pending source in 31:24, 63 for none
;;;; ([LINUX37] spider_irq_cascade reads it so).
;;;;
;;;; A source that becomes pending (from not pending) with TIR_DEN and
;;;; TIR_PIEN bit 0 set sends one interrupt packet to the IIC: to CFGA's
;;;; destination (7:0), at CFGA's priority (the low four of 23:16), class 2,
;;;; from IOC-IOIF1's ISRC x'BB' ([CBEHB] Table 9-24; the class is Linux's
;;;; for the Spider's cascade, spider_find_cascade_and_node). A level source
;;;; that stays asserted sends no second packet. The packet pending pair
;;;; (TIR_PPNDA, TIR_PPNDB) reads 0: the IIC takes each packet at once, and
;;;; LV1 4.84 never clears a bit there after an interrupt (it writes 1s at
;;;; its start only), nor does Linux *(our reading: a packet pending bit
;;;; holds a packet the IIC has not taken)*.

(in-package :sys.ps3.hw)

(defconstant +sbpic-base+ #x24000008000)
(defconstant +sbpic-none+ 63)                 ; [LINUX37] SPIDER_IRQ_INVALID

(declaim (type (simple-array u32 (1024)) *sbpic*) (type (simple-array u8 (1024)) *sbpic-named*))
(defparameter *sbpic* (make-array 1024 :element-type 'u32 :initial-element 0))        ; the words at +0 .. +FFC
(defparameter *sbpic-named* (make-array 1024 :element-type 'u8 :initial-element 0))

(defconstant +sbpic-isrc+ #xBB)               ; IOC-IOIF1's ISRC ([CBEHB] Table 9-24)
(defconstant +sbpic-class+ 2)                 ; the cascade's class ([LINUX37] spider-pic.c)

(declaim (type u64 *sbpic-in* *sbpic-driven* *sbpic-edge* *sbpic-packets* *sbpic-was*))
(defparameter *sbpic-was* 0)                  ; bit n: source n was pending at the last look
(defparameter *sbpic-in* 0)                   ; bit n: source n's input
(defparameter *sbpic-driven* 0)               ; bit n: a device drives source n
(defparameter *sbpic-edge* 0)                 ; bit n: an edge source's latch
(defparameter *sbpic-packets* 0)              ; the packets sent

;;; The registers, as the head of this file lists them. A write that enables, masks or clears sends what is pending now;
;;; a write that no document describes is named once and changes nothing.
(defdevice sbpic :size #x1000 :rest-write ((sbpic-name off v)))
(defdevreg sbpic tir-den    #x004 :place (aref *sbpic* #x001) :write ((sbpic-send)))
(defdevreg sbpic tir-msk    #x084 :place (aref *sbpic* #x021) :write ((sbpic-send)))
(defdevreg sbpic tir-edc    #x0C0 :keep 0 :write ((sbpic-edge-clear v) (sbpic-send)))
(defdevreg sbpic tir-pnda   #x100 :access :ro :read (sbpic-pending-word 0) :write ((sbpic-name #x100 v)))
(defdevreg sbpic tir-pndb   #x104 :access :ro :read (sbpic-pending-word 1) :write ((sbpic-name #x104 v)))
(defdevreg sbpic tir-cs     #x144 :access :ro :read (ash (sbpic-current) 24) :write ((sbpic-name #x144 v)))
(defdevreg sbpic tir-cfga   (#x200 :count 64 :stride 8) :place (aref *sbpic* (+ #x080 (* 2 i))) :write ((sbpic-send)))
(defdevreg sbpic tir-cfgb   (#x204 :count 64 :stride 8) :place (aref *sbpic* (+ #x081 (* 2 i))) :write ((sbpic-send)))
(defdevreg sbpic tir-ppnda  #x400 :keep 0)   ; a 1 written clears a packet pending bit, and none is held: each packet
(defdevreg sbpic tir-ppndb  #x404 :keep 0)   ; is taken at once
(defdevreg sbpic tir-pien   #x444 :place (aref *sbpic* #x111) :write ((sbpic-send)))
(defdevreg sbpic tirdid     #x484 :place (aref *sbpic* #x121) :write ((sbpic-send)))
(defdevreg sbpic reistim    #x500 :place (aref *sbpic* #x140) :write ((sbpic-send)))
(defdevreg sbpic reistimen  #x504 :place (aref *sbpic* #x141) :write ((sbpic-send)))
(defdevreg sbpic reiswaiten #x508 :place (aref *sbpic* #x142) :write ((sbpic-send)))
(defdevreg sbpic clock      #xFF0 :place (aref *sbpic* #x3FC) :write ((sbpic-send)))

(defun sbpic-reset ()
  (dotimes (i 1024) (setf (aref *sbpic* i) 0 (aref *sbpic-named* i) 0))
  (setq *sbpic-in* 0 *sbpic-driven* 0 *sbpic-edge* 0 *sbpic-packets* 0 *sbpic-was* 0)
  nil)

(defun sbpic-cfga (n) (declare (type u32 n)) (devreg sbpic tir-cfga n))

(defun sbpic-word-bit (n)
  "source N's bit in its 32-bit pending word: LSB-0 bit N mod 32"
  (declare (type u32 n))
  (ash 1 (logand n 31)))

(defun sbpic-pending-p (n)
  "1 when source N is pending: driven, asserted by its sense, enabled by CFGA bit 29"
  (declare (type u32 n))
  (let* ((a (sbpic-cfga n)) (sense (ldb (byte 2 24) a)) (in (ldb (byte 1 n) *sbpic-in*)))
    (declare (type u32 a sense in))
    (if (and (logbitp n *sbpic-driven*) (logbitp 29 a)
             (cond ((= sense 1) (= in 1))
                   ((= sense 0) (= in 0))
                   (t (logbitp n *sbpic-edge*))))
        1 0)))

(defun sbpic-pending-word (k)
  "TIR_PNDA (K 0: sources 63 to 32) or TIR_PNDB (K 1: 31 to 0)"
  (declare (type u32 k))
  (let ((w 0))
    (declare (type u32 w))
    (dotimes (i 32)
      (when (= (sbpic-pending-p (+ (* 32 (- 1 k)) i)) 1) (setq w (logior w (sbpic-word-bit i)))))
    w))

(defun sbpic-current ()
  "TIR_CS's source: the lowest pending, or 63"
  (dotimes (n 64 +sbpic-none+)
    (when (= (sbpic-pending-p n) 1) (return n))))

(defun sbpic-send ()
  "a packet for each source that has become pending since the last look, with detection and packet output enabled"
  (dotimes (n 64)
    (let ((p (sbpic-pending-p n)))
      (declare (type u32 p))
      (when (and (= p 1) (not (logbitp n *sbpic-was*)) (logbitp 0 (devreg sbpic tir-den))
                 (logbitp 0 (devreg sbpic tir-pien)))
          (setq *sbpic-packets* (+ *sbpic-packets* 1))
          (when (<= *sbpic-packets* 8)
            (say 2 "ps3: sb pic: source " (udec n) " sends a packet to " (hex (logand (sbpic-cfga n) #xFF) 2)))
          (iic-send (logand (sbpic-cfga n) #xFF) (ldb (byte 4 16) (sbpic-cfga n)) +sbpic-class+ +sbpic-isrc+))
      (setq *sbpic-was* (if (= p 1) (logior *sbpic-was* (ash 1 n)) (logand *sbpic-was* (lognot (ash 1 n)))))))
  nil)

(defun sbpic-input (n level)
  "a device drives source N's input at LEVEL (0, 1): an edge of the sense's direction latches, then packets go"
  (declare (type u32 n level))
  (let* ((old (ldb (byte 1 n) *sbpic-in*)) (sense (ldb (byte 2 24) (sbpic-cfga n))))
    (declare (type u32 old sense))
    (when (or (and (= sense 3) (= old 0) (= level 1)) (and (= sense 2) (= old 1) (= level 0)))
      (setq *sbpic-edge* (logior *sbpic-edge* (ash 1 n))))
    (setq *sbpic-driven* (logior *sbpic-driven* (ash 1 n))
          *sbpic-in* (if (= level 1) (logior *sbpic-in* (ash 1 n)) (logand *sbpic-in* (lognot (ash 1 n))))))
  (sbpic-send)
  nil)

(defun sbpic-p (pa size)
  "1 when PA is a word of the interrupt controller, accessed as 32 bits"
  (declare (type u64 pa size))
  (if (and (>= pa +sbpic-base+) (< pa (+ +sbpic-base+ #x1000)) (= size 4) (= (logand pa 3) 0)) 1 0))

(defun sbpic-edge-clear (v)
  "V written to TIR_EDC: 0x100 | (source AND 0xF) clears the latch of source 47 to 50 (47's low four are 15)"
  (declare (type u32 v))
  (when (logbitp 8 v)
    (let ((n (if (= (logand v 15) 15) 47 (+ 48 (logand v 15)))))
      (declare (type u32 n))
      (when (<= n 50) (setq *sbpic-edge* (logand *sbpic-edge* (lognot (ash 1 n)))))))
  nil)

(defun sbpic-name (off v)
  "a write of V at OFF that is not described: said once"
  (declare (type u32 off v))
  (when (= (aref *sbpic-named* (ash off -2)) 0)
    (setf (aref *sbpic-named* (ash off -2)) 1)
    (say 1 "ps3: sb pic: a write of " (hex v 8) " at +" (hex off 3) " is not described (pc " (hex *pc-now* 8) ")"))
  nil)

(define-device-access sbpic :read sbpic-word :write sbpic-set-word)

(defun sbpic-read (pa) (declare (type u64 pa)) (sbpic-word (wrap 32 (- pa +sbpic-base+))))
(defun sbpic-write (pa v) (declare (type u64 pa v)) (sbpic-set-word (wrap 32 (- pa +sbpic-base+)) (wrap 32 v)) nil)

(defun say-sbpic ()
  "the controller as LV1 left it: TIR_DEN, TIR_MSK, TIR_PIEN, and each source whose CFGA enable bits (29:28) are set"
  (say 1 "ps3: sb pic: " (udec *sbpic-packets*) " packets sent; TIR_PNDA " (hex (sbpic-pending-word 0) 8) " TIR_PNDB "
       (hex (sbpic-pending-word 1) 8) )
  (say 1 "ps3: sb pic: TIR_DEN " (hex (devreg sbpic tir-den) 8) " TIR_MSK " (hex (devreg sbpic tir-msk) 8) " TIR_PIEN "
       (hex (devreg sbpic tir-pien) 8))
  (dotimes (n 64)
    (let ((a (sbpic-cfga n)))
      (declare (type u32 a))
      (unless (= (logand a #x30000000) 0)
        (say 1 "ps3: sb pic: source " (udec n) " enabled: CFGA " (hex a 8) " CFGB "
             (hex (devreg sbpic tir-cfgb n) 8)))))
  nil)
